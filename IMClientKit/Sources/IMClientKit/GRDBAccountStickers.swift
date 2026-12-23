import Foundation
import GRDB
import IMCore

public enum AccountStickerSyncState: String, Sendable, Equatable {
    case local
    case synced
    case pendingUpdate = "pending_update"
    case pendingDelete = "pending_delete"
}

public struct LocalAccountSticker: Hashable, Sendable, Identifiable {
    public let sticker: AccountSticker
    public let localFileID: LocalResourceFileID?
    public let syncState: AccountStickerSyncState
    public let sourceRoomID: RoomID?
    public let sourceMessageID: MessageID?

    public var id: UUID { sticker.id }

    public init(
        sticker: AccountSticker,
        localFileID: LocalResourceFileID? = nil,
        syncState: AccountStickerSyncState = .local,
        sourceRoomID: RoomID? = nil,
        sourceMessageID: MessageID? = nil
    ) {
        self.sticker = sticker
        self.localFileID = localFileID
        self.syncState = syncState
        self.sourceRoomID = sourceRoomID
        self.sourceMessageID = sourceMessageID
    }
}

public struct AccountStickerSaveResult: Hashable, Sendable {
    public let record: LocalAccountSticker
    public let deduplicated: Bool
}

extension GRDBLocalSyncStore {
    static let accountStickersSchemaSQL = """
        CREATE TABLE IF NOT EXISTS account_stickers (
            id TEXT PRIMARY KEY,
            media_id TEXT NOT NULL,
            content_type TEXT NOT NULL,
            byte_count INTEGER NOT NULL CHECK(byte_count > 0),
            checksum TEXT NOT NULL CHECK(length(checksum) = 64),
            pixel_width INTEGER,
            pixel_height INTEGER,
            shortcuts_json TEXT NOT NULL DEFAULT '[]',
            sort_order INTEGER NOT NULL,
            created_at_ms INTEGER NOT NULL,
            updated_at_ms INTEGER NOT NULL,
            local_file_id TEXT,
            sync_state TEXT NOT NULL DEFAULT 'local'
                CHECK(sync_state IN ('local','synced','pending_update','pending_delete')),
            source_room_id TEXT,
            source_message_id TEXT
        );
        CREATE INDEX IF NOT EXISTS account_stickers_order
            ON account_stickers(sort_order DESC, created_at_ms DESC, id DESC)
            WHERE sync_state <> 'pending_delete';
        CREATE INDEX IF NOT EXISTS account_stickers_content
            ON account_stickers(checksum, byte_count)
            WHERE sync_state <> 'pending_delete';
        """

    public func listAccountStickers() throws -> [LocalAccountSticker] {
        try databasePool.read { db in
            try Row.fetchAll(db, sql: """
                SELECT * FROM account_stickers
                WHERE sync_state <> 'pending_delete'
                ORDER BY sort_order DESC, created_at_ms DESC, id DESC
                """).map(Self.decodeLocalAccountSticker)
        }
    }

    public func listPendingAccountStickers() throws -> [LocalAccountSticker] {
        try databasePool.read { db in
            try Row.fetchAll(db, sql: """
                SELECT * FROM account_stickers
                WHERE sync_state <> 'synced'
                ORDER BY updated_at_ms ASC, id ASC
                """).map(Self.decodeLocalAccountSticker)
        }
    }

    public func accountSticker(id: UUID) throws -> LocalAccountSticker? {
        try databasePool.read { db in
            try Row.fetchOne(
                db,
                sql: "SELECT * FROM account_stickers WHERE id = ? AND sync_state <> 'pending_delete'",
                arguments: [id.uuidString]
            ).map(Self.decodeLocalAccountSticker)
        }
    }

    public func accountStickerByContent(checksum: ResourceChecksum, byteCount: Int64) throws -> LocalAccountSticker? {
        try databasePool.read { db in
            try Self.fetchStickerByContent(checksum: checksum, byteCount: byteCount, db: db)
        }
    }

