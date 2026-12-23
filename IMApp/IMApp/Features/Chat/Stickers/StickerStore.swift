import CryptoKit
import Foundation
import ImageIO
import IMClientKit
import IMCore
import Observation
import SwiftUI

/// Pure, testable shortcut index supporting exact-match priority and prefix matching.
struct StickerShortcutIndex: Sendable {
    private struct Entry: Sendable {
        let foldedShortcut: String
        let record: LocalAccountSticker
    }

    private let entries: [Entry]

    init(stickers: [LocalAccountSticker]) {
        var built: [Entry] = []
        built.reserveCapacity(stickers.count * 2)
        for record in stickers {
            for shortcut in record.sticker.shortcuts {
                let folded = Self.fold(shortcut)
                guard !folded.isEmpty else { continue }
                built.append(Entry(foldedShortcut: folded, record: record))
            }
        }
        self.entries = built
    }

    func matches(for draft: String, limit: Int = 8) -> [LocalAccountSticker] {
        guard limit > 0 else { return [] }
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: \.isNewline),
              trimmed.count <= AccountStickerLimits.maxShortcutLength else {
            return []
        }
        let query = Self.fold(trimmed)
        guard !query.isEmpty else { return [] }

        var exact: [LocalAccountSticker] = []
        var prefix: [LocalAccountSticker] = []
        var seen: Set<UUID> = []

        for entry in entries where entry.foldedShortcut == query {
            if seen.insert(entry.record.id).inserted {
                exact.append(entry.record)
                if exact.count >= limit { return exact }
            }
        }
        for entry in entries where entry.foldedShortcut.hasPrefix(query) && entry.foldedShortcut != query {
            if seen.insert(entry.record.id).inserted {
                prefix.append(entry.record)
                if exact.count + prefix.count >= limit { break }
            }
        }
        return exact + prefix
    }

    static func fold(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}

/// Account-scoped sticker store backed by SQLite (`account_stickers`), content-addressed
/// `ResourceCenter` file storage with per-sticker consumer refcounts, and optional
/// server synchronization (`/api/me/stickers`).
@MainActor
@Observable
final class StickerStore {
    enum SaveOutcome: Equatable, Sendable {
        case saved(LocalAccountSticker)
        case alreadyExists(LocalAccountSticker)
        case tooLarge
        case failed(String)
    }

    private(set) var stickers: [LocalAccountSticker] = []
    private(set) var isSyncing = false
    private(set) var feedbackMessage: String?

    @ObservationIgnored private var shortcutIndex = StickerShortcutIndex(stickers: [])
    @ObservationIgnored private let localStore: GRDBLocalSyncStore
    @ObservationIgnored private let resources: ResourceCenter
    @ObservationIgnored private let remoteClient: (any AccountStickerClient)?
    @ObservationIgnored private var inFlightDownloads: [String: Task<LocalResourceFileID?, Never>] = [:]
    @ObservationIgnored private var inFlightMessageSyncs: [UUID: Task<LocalAccountSticker?, Never>] = [:]
    @ObservationIgnored private var pendingUploadPromotions: [String: Set<UUID>] = [:]
    @ObservationIgnored private var observationTask: Task<Void, Never>?
    @ObservationIgnored private var serverUnsupported = false

    init(
        localStore: GRDBLocalSyncStore,
        resources: ResourceCenter,
        remoteClient: (any AccountStickerClient)? = nil
    ) {
        self.localStore = localStore
        self.resources = resources
        self.remoteClient = remoteClient
    }

