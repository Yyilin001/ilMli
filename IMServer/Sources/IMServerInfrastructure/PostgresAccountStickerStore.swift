import FluentKit
import Foundation
import IMCore
import IMServerApplication
import IMServerContracts
import SQLKit

/// PostgreSQL-backed account sticker collection with per-account content-addressed
/// deduplication on `(account_id, sha256_hex, byte_count)` and zero-copy retention
/// referencing immutable `im.media_objects`.
public struct PostgresAccountStickerStore: AccountStickerStore {
    private let database: any Database
    private let registry: ResourceStorageRegistry?

    public init(database: any Database, registry: ResourceStorageRegistry? = nil) {
        self.database = database
        self.registry = registry
    }

    private func sql(_ db: any Database) throws -> any SQLDatabase {
        guard let sql = db as? any SQLDatabase else { throw StickerStoreError.corrupt }
        return sql
    }

    private func lockAccount(_ owner: UUID, _ sql: any SQLDatabase) async throws {
        guard try await sql.raw("""
            SELECT user_id FROM im.public_user_profiles
            WHERE user_id=\(bind: owner) AND state='active' FOR SHARE
            """).first() != nil else {
            throw StickerStoreError.unavailable
        }
        try await sql.raw("SELECT pg_advisory_xact_lock(hashtextextended(\(bind: "stickers/\(owner.uuidString)"),0))").run()
    }

    public func list(account: UserID) async throws -> AccountStickerPage {
        guard let owner = account.uuidValue else { throw StickerStoreError.invalid }
        let sql = try self.sql(database)
        let rows = try await sql.raw("""
            SELECT sticker_id, media_id, content_type, byte_count, sha256_hex,
                   pixel_width, pixel_height, shortcuts::text AS shortcuts_json,
                   sort_order, created_at_ms, updated_at_ms
            FROM im.account_stickers
            WHERE account_id=\(bind: owner) AND deleted_at IS NULL
            ORDER BY sort_order DESC, created_at_ms DESC, sticker_id DESC
            LIMIT \(bind: AccountStickerLimits.maxStickerCount)
            """).all(decoding: StickerRow.self)
        let now = try await currentTimeMS(sql)
        return AccountStickerPage(items: try rows.map(Self.decodeSticker), serverTimeMS: now)
    }