    /// Saves a sticker locally with automatic `(checksum, byte_count)` deduplication.
    /// Protects the shared physical file via a per-sticker row in `resource_file_consumers`
    /// (`kind = 'hold'`, `consumer_id = sticker.id`), never a single-row pin.
    public func saveAccountSticker(
        _ record: LocalAccountSticker,
        protectFileID: LocalResourceFileID? = nil
    ) throws -> AccountStickerSaveResult {
        try databasePool.write { db in
            if let existing = try Self.fetchStickerByContent(
                checksum: record.sticker.checksum,
                byteCount: record.sticker.byteCount,
                db: db
            ) {
                var resolvedFileID = existing.localFileID ?? protectFileID ?? record.localFileID
                if resolvedFileID == nil {
                    resolvedFileID = try Self.findPublishedFileID(
                        checksum: existing.sticker.checksum,
                        byteCount: existing.sticker.byteCount,
                        db: db
                    )
                }
                if let resolvedFileID {
                    try Self.attachConsumerHold(stickerID: existing.id, fileID: resolvedFileID, db: db)
                    if existing.localFileID != resolvedFileID {
                        try db.execute(
                            sql: "UPDATE account_stickers SET local_file_id = ? WHERE id = ?",
                            arguments: [resolvedFileID.value.uuidString, existing.id.uuidString]
                        )
                    }
                }
                let refreshed = try Row.fetchOne(
                    db,
                    sql: "SELECT * FROM account_stickers WHERE id = ?",
                    arguments: [existing.id.uuidString]
                ).map(Self.decodeLocalAccountSticker) ?? existing
                return AccountStickerSaveResult(record: refreshed, deduplicated: true)
            }

            var resolvedFileID = protectFileID ?? record.localFileID
            if resolvedFileID == nil {
                resolvedFileID = try Self.findPublishedFileID(
                    checksum: record.sticker.checksum,
                    byteCount: record.sticker.byteCount,
                    db: db
                )
            }

            let shortcutsJSON = Self.encodeShortcuts(record.sticker.shortcuts)
            try db.execute(
                sql: """
                    INSERT INTO account_stickers(
                        id, media_id, content_type, byte_count, checksum,
                        pixel_width, pixel_height, shortcuts_json, sort_order,
                        created_at_ms, updated_at_ms, local_file_id, sync_state,
                        source_room_id, source_message_id
                    )
                    VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET
                        media_id = excluded.media_id,
                        content_type = excluded.content_type,
                        byte_count = excluded.byte_count,
                        checksum = excluded.checksum,
                        pixel_width = COALESCE(excluded.pixel_width, account_stickers.pixel_width),
                        pixel_height = COALESCE(excluded.pixel_height, account_stickers.pixel_height),
                        shortcuts_json = excluded.shortcuts_json,
                        sort_order = excluded.sort_order,
                        updated_at_ms = excluded.updated_at_ms,
                        local_file_id = COALESCE(excluded.local_file_id, account_stickers.local_file_id),
                        sync_state = excluded.sync_state,
                        source_room_id = COALESCE(excluded.source_room_id, account_stickers.source_room_id),
                        source_message_id = COALESCE(excluded.source_message_id, account_stickers.source_message_id)
                    """,
                arguments: [
                    record.id.uuidString,
                    record.sticker.mediaID.rawValue,
                    record.sticker.contentType,
                    record.sticker.byteCount,
                    record.sticker.checksum.value,
                    record.sticker.pixelWidth,
                    record.sticker.pixelHeight,
                    shortcutsJSON,
                    record.sticker.sortOrder,
                    record.sticker.createdAtMS,
                    record.sticker.updatedAtMS,
                    resolvedFileID?.value.uuidString,
                    record.syncState.rawValue,
                    record.sourceRoomID?.rawValue,
                    record.sourceMessageID?.rawValue
                ]
            )
            if let resolvedFileID {
                try Self.attachConsumerHold(stickerID: record.id, fileID: resolvedFileID, db: db)
            }
            let stored = try Row.fetchOne(
                db,
                sql: "SELECT * FROM account_stickers WHERE id = ?",
                arguments: [record.id.uuidString]
            ).map(Self.decodeLocalAccountSticker) ?? record
            return AccountStickerSaveResult(record: stored, deduplicated: false)
        }
    }

