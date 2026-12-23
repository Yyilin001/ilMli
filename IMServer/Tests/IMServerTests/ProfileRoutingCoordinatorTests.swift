import Foundation
import IMActorContracts
import IMCore
import Testing
@testable import IMServerApplication

/// The transport carries the real encoded packets over two independent
/// links. Only the database, authority and socket are in-memory test doubles.
@Suite(.timeLimit(.minutes(1)))
struct ProfileRoutingCoordinatorTests {
    @Test("queue order and the oldest deadline survive superseding changes and compaction")
    func pendingOrder() throws {
        var pending = ProfileInterestCoordinator.PendingInterests()
        let keys = (0..<1_024).map { _ in ProfileInterestKey(kind: .viewer, userID: .init(uuid: UUID())) }
        let start = ContinuousClock.now
        for key in keys { try pending.insert(key, at: start) }
        let first = (0..<512).compactMap { _ in pending.popFirst() }
        #expect(first == Array(keys.prefix(512)))
        for key in keys.reversed() { try pending.insert(key, at: start + .seconds(1)) }
        #expect(pending.count == keys.count)
        #expect(pending.oldest == start)
        let retained = (0..<512).compactMap { _ in pending.popFirst() }
        #expect(retained == Array(keys.suffix(512)))
        #expect(pending.oldest == start + .seconds(1))
        let appended = (0..<512).compactMap { _ in pending.popFirst() }
        #expect(appended == Array(keys.prefix(512).reversed()))
        #expect(pending.isEmpty)
    }

    @Test("a late subscription acknowledgement forces resubscription even when the previous probe is still healthy")
    func delayedRegistration() async throws {
        try await withRouting(registrationTimeout: .milliseconds(50)) { fixture in
            try await routingWait { await fixture.runtime.profileMetrics()["route_ready"] == 1 }
            await fixture.store.delayNextRegistration()
            try await fixture.show()
            try await routingWait { await fixture.store.delayedPacket != nil }
            try await routingWait { await fixture.runtime.profileMetrics()["route_interruptions_total"] == 1 }
            try await routingWait { await fixture.runtime.profileMetrics()["route_ready"] == 1 }
            #expect(await fixture.coordinator.metrics()["interruption_registration_total"] == 1)
        }
    }

