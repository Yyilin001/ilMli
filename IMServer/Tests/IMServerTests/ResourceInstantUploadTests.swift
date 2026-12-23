import Crypto
import Foundation
import IMCore
import IMServerApplication
import IMServerContracts
import IMServerInfrastructure
import Testing

@Suite("Account-visible content-addressed instant upload (秒传)")
struct ResourceInstantUploadTests {
    @Test("matching account-visible blob completes immediately in ResourceService.create with 0 client upload bytes")
    func instantUploadHitCompletesImmediately() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("instant-upload-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }

        let binding = try StorageBinding(id: "instant", configurationRevision: 1)
        let storage = try LocalResourceStorage(root: root.appendingPathComponent("objects"), binding: binding)
        let registry = try ResourceStorageRegistry(storages: [storage], defaultBinding: binding)
        let provider = try LocalFilesystemMediaProvider(
            rootDirectory: root.appendingPathComponent("uploads"),
            targetBaseURL: #require(URL(string: "https://resource.invalid")),
            signingKey: Data(repeating: 7, count: 32)
        )

        // Pre-seed an already-scanned, available blob owned by actorA
        let payload = Data("GIF89a-fake-sticker-bytes-for-instant-upload".utf8)
        let digest = Data(SHA256.hash(data: payload))
        let checksum = try ResourceChecksum(sha256WireBytes: digest)
        let sourceRef = try storage.allocate()
        actor OneShotBytes {
            private var remaining: Data?
            init(_ data: Data) { remaining = data }
            func next() -> Data? { defer { remaining = nil }; return remaining }
        }
        let streamBox = OneShotBytes(payload)
        let facts = try await storage.write(
            sourceRef,
            byteCount: Int64(payload.count),
            sha256: digest,
            bytes: ResourceByteStream { await streamBox.next() }
        )

        let actorA = UserID(uuid: UUID())
        let actorB = UserID(uuid: UUID())
        let device = DeviceID(uuid: UUID())
        let room = RoomID(uuid: UUID())

        let port = InMemoryInstantUploadPort(
            visibleOwner: try #require(actorA.uuidValue),
            source: ResourceInstantUploadSource(
                facts: facts,
                pixelWidth: 240,
                pixelHeight: 240,
                durationMilliseconds: nil,
                previews: [:]
            )
        )
        let service = try ResourceService(
            resolve: { _, _, _, _ in port },
            registry: registry,
            transports: [LocalResourceUploadTransport(binding: binding, provider: provider)],
            maximumBytes: 10 * 1_024 * 1_024,
            allocate: { _ in try storage.allocate() }
        )

        // 1. actorA uploads the exact same SHA-256 -> instant upload HIT!
        let requestA = try ResourceUploadRequest(
            operationID: .init(uuid: UUID()),
            mediaID: .init(uuid: UUID()),
            usage: .messageAttachment(room),
            contentType: "image/gif",
            byteCount: Int64(payload.count),
            checksum: checksum,
            clientModes: [.httpPut],
            displayName: .init("sticker.gif")
        )
        let sessionA = try await service.create(requestA, actor: actorA, device: device)
        #expect(sessionA.state == .completed)
        #expect(sessionA.resourceState == .ready)
        #expect(sessionA.bindableUntil != nil)
        let completedPlacement = try #require(await port.completedPlacement)
        #expect(completedPlacement != sourceRef) // independent storage key copied server-side
        let inspected = try await storage.inspect(completedPlacement)
        #expect(inspected.sha256 == digest)
        #expect(inspected.byteCount == Int64(payload.count))

        // 2. Unrelated actorB submits the exact same SHA-256 -> NO cross-user oracle, returns normal .created!
        let requestB = try ResourceUploadRequest(
            operationID: .init(uuid: UUID()),
            mediaID: .init(uuid: UUID()),
            usage: .messageAttachment(room),
            contentType: "image/gif",
            byteCount: Int64(payload.count),
            checksum: checksum,
            clientModes: [.httpPut],
            displayName: .init("sticker.gif")
        )
        let sessionB = try await service.create(requestB, actor: actorB, device: device)
        #expect(sessionB.state == .created)
        #expect(sessionB.resourceState == .pending)
        #expect(sessionB.bindableUntil == nil)

        // 3. Idempotent retry after destination placement already holds the copied object
        // reconciles cleanly without failing and completes immediately.
        let retryPlacement = try storage.allocate()
        let retryStreamBox = OneShotBytes(payload)
        _ = try await storage.write(
            retryPlacement,
            byteCount: Int64(payload.count),
            sha256: digest,
            bytes: ResourceByteStream { await retryStreamBox.next() }
        )
        await port.setForcedNextPlacement(retryPlacement)
        let requestRetry = try ResourceUploadRequest(
            operationID: .init(uuid: UUID()),
            mediaID: .init(uuid: UUID()),
            usage: .messageAttachment(room),
            contentType: "image/gif",
            byteCount: Int64(payload.count),
            checksum: checksum,
            clientModes: [.httpPut],
            displayName: .init("sticker.gif")
        )
        let sessionRetry = try await service.create(requestRetry, actor: actorA, device: device)
        #expect(sessionRetry.state == .completed)
        #expect(sessionRetry.resourceState == .ready)
        #expect(await port.completedPlacement == retryPlacement)

        // 4. Expired session replay must NOT be promoted via instant upload.
        await port.setForcedNextExpiry(Date().addingTimeInterval(-60))
        let requestExpired = try ResourceUploadRequest(
            operationID: .init(uuid: UUID()),
            mediaID: .init(uuid: UUID()),
            usage: .messageAttachment(room),
            contentType: "image/gif",
            byteCount: Int64(payload.count),
            checksum: checksum,
            clientModes: [.httpPut],
            displayName: .init("sticker.gif")
        )
        let sessionExpired = try await service.create(requestExpired, actor: actorA, device: device)
        #expect(sessionExpired.state == .created)
        #expect(sessionExpired.resourceState == .pending)
    }
}