    public func attachAccountStickerLocalFile(id: UUID, fileID: LocalResourceFileID) throws {
        try databasePool.write { db in
            guard let row = try Row.fetchOne(
                db,
                sql: "SELECT local_file_id, sync_state FROM account_stickers WHERE id = ?",
                arguments: [id.uuidString]
            ), (row["sync_state"] as String) != AccountStickerSyncState.pendingDelete.rawValue else {
                return
            }
            if let oldRaw: String = row["local_file_id"],
               let oldUUID = UUID(uuidString: oldRaw),
               oldUUID != fileID.value {
                try Self.detachConsumerHold(stickerID: id, fileID: .init(oldUUID), db: db)
            }
            try Self.attachConsumerHold(stickerID: id, fileID: fileID, db: db)
            try db.execute(
                sql: "UPDATE account_stickers SET local_file_id = ? WHERE id = ?",
                arguments: [fileID.value.uuidString, id.uuidString]
            )
        }
    }

    public func updateAccountSticker(
        id: UUID,
        shortcuts: [String]? = nil,
        sortOrder: Int64? = nil,
        nowMS: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) throws -> LocalAccountSticker? {
        try databasePool.write { db in
            guard let row = try Row.fetchOne(
                db,
                sql: "SELECT * FROM account_stickers WHERE id = ? AND sync_state <> 'pending_delete'",
                arguments: [id.uuidString]
            ) else {
                return nil
            }
            let current = try Self.decodeLocalAccountSticker(row)
            let nextShortcuts = shortcuts.map(AccountStickerLimits.normalizeShortcuts) ?? current.sticker.shortcuts
            let nextSortOrder = sortOrder ?? current.sticker.sortOrder
            let nextState: AccountStickerSyncState = current.syncState == .local ? .local : .pendingUpdate
            try db.execute(
                sql: """
                    UPDATE account_stickers
                    SET shortcuts_json = ?, sort_order = ?, updated_at_ms = ?, sync_state = ?
                    WHERE id = ?
                    """,
                arguments: [Self.encodeShortcuts(nextShortcuts), nextSortOrder, nowMS, nextState.rawValue, id.uuidString]
            )
            return try Row.fetchOne(
                db,
                sql: "SELECT * FROM account_stickers WHERE id = ?",
                arguments: [id.uuidString]
            ).map(Self.decodeLocalAccountSticker)
        }
    }

    /// Marks a sticker deleted and removes ONLY this sticker's `resource_file_consumers` hold.
    /// Any other sticker or cache consumer referencing the same `file_id` keeps its hold intact.
    public func deleteAccountSticker(id: UUID, purgeIfLocalOnly: Bool = true) throws {
        try databasePool.write { db in
            guard let row = try Row.fetchOne(
                db,
                sql: "SELECT local_file_id, sync_state FROM account_stickers WHERE id = ?",
                arguments: [id.uuidString]
            ) else {
                return
            }
            if let rawFileID: String = row["local_file_id"], let fileUUID = UUID(uuidString: rawFileID) {
                try Self.detachConsumerHold(stickerID: id, fileID: .init(fileUUID), db: db)
            }
            let state = row["sync_state"] as String
            if purgeIfLocalOnly && state == AccountStickerSyncState.local.rawValue {
                try db.execute(sql: "DELETE FROM account_stickers WHERE id = ?", arguments: [id.uuidString])
            } else {
                try db.execute(
                    sql: "UPDATE account_stickers SET sync_state = 'pending_delete', local_file_id = NULL WHERE id = ?",
                    arguments: [id.uuidString]
                )
            }
        }
    }