    public func createFromMessage(
        account: UserID,
        id: UUID,
        roomID: RoomID,
        messageID: MessageID,
        mediaID: MediaID,
        shortcuts: [String]
    ) async throws -> AccountSticker {
        guard let owner = account.uuidValue,
              let room = roomID.uuidValue,
              let message = messageID.uuidValue,
              let media = mediaID.uuidValue else {
            throw StickerStoreError.invalid
        }
        let normalizedShortcuts = AccountStickerLimits.normalizeShortcuts(shortcuts)

        return try await database.transaction { db in
            let sql = try self.sql(db)
            try await lockAccount(owner, sql)

            // Idempotent replay by sticker_id
            if let existingByID = try await fetchActive(owner: owner, stickerID: id, sql: sql) {
                return existingByID
            }

            // Lock room row and verify message + media visibility just like favorites
            try await sql.raw("SELECT room_id FROM im.rooms WHERE room_id=\(bind: room) FOR SHARE").run()
            guard let source = try await sql.raw("""
                SELECT m.media_id, m.content_type, m.byte_count,
                       encode(p.sha256, 'hex') AS sha256_hex,
                       c.pixel_width, c.pixel_height
                FROM im.message_media_references ref
                JOIN im.messages message ON message.message_id = ref.message_id AND message.room_id = ref.room_id
                JOIN im.rooms room ON room.room_id = ref.room_id
                JOIN im.media_objects m ON m.media_id = ref.media_id
                JOIN im.resource_catalog c ON c.media_id = m.media_id
                JOIN im.resource_blob_placements p ON p.media_id = c.media_id AND p.generation = c.generation
                WHERE ref.room_id=\(bind: room)
                  AND ref.message_id=\(bind: message)
                  AND ref.media_id=\(bind: media)
                  AND ref.revoked_at IS NULL
                  AND room.dissolved_at IS NULL
                  AND message.withdrawn_at IS NULL
                  AND m.state = 'available'
                  AND c.home_kind = 'room' AND c.home_id = ref.room_id AND c.usage_kind = 'message_attachment'
                  AND p.state = 'active'
                  AND (\(forwardSourceVisibility(actorID: owner)))
                FOR SHARE OF m, c, p
                """).first(decoding: SourceMediaRow.self) else {
                throw StickerStoreError.unavailable
            }

            let mime = source.contentType.lowercased()
            guard mime.hasPrefix("image/") else { throw StickerStoreError.invalid }
            guard source.byteCount > 0 && source.byteCount <= AccountStickerLimits.maxStickerBytes else {
                throw StickerStoreError.tooLarge
            }
            guard source.sha256Hex.count == 64 else { throw StickerStoreError.corrupt }

            // Content-addressed deduplication: reuse existing sticker if this account already saved identical bytes
            if let duplicate = try await sql.raw("""
                SELECT sticker_id, media_id, content_type, byte_count, sha256_hex,
                       pixel_width, pixel_height, shortcuts::text AS shortcuts_json,
                       sort_order, created_at_ms, updated_at_ms
                FROM im.account_stickers
                WHERE account_id=\(bind: owner)
                  AND sha256_hex=\(bind: source.sha256Hex)
                  AND byte_count=\(bind: source.byteCount)
                  AND deleted_at IS NULL
                LIMIT 1
                """).first(decoding: StickerRow.self) {
                return try Self.decodeSticker(duplicate)
            }

            let count = try await sql.raw("""
                SELECT count(*)::bigint AS value FROM im.account_stickers
                WHERE account_id=\(bind: owner) AND deleted_at IS NULL
                """).first(decoding: CountRow.self)?.value ?? 0
            guard count < Int64(AccountStickerLimits.maxStickerCount) else {
                throw StickerStoreError.limitExceeded
            }

            let nowMS = try await currentTimeMS(sql)
            let shortcutsJSON = String(decoding: try ServerJSON.encode(normalizedShortcuts), as: UTF8.self)
            try await sql.raw("""
                INSERT INTO im.account_stickers(
                    account_id, sticker_id, media_id, content_type, byte_count, sha256_hex,
                    pixel_width, pixel_height, shortcuts, sort_order, created_at_ms, updated_at_ms, deleted_at
                )
                VALUES(
                    \(bind: owner), \(bind: id), \(bind: source.mediaID), \(bind: source.contentType),
                    \(bind: source.byteCount), \(bind: source.sha256Hex),
                    \(bind: source.pixelWidth), \(bind: source.pixelHeight),
                    \(bind: shortcutsJSON)::jsonb, \(bind: nowMS), \(bind: nowMS), \(bind: nowMS), NULL
                )
                ON CONFLICT(account_id, sticker_id) DO UPDATE SET
                    media_id = EXCLUDED.media_id,
                    content_type = EXCLUDED.content_type,
                    byte_count = EXCLUDED.byte_count,
                    sha256_hex = EXCLUDED.sha256_hex,
                    pixel_width = EXCLUDED.pixel_width,
                    pixel_height = EXCLUDED.pixel_height,
                    shortcuts = EXCLUDED.shortcuts,
                    sort_order = EXCLUDED.sort_order,
                    updated_at_ms = EXCLUDED.updated_at_ms,
                    deleted_at = NULL
                """).run()

            return AccountSticker(
                id: id,
                mediaID: MediaID(uuid: source.mediaID),
                contentType: source.contentType,
                byteCount: source.byteCount,
                checksum: try ResourceChecksum(value: source.sha256Hex),
                pixelWidth: source.pixelWidth,
                pixelHeight: source.pixelHeight,
                shortcuts: normalizedShortcuts,
                sortOrder: nowMS,
                createdAtMS: nowMS,
                updatedAtMS: nowMS
            )
        }
    }

    public func update(
        account: UserID,
        id: UUID,
        request: AccountStickerUpdateRequest
    ) async throws -> AccountSticker {
        guard let owner = account.uuidValue else { throw StickerStoreError.invalid }
        return try await database.transaction { db in
            let sql = try self.sql(db)
            try await lockAccount(owner, sql)
            guard let existing = try await fetchActive(owner: owner, stickerID: id, sql: sql) else {
                throw StickerStoreError.unavailable
            }
            let updatedShortcuts = request.shortcuts.map(AccountStickerLimits.normalizeShortcuts) ?? existing.shortcuts
            let updatedSortOrder = request.sortOrder ?? existing.sortOrder
            let nowMS = try await currentTimeMS(sql)
            let shortcutsJSON = String(decoding: try ServerJSON.encode(updatedShortcuts), as: UTF8.self)
            try await sql.raw("""
                UPDATE im.account_stickers
                SET shortcuts = \(bind: shortcutsJSON)::jsonb,
                    sort_order = \(bind: updatedSortOrder),
                    updated_at_ms = \(bind: nowMS)
                WHERE account_id=\(bind: owner) AND sticker_id=\(bind: id) AND deleted_at IS NULL
                """).run()
            return AccountSticker(
                id: existing.id,
                mediaID: existing.mediaID,
                contentType: existing.contentType,
                byteCount: existing.byteCount,
                checksum: existing.checksum,
                pixelWidth: existing.pixelWidth,
                pixelHeight: existing.pixelHeight,
                shortcuts: updatedShortcuts,
                sortOrder: updatedSortOrder,
                createdAtMS: existing.createdAtMS,
                updatedAtMS: nowMS
            )
        }
    }