private actor InMemoryInstantUploadPort: ResourceLifecyclePort, ResourceInstantUploadMatching {
    nonisolated let authorizationExpiresAt: Date? = nil
    nonisolated let backgroundDelegationExpiresAt: Date? = nil

    private let visibleOwner: UUID
    private let source: ResourceInstantUploadSource
    private var sessions: [UUID: ResourceUploadSnapshot] = [:]
    private(set) var completedPlacement: StoredObjectReference?
    private var forcedNextPlacement: StoredObjectReference?
    private var forcedNextExpiry: Date?

    init(visibleOwner: UUID, source: ResourceInstantUploadSource) {
        self.visibleOwner = visibleOwner
        self.source = source
    }

    func setForcedNextPlacement(_ ref: StoredObjectReference?) {
        forcedNextPlacement = ref
    }

    func setForcedNextExpiry(_ date: Date?) {
        forcedNextExpiry = date
    }

    func create(
        request: ResourceUploadRequest,
        home: ResourceHome,
        actor: UserID,
        device: DeviceID,
        allocate: @escaping @Sendable () throws -> StoredObjectReference,
        expiresAt: Date,
        now: Date
    ) async throws -> ResourceUploadSnapshot {
        let sessionID = UUID()
        let placement: StoredObjectReference
        if let forced = forcedNextPlacement {
            forcedNextPlacement = nil
            placement = forced
        } else {
            placement = try allocate()
        }
        let resolvedExpiry: Date
        if let forced = forcedNextExpiry {
            forcedNextExpiry = nil
            resolvedExpiry = forced
        } else {
            resolvedExpiry = expiresAt
        }
        let snapshot = ResourceUploadSnapshot(
            sessionID: sessionID,
            mediaID: try request.mediaID.requireUUID(),
            generation: 1,
            phase: .created,
            mediaPhase: .pendingUpload,
            request: request,
            placement: placement,
            expiresAt: resolvedExpiry,
            claimToken: nil
        )
        sessions[sessionID] = snapshot
        return snapshot
    }

    func uploadUsage(session: UUID, actor: UUID, device: UUID) async throws -> ResourceUsage {
        guard let item = sessions[session] else { throw ResourceProviderError.notFound }
        return item.request.usage
    }

    func upload(session: UUID, actor: UUID, device: UUID) async throws -> ResourceUploadSnapshot {
        guard let item = sessions[session] else { throw ResourceProviderError.notFound }
        return item
    }

    func claimUploadFinalize(session: UUID, generation: Int64, actor: UUID, device: UUID, now: Date) async throws -> ResourceUploadSnapshot {
        throw ResourceProviderError.unsupportedCapability
    }

    func publishUpload(_ claim: ResourceUploadSnapshot, facts: StoredObjectFacts, actor: UUID, device: UUID, now: Date) async throws {
        throw ResourceProviderError.unsupportedCapability
    }

    func cancelUpload(session: UUID, generation: Int64, actor: UUID, device: UUID, now: Date) async throws -> ResourceUploadSnapshot {
        throw ResourceProviderError.unsupportedCapability
    }

    func findInstantUploadSource(
        sha256: Data,
        byteCount: Int64,
        contentType: String,
        excludingMediaID: UUID,
        actor: UUID
    ) async throws -> ResourceInstantUploadSource? {
        guard actor == visibleOwner,
              sha256 == source.facts.sha256,
              byteCount == source.facts.byteCount else {
            return nil
        }
        return source
    }

    func completeInstantUpload(
        _ row: ResourceUploadSnapshot,
        facts: StoredObjectFacts,
        pixelWidth: Int?,
        pixelHeight: Int?,
        durationMilliseconds: Int64?,
        thumbHash: Data?,
        actor: UUID,
        device: UUID,
        now: Date
    ) async throws -> ResourceUploadSnapshot {
        completedPlacement = facts.reference
        let updated = ResourceUploadSnapshot(
            sessionID: row.sessionID,
            mediaID: row.mediaID,
            generation: row.generation,
            phase: .completed,
            mediaPhase: .available,
            request: row.request,
            placement: row.placement,
            expiresAt: row.expiresAt,
            claimToken: nil
        )
        sessions[row.sessionID] = updated
        return updated
    }
}