    @Test("only one callback may wait for the same registration acknowledgement")
    func overlappingCallbacks() async throws {
        try await withRouting { fixture in
            try await routingWait { await fixture.runtime.profileMetrics()["route_ready"] == 1 }
            await fixture.store.delayNextRegistration()
            try await fixture.show()
            try await routingWait { await fixture.store.delayedPacket != nil }
            let (owner, bytes) = try #require(await fixture.store.delayedPacket)
            let first = Task { try await fixture.coordinator.receive(from: owner, bytes: bytes) }
            defer { first.cancel() }
            try await routingWait { await fixture.coordinator.metrics()["receiving_peers"] == 1 }
            await #expect(throws: ProfileRouteError.stale) {
                try await fixture.coordinator.receive(from: owner, bytes: bytes)
            }
            let receipt = try await first.value
            #expect(try await fixture.coordinator.receive(from: owner, bytes: bytes) == receipt)
            #expect(await fixture.coordinator.metrics()["delivery_duplicates_total"] == 1)
        }
    }

    @Test("an empty gateway binds late interests and admits each delivery once")
    func lateSubscriber() async throws {
        try await withRouting { fixture in
            try await routingWait { await fixture.runtime.profileMetrics()["route_ready"] == 1 }
            try await fixture.show()
            try await routingWait { await fixture.coordinator.metrics()["registered_keys"] == 2 }
            try await routingWait { await fixture.store.received.count >= 2 }
            let baseline = await fixture.store.received.count
            try await fixture.store.commit(user: .init(uuid: UUID()))
            try await fixture.store.commit(user: fixture.author)
            try await routingWait { await fixture.store.received.last == 2 }
            try await routingWait { await fixture.partition.metrics()["delivery_batches_total"] == 1 }
            #expect(await fixture.store.received.count == baseline + 1)
            #expect(await fixture.runtime.profileMetrics()["route_received_total"] == 1)
            #expect(await fixture.runtime.profileMetrics()["route_applied_total"] == 1)
            #expect(await fixture.runtime.profileMetrics()["route_interruptions_total"] == 0)
            #expect(await fixture.coordinator.metrics()["delivery_duplicates_total"] == 1)
            #expect(await fixture.store.rejectedWrongPeer)
            #expect(await fixture.store.rejectedWrongPartition)
            #expect(await fixture.partition.metrics()["target_misses_total"] == 1)
            await fixture.runtime.dispatcher.unregister(connectionID: fixture.connection)
            try await routingWait { await fixture.partition.metrics()["subscriptions"] == 0 }
        }
    }

    @Test("interests present before startup are reread after registration")
    func initialInterests() async throws {
        try await withRouting(subscribeFirst: true) { fixture in
            try await routingWait { await fixture.runtime.profileMetrics()["route_ready"] == 1 }
            #expect(await fixture.coordinator.metrics()["covered_keys"] == 2)
            try await routingWait { await fixture.store.authorityReads >= 2 }
            try await fixture.store.commit(user: fixture.author)
            try await routingWait { await fixture.store.received.last == 2 }
            #expect(await fixture.runtime.profileMetrics()["route_applied_total"] == 1)
        }
    }

    @Test("a disconnected gateway recovers a missed revision by rebinding without a second edit")
    func lossAndRecovery() async throws {
        try await withRouting(subscribeFirst: true) { fixture in
            try await routingWait { await fixture.runtime.profileMetrics()["route_ready"] == 1 }
            try await routingWait { await fixture.store.received.last == 1 }
            try await fixture.store.disconnectAndCommit()
            try await routingWait { await fixture.runtime.profileMetrics()["route_interruptions_total"] == 1 }
            #expect(await fixture.runtime.profileMetrics()["route_ready"] == 0)
            #expect(await fixture.coordinator.metrics()["covered_keys"] == 0)
            #expect(await fixture.store.received.last == 1)
            let reads = await fixture.store.authorityReads
            await fixture.store.reconnect()
            try await routingWait { await fixture.runtime.profileMetrics()["route_ready"] == 1 }
            try await routingWait { await fixture.store.received.last == 2 }
            #expect(await fixture.store.authorityReads > reads)
            #expect(await fixture.runtime.profileMetrics()["route_applied_total"] == 0)
            #expect(await fixture.runtime.profileMetrics()["route_interruptions_total"] == 1)
            let metrics = await fixture.coordinator.metrics()
            #expect(metrics["interrupted_seconds"] == 0)
            #expect(metrics.filter { $0.key.hasPrefix("interruption_") && $0.key.hasSuffix("_total") }.values.reduce(0, +) == 1)
            try await fixture.store.commit(user: fixture.author)
            try await routingWait { await fixture.store.received.last == 3 }
            #expect(await fixture.runtime.profileMetrics()["route_applied_total"] == 1)
        }
    }

    private func withRouting(subscribeFirst: Bool = false,
                             registrationTimeout: Duration = .seconds(2),
                             run: (RoutingFixture) async throws -> Void) async throws {
        let fixture = try await RoutingFixture(registrationTimeout: registrationTimeout)
        if subscribeFirst { try await fixture.show() }
        let controls = Task { await fixture.coordinator.run() }
        let source = Task {
            var cursor: UInt64 = 0
            while !Task.isCancelled {
                let batch = try await fixture.store.page(after: cursor)
                try await fixture.router.publish(fixture.lease, batch: batch)
                cursor = batch.head
                try await Task.sleep(for: .milliseconds(25))
            }
        }
        let outcome: Result<Void, any Error>
        do { try await run(fixture); outcome = .success(()) }
        catch { outcome = .failure(error) }
        let interruptions = await fixture.runtime.profileMetrics()["route_interruptions_total"]
        controls.cancel()
        source.cancel()
        await controls.value
        #expect(await fixture.runtime.profileMetrics()["route_ready"] == 0)
        #expect(await fixture.runtime.profileMetrics()["route_interruptions_total"] == interruptions)
        let sourceResult = await source.result
        await fixture.partition.close()
        await fixture.store.close()
        await fixture.runtime.close()
        if case let .failure(error) = sourceResult, !(error is CancellationError) { throw error }
        try outcome.get()
    }
}