    public func remove(account: UserID, id: UUID) async throws {
        guard let owner = account.uuidValue else { throw StickerStoreError.invalid }
        try await database.transaction { db in
            let sql = try self.sql(db)
            try await lockAccount(owner, sql)
            let nowMS = try await currentTimeMS(sql)
            try await sql.raw("""
                UPDATE im.account_stickers
                SET deleted_at = clock_timestamp(), updated_at_ms = \(bind: nowMS)
                WHERE account_id=\(bind: owner) AND sticker_id=\(bind: id) AND deleted_at IS NULL
                """).run()
        }
    }

    public func authorizeStickerMedia(account: UserID, stickerID: UUID, mediaID: MediaID) async throws {
        guard let owner = account.uuidValue, let media = mediaID.uuidValue else {
            throw MediaStoreError.downloadNotAuthorized
        }
        let sql = try self.sql(database)
        let ok = try await sql.raw("""
            SELECT 1 AS value
            FROM im.account_stickers s
            JOIN im.media_objects m ON m.media_id = s.media_id
            JOIN im.resource_catalog c ON c.media_id = s.media_id
            JOIN im.resource_blob_placements p ON p.media_id = c.media_id AND p.generation = c.generation
            WHERE s.account_id=\(bind: owner)
              AND s.sticker_id=\(bind: stickerID)
              AND s.media_id=\(bind: media)
              AND s.deleted_at IS NULL
              AND m.state = 'available'
              AND p.state = 'active'
            LIMIT 1
            """).first(decoding: CountRow.self)
        guard ok != nil else { throw MediaStoreError.downloadNotAuthorized }
    }

    public func readStickerBytes(account: UserID, stickerID: UUID) async throws -> (sticker: AccountSticker, data: Data) {
        guard let owner = account.uuidValue else { throw StickerStoreError.invalid }
        guard let registry else { throw StickerStoreError.unavailable }
        let sql = try self.sql(database)
        guard let row = try await sql.raw("""
            SELECT s.sticker_id, s.media_id, s.content_type, s.byte_count, s.sha256_hex,
                   s.pixel_width, s.pixel_height, s.shortcuts::text AS shortcuts_json,
                   s.sort_order, s.created_at_ms, s.updated_at_ms,
                   p.reference_json::text AS reference_json
            FROM im.account_stickers s
            JOIN im.media_objects m ON m.media_id = s.media_id
            JOIN im.resource_catalog c ON c.media_id = s.media_id
            JOIN im.resource_blob_placements p ON p.media_id = c.media_id AND p.generation = c.generation
            WHERE s.account_id=\(bind: owner)
              AND s.sticker_id=\(bind: stickerID)
              AND s.deleted_at IS NULL
              AND m.state = 'available'
              AND p.state = 'active'
            LIMIT 1
            """).first(decoding: StickerContentRow.self) else {
            throw StickerStoreError.unavailable
        }
        let sticker = try Self.decodeSticker(row.sticker)
        let reference = try ServerJSON.decode(StoredObjectReference.self, from: Data(row.referenceJSON.utf8))
        let storage = try registry.storage(for: reference.binding)
        let stream = try await storage.read(reference)
        var data = Data()
        data.reserveCapacity(Int(min(sticker.byteCount, AccountStickerLimits.maxStickerBytes)))
        while let chunk = try await stream.next() {
            guard Int64(data.count + chunk.count) <= AccountStickerLimits.maxStickerBytes else {
                throw StickerStoreError.tooLarge
            }
            data.append(chunk)
        }
        return (sticker, data)
    }