    public func purgeDeletedAccountSticker(id: UUID) throws {
        try databasePool.write { db in
            if let rawFileID = try String.fetchOne(
                db,
                sql: "SELECT local_file_id FROM account_stickers WHERE id = ?",
                arguments: [id.uuidString]
            ), let fileUUID = UUID(uuidString: rawFileID) {
                try Self.detachConsumerHold(stickerID: id, fileID: .init(fileUUID), db: db)
            }
            try db.execute(sql: "DELETE FROM account_stickers WHERE id = ?", arguments: [id.uuidString])
        }
    }

    public func markAccountStickerSynced(localID: UUID, remote: AccountSticker) throws {
        try databasePool.write { db in
            let existing = try Row.fetchOne(
                db,
                sql: "SELECT local_file_id FROM account_stickers WHERE id = ?",
                arguments: [localID.uuidString]
            )
            let oldFileID = (existing?["local_file_id"] as String?).flatMap(UUID.init(uuidString:)).map(LocalResourceFileID.init)
            let matchedFileID = try oldFileID ?? Self.findPublishedFileID(
                checksum: remote.checksum,
                byteCount: remote.byteCount,
                db: db
            )
            if localID != remote.id {
                if let oldFileID {
                    try Self.detachConsumerHold(stickerID: localID, fileID: oldFileID, db: db)
                }
                try db.execute(sql: "DELETE FROM account_stickers WHERE id = ?", arguments: [localID.uuidString])
            }
            try db.execute(
                sql: """
                    INSERT INTO account_stickers(
                        id, media_id, content_type, byte_count, checksum,
                        pixel_width, pixel_height, shortcuts_json, sort_order,
                        created_at_ms, updated_at_ms, local_file_id, sync_state,
                        source_room_id, source_message_id
                    )
                    VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', NULL, NULL)
                    ON CONFLICT(id) DO UPDATE SET
                        media_id = excluded.media_id,
                        content_type = excluded.content_type,
                        byte_count = excluded.byte_count,
                        checksum = excluded.checksum,
                        pixel_width = COALESCE(excluded.pixel_width, account_stickers.pixel_width),
                        pixel_height = COALESCE(excluded.pixel_height, account_stickers.pixel_height),
                        shortcuts_json = excluded.shortcuts_json,
                        sort_order = excluded.sort_order,
                        created_at_ms = excluded.created_at_ms,
                        updated_at_ms = excluded.updated_at_ms,
                        local_file_id = COALESCE(excluded.local_file_id, account_stickers.local_file_id),
                        sync_state = 'synced'
                    """,
                arguments: [
                    remote.id.uuidString,
                    remote.mediaID.rawValue,
                    remote.contentType,
                    remote.byteCount,
                    remote.checksum.value,
                    remote.pixelWidth,
                    remote.pixelHeight,
                    Self.encodeShortcuts(remote.shortcuts),
                    remote.sortOrder,
                    remote.createdAtMS,
                    remote.updatedAtMS,
                    matchedFileID?.value.uuidString
                ]
            )
            if let matchedFileID {
                try Self.attachConsumerHold(stickerID: remote.id, fileID: matchedFileID, db: db)
            }
        }
    }