private struct RoutingFixture: Sendable {
    let author = UserID(uuid: UUID())
    let connection = UUID()
    let lease: ProfilePublisherLease
    let runtime: AuthorPresentationRuntime
    let store: RoutingStore
    let router: ProfileSourceRouter
    let partition: ProfileSubscriptionPartition
    let coordinator: ProfileInterestCoordinator

    init(registrationTimeout: Duration) async throws {
        let store = RoutingStore(author: author)
        let runtime = AuthorPresentationRuntime(configuration: try .init(mergeDelay: .zero),
            ingressConfiguration: try .init(), read: { try await store.authorize($0, identity: $1) },
            closeReader: {})
        await runtime.start()
        let publisher = GatewayRealtimeIdentity(nodeID: "source", serviceID: "core", incarnationID: UUID())
        let owner = GatewayRealtimeIdentity(nodeID: "partition", serviceID: "core", incarnationID: UUID())
        let gateway = GatewayRealtimeDescriptor(identity: .init(nodeID: "ingress", serviceID: "gateway", incarnationID: UUID()),
            endpointReference: Data([1]), address: "localhost", port: 7401)
        let lease = ProfilePublisherLease(sourceID: UUID(), databaseIncarnation: UUID(), identity: publisher,
            epoch: 1, token: UUID(), validUntil: .now + .seconds(60))
        let routes = Dictionary(uniqueKeysWithValues: (0..<256).map { index in
            let token = RealtimeShardToken(partitionID: index, host: owner, epoch: 1, leaseToken: UUID())
            return (index, RealtimeShardDescriptor(token: token, endpointReference: Data([2]), address: "localhost",
                                                    port: 7402, remainingLeaseMilliseconds: 60_000))
        })
        let qualification = UUID()
        let partition = ProfileSubscriptionPartition(qualification: { qualification }, checkLease: { lease },
            validateCallback: { guard $0 == gateway else { throw ProfileRouteError.invalid } },
            callback: { bytes, peer in
                guard peer == gateway else { throw ProfileRouteError.invalid }
                return try await store.deliver(bytes, from: owner, wrong: publisher, routes: routes)
            })
        await partition.install(routes.values.map {
            .init(token: $0.token, deadline: lease.validUntil, qualification: qualification)
        })
        let router = ProfileSourceRouter(port: .init(snapshot: { routes }, send: { bytes, _ in
            try await partition.receive(from: publisher, bytes: bytes)
        }))
        let port = ProfileShardPort(snapshot: { routes }, send: { bytes, _ in
            guard await store.connected else { throw ProfileRouteError.unavailable }
            let reply = try await partition.receive(from: gateway.identity, bytes: bytes)
            try await store.delayIfNeeded(bytes, owner: owner)
            return reply
        })
        let coordinator = ProfileInterestCoordinator(authors: runtime, descriptor: gateway,
            port: port,
            registrationTimeout: registrationTimeout, checkLease: { lease })
        await store.attach(coordinator)
        try await router.publish(lease, batch: .init(head: 0, resetRequired: true, changes: []))
        self.runtime = runtime
        self.store = store
        self.coordinator = coordinator
        self.router = router
        self.partition = partition
        self.lease = lease
    }

    func show() async throws {
        let dispatcher = runtime.dispatcher, connection = connection, store = store
        let room = RoomID(uuid: UUID()), view = UUID()
        let stream = try await dispatcher.register(connectionID: connection,
            identity: .init(userID: .init(uuid: UUID()), deviceID: .init(uuid: UUID()), capabilityProfile: "standard"),
            send: { bytes, _ in
                guard let receipt = try? await store.receive(bytes) else { return .discarded }
                await dispatcher.acknowledge(connectionID: connection, receipt: receipt)
                return .enqueued
            })
        #expect(await dispatcher.activateView(connectionID: connection,
            start: try .init(streamID: stream, viewID: view, messageRoomIDs: [room])))
        #expect(await dispatcher.replaceVisibleInterests(connectionID: connection, interests: try .init(
            streamID: stream, viewID: view, sequence: 1, keys: [.init(userID: author, context: .room(room))])))
    }
}