    private func fetchActive(owner: UUID, stickerID: UUID, sql: any SQLDatabase) async throws -> AccountSticker? {
        guard let row = try await sql.raw("""
            SELECT sticker_id, media_id, content_type, byte_count, sha256_hex,
                   pixel_width, pixel_height, shortcuts::text AS shortcuts_json,
                   sort_order, created_at_ms, updated_at_ms
            FROM im.account_stickers
            WHERE account_id=\(bind: owner) AND sticker_id=\(bind: stickerID) AND deleted_at IS NULL
            """).first(decoding: StickerRow.self) else {
            return nil
        }
        return try Self.decodeSticker(row)
    }

    private func currentTimeMS(_ sql: any SQLDatabase) async throws -> Int64 {
        guard let row = try await sql.raw("SELECT floor(extract(epoch FROM clock_timestamp())*1000)::bigint AS value")
            .first(decoding: CountRow.self) else {
            throw StickerStoreError.corrupt
        }
        return row.value
    }

    private static func decodeSticker(_ row: StickerRow) throws -> AccountSticker {
        let shortcuts = (try? ServerJSON.decode([String].self, from: Data(row.shortcutsJSON.utf8))) ?? []
        return AccountSticker(
            id: row.stickerID,
            mediaID: MediaID(uuid: row.mediaID),
            contentType: row.contentType,
            byteCount: row.byteCount,
            checksum: try ResourceChecksum(value: row.sha256Hex),
            pixelWidth: row.pixelWidth,
            pixelHeight: row.pixelHeight,
            shortcuts: shortcuts,
            sortOrder: row.sortOrder,
            createdAtMS: row.createdAtMS,
            updatedAtMS: row.updatedAtMS
        )
    }

    private struct CountRow: Decodable { let value: Int64 }
    private struct SourceMediaRow: Decodable {
        let mediaID: UUID
        let contentType: String
        let byteCount: Int64
        let sha256Hex: String
        let pixelWidth: Int?
        let pixelHeight: Int?
        enum CodingKeys: String, CodingKey {
            case mediaID = "media_id"
            case contentType = "content_type"
            case byteCount = "byte_count"
            case sha256Hex = "sha256_hex"
            case pixelWidth = "pixel_width"
            case pixelHeight = "pixel_height"
        }
    }
    private struct StickerRow: Decodable {
        let stickerID: UUID
        let mediaID: UUID
        let contentType: String
        let byteCount: Int64
        let sha256Hex: String
        let pixelWidth: Int?
        let pixelHeight: Int?
        let shortcutsJSON: String
        let sortOrder: Int64
        let createdAtMS: Int64
        let updatedAtMS: Int64
        enum CodingKeys: String, CodingKey {
            case stickerID = "sticker_id"
            case mediaID = "media_id"
            case contentType = "content_type"
            case byteCount = "byte_count"
            case sha256Hex = "sha256_hex"
            case pixelWidth = "pixel_width"
            case pixelHeight = "pixel_height"
            case shortcutsJSON = "shortcuts_json"
            case sortOrder = "sort_order"
            case createdAtMS = "created_at_ms"
            case updatedAtMS = "updated_at_ms"
        }
    }
    private struct StickerContentRow: Decodable {
        let stickerID: UUID
        let mediaID: UUID
        let contentType: String
        let byteCount: Int64
        let sha256Hex: String
        let pixelWidth: Int?
        let pixelHeight: Int?
        let shortcutsJSON: String
        let sortOrder: Int64
        let createdAtMS: Int64
        let updatedAtMS: Int64
        let referenceJSON: String
        var sticker: StickerRow {
            StickerRow(
                stickerID: stickerID, mediaID: mediaID, contentType: contentType,
                byteCount: byteCount, sha256Hex: sha256Hex, pixelWidth: pixelWidth,
                pixelHeight: pixelHeight, shortcutsJSON: shortcutsJSON,
                sortOrder: sortOrder, createdAtMS: createdAtMS, updatedAtMS: updatedAtMS
            )
        }
        enum CodingKeys: String, CodingKey {
            case stickerID = "sticker_id"
            case mediaID = "media_id"
            case contentType = "content_type"
            case byteCount = "byte_count"
            case sha256Hex = "sha256_hex"
            case pixelWidth = "pixel_width"
            case pixelHeight = "pixel_height"
            case shortcutsJSON = "shortcuts_json"
            case sortOrder = "sort_order"
            case createdAtMS = "created_at_ms"
            case updatedAtMS = "updated_at_ms"
            case referenceJSON = "reference_json"
        }
    }
}