    /// Merges the authoritative remote sticker list into SQLite while preserving
    /// any unsynced local additions, edits, or pending deletions, and automatically
    /// reusing any already-published local files matching `(checksum, byte_count)`.
    public func applyRemoteAccountStickers(_ remote: [AccountSticker]) throws {
        try databasePool.write { db in
            let remoteIDs = Set(remote.map { $0.id.uuidString })
            let existingRows = try Row.fetchAll(db, sql: "SELECT * FROM account_stickers")
            var localByID: [String: Row] = [:]
            for row in existingRows {
                let id: String = row["id"]
                localByID[id] = row
                let state: String = row["sync_state"]
                if state == AccountStickerSyncState.synced.rawValue && !remoteIDs.contains(id) {
                    if let rawFile: String = row["local_file_id"], let fileUUID = UUID(uuidString: rawFile),
                       let stickerUUID = UUID(uuidString: id) {
                        try Self.detachConsumerHold(stickerID: stickerUUID, fileID: .init(fileUUID), db: db)
                    }
                    try db.execute(sql: "DELETE FROM account_stickers WHERE id = ?", arguments: [id])
                }
            }

            for sticker in remote {
                let idStr = sticker.id.uuidString
                if let local = localByID[idStr],
                   let state = AccountStickerSyncState(rawValue: local["sync_state"]),
                   state == .pendingDelete || state == .pendingUpdate {
                    continue
                }
                let existingFileID = (localByID[idStr]?["local_file_id"] as String?)
                    .flatMap(UUID.init(uuidString:))
                    .map(LocalResourceFileID.init)
                let resolvedFileID = try existingFileID ?? Self.findPublishedFileID(
                    checksum: sticker.checksum,
                    byteCount: sticker.byteCount,
                    db: db
                )
                try db.execute(
                    sql: """
                        INSERT INTO account_stickers(
                            id, media_id, content_type, byte_count, checksum,
                            pixel_width, pixel_height, shortcuts_json, sort_order,
                            created_at_ms, updated_at_ms, local_file_id, sync_state,
                            source_room_id, source_message_id
                        )
                        VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', NULL, NULL)
                        ON CONFLICT(id) DO UPDATE SET
                            media_id = excluded.media_id,
                            content_type = excluded.content_type,
                            byte_count = excluded.byte_count,
                            checksum = excluded.checksum,
                            pixel_width = COALESCE(excluded.pixel_width, account_stickers.pixel_width),
                            pixel_height = COALESCE(excluded.pixel_height, account_stickers.pixel_height),
                            shortcuts_json = excluded.shortcuts_json,
                            sort_order = excluded.sort_order,
                            created_at_ms = excluded.created_at_ms,
                            updated_at_ms = excluded.updated_at_ms,
                            local_file_id = COALESCE(excluded.local_file_id, account_stickers.local_file_id),
                            sync_state = 'synced'
                        """,
                    arguments: [
                        idStr,
                        sticker.mediaID.rawValue,
                        sticker.contentType,
                        sticker.byteCount,
                        sticker.checksum.value,
                        sticker.pixelWidth,
                        sticker.pixelHeight,
                        Self.encodeShortcuts(sticker.shortcuts),
                        sticker.sortOrder,
                        sticker.createdAtMS,
                        sticker.updatedAtMS,
                        resolvedFileID?.value.uuidString
                    ]
                )
                if let resolvedFileID {
                    try Self.attachConsumerHold(stickerID: sticker.id, fileID: resolvedFileID, db: db)
                }
            }
        }
    }