    func start() {
        guard observationTask == nil else { return }
        observationTask = Task { [weak self] in
            guard let self else { return }
            await self.reloadLocal()
            await self.refreshFromServer()
            do {
                for try await _ in await self.localStore.accountStickerChanges() {
                    guard !Task.isCancelled else { return }
                    await self.reloadLocal()
                }
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }
    }

    func stop() {
        observationTask?.cancel()
        observationTask = nil
        for task in inFlightDownloads.values { task.cancel() }
        inFlightDownloads.removeAll()
        for task in inFlightMessageSyncs.values { task.cancel() }
        inFlightMessageSyncs.removeAll()
        pendingUploadPromotions.removeAll()
    }

    func clearFeedback() {
        feedbackMessage = nil
    }

    func reportFeedback(_ message: String) {
        feedbackMessage = message
    }

    func matchingStickers(for draft: String, limit: Int = 8) -> [LocalAccountSticker] {
        shortcutIndex.matches(for: draft, limit: limit)
    }

    func reloadLocal() async {
        do {
            let loaded = try await localStore.listAccountStickers()
            stickers = loaded
            shortcutIndex = StickerShortcutIndex(stickers: loaded)
        } catch {
            // Keep last known stickers if SQLite is momentarily busy.
        }
    }

    func refreshFromServer() async {
        guard let remoteClient, !serverUnsupported, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        await flushPendingMutations()
        guard !serverUnsupported, !Task.isCancelled else { return }
        do {
            let page = try await remoteClient.list()
            try await localStore.applyRemoteAccountStickers(page.items)
            await reloadLocal()
        } catch AccountStickerClientError.endpointUnavailable {
            serverUnsupported = true
        } catch {
            // Silently tolerate offline / transient network errors; local stickers remain usable.
        }
    }

    /// Saves an image or GIF from a chat message as a sticker.
    /// Deduplicates by `(checksum, byteCount)` locally and reuses existing local cached bytes
    /// as well as zero-upload server-side retention when synced.
    @discardableResult
    func saveFromMessage(
        roomID: RoomID,
        messageID: MessageID,
        media: MediaReference,
        presentation: MediaPresentation,
        downloadedFile: DownloadedConversationMedia?
    ) async -> SaveOutcome {
        guard presentation.kind == .image || presentation.kind == .animatedImage else {
            return setFeedbackOutcome(.failed("仅支持将图片或 GIF 动图存为表情包。"))
        }
        guard presentation.byteCount <= AccountStickerLimits.maxStickerBytes else {
            return setFeedbackOutcome(.tooLarge)
        }

        // Read bytes from the downloaded/cached message file so we have verified SHA-256 + dimensions
        // immediately offline and can share the exact `resource_files` entry without duplication.
        var fileBytes: Data?
        if let downloadedFile {
            if let lease = try? await downloadedFile.borrowFile() {
                fileBytes = try? Data(contentsOf: lease.fileURL, options: [.mappedIfSafe])
                await lease.release()
            }
        }
        guard let data = fileBytes, !data.isEmpty else {
            return setFeedbackOutcome(.failed("请等待图片加载完成后再存为表情包。"))
        }
        guard Int64(data.count) <= AccountStickerLimits.maxStickerBytes else {
            return setFeedbackOutcome(.tooLarge)
        }

        let checksum: ResourceChecksum
        do {
            checksum = try Self.sha256Checksum(of: data)
        } catch {
            return setFeedbackOutcome(.failed("无法校验图片内容。"))
        }

        // Fast content-addressed dedup before writing anything
        if let existing = try? await localStore.accountStickerByContent(checksum: checksum, byteCount: Int64(data.count)) {
            feedbackMessage = "已在表情包中"
            return .alreadyExists(existing)
        }

        let dims = Self.extractDimensions(from: data)
        let width = presentation.resourceDescriptor?.pixelWidth ?? dims?.width
        let height = presentation.resourceDescriptor?.pixelHeight ?? dims?.height
        let contentType = Self.resolvedImageContentType(declared: presentation.contentType, data: data)

        do {
            // Reuses existing physical file in ResourceFileStore if identical `(checksum, byteCount)` already exists!
            let fileID = try await resources.storeStickerData(data, checksum: checksum)
            let nowMS = Int64(Date().timeIntervalSince1970 * 1000)
            let newID = UUID()
            let sticker = AccountSticker(
                id: newID,
                mediaID: media.mediaID,
                contentType: contentType,
                byteCount: Int64(data.count),
                checksum: checksum,
                pixelWidth: width,
                pixelHeight: height,
                shortcuts: [],
                sortOrder: nowMS,
                createdAtMS: nowMS,
                updatedAtMS: nowMS
            )
            let record = LocalAccountSticker(
                sticker: sticker,
                localFileID: fileID,
                syncState: .local,
                sourceRoomID: roomID,
                sourceMessageID: messageID
            )
            let result = try await localStore.saveAccountSticker(record, protectFileID: fileID)
            await reloadLocal()

            if result.deduplicated {
                feedbackMessage = "已在表情包中"
                return .alreadyExists(result.record)
            }

            // Fire zero-upload server sync in background (deduplicated via inFlightMessageSyncs)
            Task { [weak self] in
                _ = await self?.syncCreatedFromMessage(
                    localID: result.record.id,
                    roomID: roomID,
                    messageID: messageID,
                    mediaID: media.mediaID,
                    shortcuts: []
                )
            }
            feedbackMessage = "已存为表情包"
            return .saved(result.record)
        } catch {
            return setFeedbackOutcome(.failed("保存表情包失败，请稍后重试。"))
        }
    }

    /// Adds a local photo or animated GIF picked from the user's library into the sticker collection.
    @discardableResult
    func addFromLibrary(photo: NormalizedPhoto) async -> SaveOutcome {
        guard !photo.data.isEmpty else {
            return setFeedbackOutcome(.failed("无法读取所选图片。"))
        }
        guard Int64(photo.data.count) <= AccountStickerLimits.maxStickerBytes else {
            return setFeedbackOutcome(.tooLarge)
        }
        let checksum: ResourceChecksum
        do {
            checksum = try Self.sha256Checksum(of: photo.data)
        } catch {
            return setFeedbackOutcome(.failed("无法校验图片内容。"))
        }

        if let existing = try? await localStore.accountStickerByContent(checksum: checksum, byteCount: Int64(photo.data.count)) {
            feedbackMessage = "该图片已在表情包中"
            return .alreadyExists(existing)
        }

        let dims = photo.imageDimensions.map { ($0.width, $0.height) } ?? Self.extractDimensions(from: photo.data)
        let contentType = Self.resolvedImageContentType(declared: photo.contentType, data: photo.data)
        do {
            let fileID = try await resources.storeStickerData(photo.data, checksum: checksum)
            let nowMS = Int64(Date().timeIntervalSince1970 * 1000)
            let newID = UUID()
            let sticker = AccountSticker(
                id: newID,
                mediaID: MediaID(uuid: UUID()),
                contentType: contentType,
                byteCount: Int64(photo.data.count),
                checksum: checksum,
                pixelWidth: dims?.0,
                pixelHeight: dims?.1,
                shortcuts: [],
                sortOrder: nowMS,
                createdAtMS: nowMS,
                updatedAtMS: nowMS
            )
            let record = LocalAccountSticker(
                sticker: sticker,
                localFileID: fileID,
                syncState: .local
            )
            let result = try await localStore.saveAccountSticker(record, protectFileID: fileID)
            await reloadLocal()
            if result.deduplicated {
                feedbackMessage = "该图片已在表情包中"
                return .alreadyExists(result.record)
            }
            feedbackMessage = "已添加到表情包"
            return .saved(result.record)
        } catch {
            return setFeedbackOutcome(.failed("添加表情包失败，请稍后重试。"))
        }
    }

    func updateShortcuts(for id: UUID, shortcuts: [String]) async {
        let normalized = AccountStickerLimits.normalizeShortcuts(shortcuts)
        do {
            guard let updated = try await localStore.updateAccountSticker(id: id, shortcuts: normalized) else { return }
            await reloadLocal()
            if updated.syncState == .pendingUpdate, let remoteClient, !serverUnsupported {
                do {
                    let remote = try await remoteClient.update(
                        id: id,
                        request: AccountStickerUpdateRequest(shortcuts: normalized)
                    )
                    try await localStore.markAccountStickerSynced(localID: id, remote: remote)
                    await reloadLocal()
                } catch AccountStickerClientError.endpointUnavailable {
                    serverUnsupported = true
                } catch {}
            }
        } catch {}
    }

    func moveToFront(id: UUID) async {
        let nowMS = Int64(Date().timeIntervalSince1970 * 1000)
        let maxSort = stickers.map(\.sticker.sortOrder).max() ?? nowMS
        let nextSort = max(nowMS, maxSort + 1)
        do {
            guard let updated = try await localStore.updateAccountSticker(id: id, sortOrder: nextSort, nowMS: nowMS) else { return }
            await reloadLocal()
            if updated.syncState == .pendingUpdate, let remoteClient, !serverUnsupported {
                do {
                    let remote = try await remoteClient.update(
                        id: id,
                        request: AccountStickerUpdateRequest(sortOrder: nextSort)
                    )
                    try await localStore.markAccountStickerSynced(localID: id, remote: remote)
                    await reloadLocal()
                } catch AccountStickerClientError.endpointUnavailable {
                    serverUnsupported = true
                } catch {}
            }
        } catch {}
    }

    func delete(id: UUID) async {
        let wasSynced = stickers.first(where: { $0.id == id })?.syncState != .local
        do {
            try await localStore.deleteAccountSticker(id: id, purgeIfLocalOnly: true)
            await reloadLocal()
            if wasSynced, let remoteClient, !serverUnsupported {
                do {
                    try await remoteClient.delete(id: id)
                    try await localStore.purgeDeletedAccountSticker(id: id)
                } catch AccountStickerClientError.endpointUnavailable {
                    serverUnsupported = true
                } catch {}
            }
        } catch {}
    }

    /// Resolves and borrows a verified local file lease for a sticker, reusing any
    /// already-cached file matching `(checksum, byteCount)` across messages/stickers
    /// and coalescing concurrent downloads by content digest.
    func borrowFile(for record: LocalAccountSticker) async throws -> ResourceFileLease {
        if let fileID = record.localFileID,
           let lease = try? await resources.borrowStickerFile(fileID) {
            return lease
        }
        if let matched = try? await resources.matchingStickerFileID(
            checksum: record.sticker.checksum,
            byteCount: record.sticker.byteCount
        ) {
            try? await localStore.attachAccountStickerLocalFile(id: record.id, fileID: matched)
            if let lease = try? await resources.borrowStickerFile(matched) {
                return lease
            }
        }

        let contentKey = "\(record.sticker.checksum.value):\(record.sticker.byteCount)"
        let downloadTask: Task<LocalResourceFileID?, Never>
        if let existing = inFlightDownloads[contentKey] {
            downloadTask = existing
        } else {
            let client = remoteClient
            let resources = self.resources
            let expectedChecksum = record.sticker.checksum
            let expectedBytes = record.sticker.byteCount
            let stickerID = record.id
            let task = Task<LocalResourceFileID?, Never> {
                guard let client else { return nil }
                do {
                    let data = try await client.downloadContent(id: stickerID)
                    guard Int64(data.count) == expectedBytes else { return nil }
                    let actual = try Self.sha256Checksum(of: data)
                    guard actual == expectedChecksum else { return nil }
                    return try await resources.storeStickerData(data, checksum: expectedChecksum)
                } catch {
                    return nil
                }
            }
            inFlightDownloads[contentKey] = task
            downloadTask = task
        }

        let resolvedFileID = await downloadTask.value
        inFlightDownloads.removeValue(forKey: contentKey)
        guard let resolvedFileID else { throw ResourceStorageError.unavailable }
        try? await localStore.attachAccountStickerLocalFile(id: record.id, fileID: resolvedFileID)
        return try await resources.borrowStickerFile(resolvedFileID)
    }

    struct PromotionCandidate: Sendable {
        let messageID: MessageID
        let mediaID: MediaID
        let byteCount: Int64
        let contentType: String
        let checksum: ResourceChecksum?
    }

    func markPendingUploadPromotion(stickerID: UUID, in roomID: String) {
        pendingUploadPromotions[roomID, default: []].insert(stickerID)
    }

    func hasPendingUploadPromotion(in roomID: String) -> Bool {
        !(pendingUploadPromotions[roomID]?.isEmpty ?? true)
    }

    /// Promotes album-added `.local` stickers to `.synced` once their first uploaded
    /// chat message commits, so all subsequent sends across any room use 0-byte server import.
    func promotePendingLocalStickers(in roomIDString: String, candidates: [PromotionCandidate]) async {
        guard !serverUnsupported,
              let pendingIDs = pendingUploadPromotions[roomIDString],
              !pendingIDs.isEmpty,
              let roomID = try? RoomID(roomIDString) else {
            return
        }
        for stickerID in pendingIDs {
            let existingRecord: LocalAccountSticker?
            if let inMemory = stickers.first(where: { $0.id == stickerID }) {
                existingRecord = inMemory
            } else {
                existingRecord = try? await localStore.accountSticker(id: stickerID)
            }
            guard let record = existingRecord else {
                pendingUploadPromotions[roomIDString]?.remove(stickerID)
                continue
            }
            if record.syncState == .synced || record.syncState == .pendingUpdate {
                pendingUploadPromotions[roomIDString]?.remove(stickerID)
                continue
            }
            let matched = candidates.first { candidate in
                if let checksum = candidate.checksum {
                    return checksum == record.sticker.checksum && candidate.byteCount == record.sticker.byteCount
                }
                return candidate.byteCount == record.sticker.byteCount
                    && candidate.contentType.lowercased() == record.sticker.contentType.lowercased()
            }
            guard let matched else { continue }
            let synced = await syncCreatedFromMessage(
                localID: record.id,
                roomID: roomID,
                messageID: matched.messageID,
                mediaID: matched.mediaID,
                shortcuts: record.sticker.shortcuts
            )
            if synced != nil {
                pendingUploadPromotions[roomIDString]?.remove(stickerID)
            }
        }
        if pendingUploadPromotions[roomIDString]?.isEmpty == true {
            pendingUploadPromotions.removeValue(forKey: roomIDString)
        }
    }

    /// Exports a temporary hard-linked/copied file named `sticker.<ext>` for sending into a chat room.
    /// The caller owns cleaning up the returned temporary directory after staging.
    func prepareTemporaryFileForSend(_ record: LocalAccountSticker) async throws -> URL {
        let lease = try await borrowFile(for: record)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-sticker-send-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(record.sticker.stickerDisplayName)
        do {
            try FileManager.default.copyItem(at: lease.fileURL, to: destination)
            await lease.release()
            return destination
        } catch {
            await lease.release()
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    // MARK: - Private Sync & Helpers

    @discardableResult
    private func syncCreatedFromMessage(
        localID: UUID,
        roomID: RoomID,
        messageID: MessageID,
        mediaID: MediaID,
        shortcuts: [String]
    ) async -> LocalAccountSticker? {
        guard let remoteClient, !serverUnsupported else { return nil }
        if let existingTask = inFlightMessageSyncs[localID] {
            return await existingTask.value
        }
        let localStore = self.localStore
        let task = Task<LocalAccountSticker?, Never> { [weak self] in
            do {
                let remote = try await remoteClient.createFromMessage(
                    id: localID,
                    roomID: roomID,
                    messageID: messageID,
                    mediaID: mediaID,
                    shortcuts: shortcuts
                )
                try await localStore.markAccountStickerSynced(localID: localID, remote: remote)
                await self?.reloadLocal()
                return try? await localStore.accountSticker(id: remote.id)
            } catch AccountStickerClientError.endpointUnavailable {
                await MainActor.run { self?.serverUnsupported = true }
                return nil
            } catch {
                return nil
            }
        }
        inFlightMessageSyncs[localID] = task
        let result = await task.value
        inFlightMessageSyncs.removeValue(forKey: localID)
        return result
    }

    private func flushPendingMutations() async {
        guard let remoteClient, !serverUnsupported else { return }
        guard let pending = try? await localStore.listPendingAccountStickers() else { return }
        for item in pending {
            guard !Task.isCancelled, !serverUnsupported else { return }
            switch item.syncState {
            case .local:
                if let roomID = item.sourceRoomID, let messageID = item.sourceMessageID {
                    await syncCreatedFromMessage(
                        localID: item.id,
                        roomID: roomID,
                        messageID: messageID,
                        mediaID: item.sticker.mediaID,
                        shortcuts: item.sticker.shortcuts
                    )
                }
            case .pendingUpdate:
                do {
                    let remote = try await remoteClient.update(
                        id: item.id,
                        request: AccountStickerUpdateRequest(
                            shortcuts: item.sticker.shortcuts,
                            sortOrder: item.sticker.sortOrder
                        )
                    )
                    try await localStore.markAccountStickerSynced(localID: item.id, remote: remote)
                } catch AccountStickerClientError.endpointUnavailable {
                    serverUnsupported = true
                } catch {}
            case .pendingDelete:
                do {
                    try await remoteClient.delete(id: item.id)
                    try await localStore.purgeDeletedAccountSticker(id: item.id)
                } catch AccountStickerClientError.endpointUnavailable {
                    serverUnsupported = true
                } catch {}
            case .synced:
                break
            }
        }
    }

    private func setFeedbackOutcome(_ outcome: SaveOutcome) -> SaveOutcome {
        switch outcome {
        case .tooLarge:
            feedbackMessage = "表情包不能超过 10 MiB。"
        case .failed(let message):
            feedbackMessage = message
        case .saved, .alreadyExists:
            break
        }
        return outcome
    }

    nonisolated static func sha256Checksum(of data: Data) throws -> ResourceChecksum {
        let digest = SHA256.hash(data: data)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return try ResourceChecksum(value: hex)
    }

    nonisolated private static func extractDimensions(from data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0 else {
            return nil
        }
        let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? (h, w) : (w, h)
    }

    nonisolated private static func resolvedImageContentType(declared: String, data: Data) -> String {
        if data.count >= 6 {
            let header = data.prefix(6)
            if header.starts(with: Data("GIF87a".utf8)) || header.starts(with: Data("GIF89a".utf8)) {
                return "image/gif"
            }
        }
        if data.count >= 8, data.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            return "image/png"
        }
        let lower = declared.lowercased()
        return lower.hasPrefix("image/") ? lower : "image/jpeg"
    }
}

private struct StickerStoreEnvironmentKey: EnvironmentKey {
    static let defaultValue: StickerStore? = nil
}

extension EnvironmentValues {
    var stickerStore: StickerStore? {
        get { self[StickerStoreEnvironmentKey.self] }
        set { self[StickerStoreEnvironmentKey.self] = newValue }
    }
}