private actor RoutingStore {
    let author: UserID
    private var events: [AuthorProfileChange] = []
    private var revision: UInt64 = 1
    private var coordinator: ProfileInterestCoordinator?
    private(set) var connected = true
    private(set) var authorityReads = 0
    private(set) var received: [UInt64] = []
    private(set) var rejectedWrongPeer = false
    private(set) var rejectedWrongPartition = false
    private var delayRegistration = false
    private(set) var delayedPacket: (GatewayRealtimeIdentity, Data)?

    func delayNextRegistration() { delayRegistration = true }
    func delayIfNeeded(_ bytes: Data, owner: GatewayRealtimeIdentity) async throws {
        guard delayRegistration else { return }
        var packet = try ProfilePacket.decode(bytes)
        guard packet.operation == ProfileOperation.update.rawValue, !packet.parts.isEmpty else { return }
        delayRegistration = false
        packet.operation = ProfileOperation.deliver.rawValue
        packet.serial = 1
        packet.parts = []
        delayedPacket = (owner, try packet.encoded())
        try await Task.sleep(for: .milliseconds(350))
    }

    init(author: UserID) { self.author = author }
    func attach(_ value: ProfileInterestCoordinator) { coordinator = value }
    func close() { coordinator = nil }
    func disconnectAndCommit() throws { connected = false; try commit(user: author) }
    func reconnect() { connected = true }

    func commit(user: UserID) throws {
        if user == author { revision += 1 }
        events.append(try .init(sequence: UInt64(events.count + 1), userID: user, revision: revision))
    }

    func page(after cursor: UInt64) throws -> AuthorProfileChangeBatch {
        try .init(head: UInt64(events.count), resetRequired: false, changes: Array(events.dropFirst(Int(cursor))))
    }

    func deliver(_ bytes: Data, from owner: GatewayRealtimeIdentity, wrong: GatewayRealtimeIdentity,
                 routes: [Int: RealtimeShardDescriptor]) async throws -> Data {
        guard connected, let coordinator else { throw ProfileRouteError.unavailable }
        var forged = try ProfilePacket.decode(bytes)
        let part = try #require(forged.parts.first)
        let other = try #require(routes[(Int(part.partition) + 1) % 256])
        forged.parts = [ProfilePart(other.token, part.keys)]
        do { _ = try await coordinator.receive(from: wrong, bytes: bytes) }
        catch ProfileRouteError.stale { rejectedWrongPeer = true }
        do { _ = try await coordinator.receive(from: owner, bytes: forged.encoded()) }
        catch ProfileRouteError.invalid { rejectedWrongPartition = true }
        let receipt = try await coordinator.receive(from: owner, bytes: bytes)
        let retry = try await coordinator.receive(from: owner, bytes: bytes)
        #expect(receipt == retry)
        return receipt
    }

    func authorize(_ request: ProfilePresentationBatchRequest,
                   identity: AuthenticatedConnection) throws -> ProfilePresentationBatchResponse {
        authorityReads += 1
        let key = try #require(request.keys.first)
        let view = try ProfileView(userID: key.userID, publicIdentity: .init(userID: key.userID,
            handle: .init("author"), displayName: "Author", accountKind: .regular), avatar: nil, state: .active,
            revision: #require(.init(rawValue: revision)), visibilityRevision: #require(.init(rawValue: 1)))
        let now = Date()
        let lease = try PresentationAccessLease(actorUserID: identity.userID, deviceID: identity.deviceID,
            key: key, profileRevision: view.revision, visibilityRevision: view.visibilityRevision,
            contextRevision: 3, observedAt: now, validUntil: now.addingTimeInterval(120))
        let profile = try AuthorizedProfilePresentation(view: view, lease: lease)
        return try .init(serverNowUnixMilliseconds: Int64(now.timeIntervalSince1970 * 1_000),
                         results: [.presentation(profile, avatar: nil)])
    }

    func receive(_ bytes: Data) throws -> AuthorPresentationReceipt {
        let delta = try AuthorPresentationDelta.decode(bytes)
        guard case let .presentation(profile, _) = delta.batch.results[0] else { throw ProfileRouteError.invalid }
        received.append(profile.view.revision.rawValue)
        return try .init(streamID: delta.streamID, viewID: delta.viewID, sequence: delta.sequence,
                         keys: [profile.lease.key], minimumRemainingMilliseconds: 10_000)
    }
}

private func routingWait(_ predicate: @Sendable () async -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(8)
    while !(await predicate()) {
        guard .now < end else { throw ProfileRouteError.unavailable }
        try await Task.sleep(for: .milliseconds(10))
    }
}