    public func accountStickerChanges() -> AsyncThrowingStream<Void, any Error> {
        let pool = databasePool
        return AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                do {
                    let observation = ValueObservation.tracking { db in
                        _ = try Int.fetchOne(db, sql: "SELECT count(*) FROM account_stickers")
                        _ = try Int64.fetchOne(db, sql: "SELECT MAX(updated_at_ms) FROM account_stickers")
                    }
                    for try await _ in observation.values(in: pool) {
                        continuation.yield(())
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Private Helpers

    private static func fetchStickerByContent(
        checksum: ResourceChecksum,
        byteCount: Int64,
        db: Database
    ) throws -> LocalAccountSticker? {
        try Row.fetchOne(
            db,
            sql: """
                SELECT * FROM account_stickers
                WHERE checksum = ? AND byte_count = ? AND sync_state <> 'pending_delete'
                LIMIT 1
                """,
            arguments: [checksum.value, byteCount]
        ).map(decodeLocalAccountSticker)
    }

    private static func findPublishedFileID(
        checksum: ResourceChecksum,
        byteCount: Int64,
        db: Database
    ) throws -> LocalResourceFileID? {
        guard let raw = try String.fetchOne(
            db,
            sql: """
                SELECT file_id FROM resource_files
                WHERE checksum = ? AND byte_count = ? AND state = 'published'
                ORDER BY file_id LIMIT 1
                """,
            arguments: [checksum.value, byteCount]
        ), let uuid = UUID(uuidString: raw) else {
            return nil
        }
        return LocalResourceFileID(uuid)
    }

    private static func attachConsumerHold(
        stickerID: UUID,
        fileID: LocalResourceFileID,
        db: Database
    ) throws {
        guard try String.fetchOne(
            db,
            sql: "SELECT state FROM resource_files WHERE file_id = ?",
            arguments: [fileID.value.uuidString]
        ) == "published" else {
            return
        }
        try db.execute(
            sql: "INSERT OR IGNORE INTO resource_file_consumers(consumer_id, file_id, kind) VALUES(?, ?, 'hold')",
            arguments: [stickerID.uuidString, fileID.value.uuidString]
        )
    }

    private static func detachConsumerHold(
        stickerID: UUID,
        fileID: LocalResourceFileID,
        db: Database
    ) throws {
        try db.execute(
            sql: "DELETE FROM resource_file_consumers WHERE consumer_id = ? AND file_id = ? AND kind = 'hold'",
            arguments: [stickerID.uuidString, fileID.value.uuidString]
        )
    }

    private static func encodeShortcuts(_ shortcuts: [String]) -> String {
        let normalized = AccountStickerLimits.normalizeShortcuts(shortcuts)
        guard let data = try? JSONEncoder().encode(normalized),
              let text = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return text
    }

    private static func decodeShortcuts(_ raw: String) -> [String] {
        guard let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return AccountStickerLimits.normalizeShortcuts(decoded)
    }

    private static func decodeLocalAccountSticker(_ row: Row) throws -> LocalAccountSticker {
        guard let rawID: String = row["id"],
              let id = UUID(uuidString: rawID),
              let rawMediaID: String = row["media_id"],
              let contentType: String = row["content_type"],
              let byteCount: Int64 = row["byte_count"],
              let rawChecksum: String = row["checksum"],
              let sortOrder: Int64 = row["sort_order"],
              let createdAtMS: Int64 = row["created_at_ms"],
              let updatedAtMS: Int64 = row["updated_at_ms"],
              let rawSyncState: String = row["sync_state"],
              let syncState = AccountStickerSyncState(rawValue: rawSyncState) else {
            throw ClientProjectionError.invalidMessagePayload
        }
        let mediaID = try MediaID(rawMediaID)
        let checksum = try ResourceChecksum(value: rawChecksum)
        let shortcuts = decodeShortcuts(row["shortcuts_json"] as String? ?? "[]")
        let localFileID = (row["local_file_id"] as String?).flatMap(UUID.init(uuidString:)).map(LocalResourceFileID.init)
        let sourceRoomID = try (row["source_room_id"] as String?).map(RoomID.init)
        let sourceMessageID = try (row["source_message_id"] as String?).map(MessageID.init)
        let sticker = AccountSticker(
            id: id,
            mediaID: mediaID,
            contentType: contentType,
            byteCount: byteCount,
            checksum: checksum,
            pixelWidth: row["pixel_width"],
            pixelHeight: row["pixel_height"],
            shortcuts: shortcuts,
            sortOrder: sortOrder,
            createdAtMS: createdAtMS,
            updatedAtMS: updatedAtMS
        )
        return LocalAccountSticker(
            sticker: sticker,
            localFileID: localFileID,
            syncState: syncState,
            sourceRoomID: sourceRoomID,
            sourceMessageID: sourceMessageID
        )
    }
}
