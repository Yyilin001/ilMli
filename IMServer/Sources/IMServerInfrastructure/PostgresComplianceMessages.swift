import Foundation
import IMServerContracts
import SQLKit

/// 仅在工单授权事务内使用。所有消息选择（包括上下文的锚点）共用同一范围谓词。
package enum PostgresComplianceMessages {
    private static let pageSize = 25
    private static let historyLimit = 20
    private static let maxTextBytes = 65_536

    /// 同库房间的归属发生变化时 rooms_recovery_fence 更新拓扑行。
    /// 持有共享锁直至提交，避免锁住每次发消息都会更新的房间行。
    package static func requireRoom(on sql: any SQLDatabase, roomID: UUID, localShards: Set<String>?) async throws {
        struct Route: Decodable { let room_shard_id: String }
        guard let route = try await sql.raw("""
            SELECT r.room_shard_id FROM im.rooms r CROSS JOIN im.room_recovery_topology t
            WHERE r.room_id = \(bind: roomID) AND t.singleton
            FOR SHARE OF t
            """).first(decoding: Route.self) else { throw AdminError.notFound }
        if let localShards, !localShards.contains(route.room_shard_id) { throw AdminError.unavailable }
    }

    package static func resolveDirectRoom(on sql: any SQLDatabase, first: UUID, second: UUID) async throws -> UUID {
        guard first != second else { throw AdminError.invalidInput }
        struct Pair: Decodable { let room_id: UUID }
        let (lower, higher) = first.uuidString < second.uuidString ? (first, second) : (second, first)
        guard let pair = try await sql.raw("""
            SELECT p.room_id FROM im.direct_room_pairs p JOIN im.rooms r USING (room_id)
            WHERE p.lower_user_id = \(bind: lower) AND p.higher_user_id = \(bind: higher)
              AND r.room_kind = 'direct'
            """).first(decoding: Pair.self) else { throw AdminError.notFound }
        return pair.room_id
    }

    /// 时间窗按消息初次发送时间判定。授权范围内的编辑和撤回属于该消息的状态。
    private static func allowed(_ scope: ComplianceScope) throws -> SQLQueryString {
        guard postgresTimestampPrecedes(scope.from, scope.to) else { throw AdminError.invalidInput }
        let author: SQLQueryString = scope.senderID.map { "AND m.sender_user_id = \(bind: $0)" } ?? ""
        let visible: SQLQueryString = scope.allowWithdrawn ? "" : "AND m.withdrawn_at IS NULL"
        return """
            m.room_id = \(bind: scope.roomID)
            AND m.created_at >= \(bind: scope.from) AND m.created_at < \(bind: scope.to)
            \(author) \(visible)
            """
    }

    package static func requireHoldTarget(on sql: any SQLDatabase, scope: ComplianceScope, messageID: UUID) async throws {
        // 保全固定历史版本和已撤回附件，申请必须覆盖二者。
        guard scope.allowHold, scope.allowWithdrawn, scope.allowHistory else { throw AdminError.forbidden }
        let access = try allowed(scope)
        guard try await sql.raw("""
            SELECT 1 FROM im.messages m WHERE \(access) AND m.message_id = \(bind: messageID) FOR UPDATE
            """).first() != nil else { throw AdminError.notFound }
    }

    package static func read(on sql: any SQLDatabase, scope: ComplianceScope, query: ComplianceQuery) async throws -> CompliancePage {
        guard !scope.holdOnly else { throw AdminError.forbidden }
        let access = try allowed(scope)
        let selection = try select(scope: scope, query: query)
        let order: SQLQueryString = query.around == nil ? "DESC" : "ASC"
        // 锚点和前后两侧都在同一个快照中查询。NOT MATERIALIZED 允许按房间序号使用索引。
        let rows = try await sql.raw("""
            WITH authorized AS NOT MATERIALIZED (
                SELECT m.message_id, m.room_id, m.room_sequence, m.sender_user_id, m.created_at,
                       m.content_revision, m.withdrawn_at, m.text_body
                FROM im.messages m WHERE \(access)
            ), selected AS MATERIALIZED (\(selection))
            SELECT s.message_id, s.room_sequence, s.sender_user_id, s.created_at, s.content_revision,
                   s.withdrawn_at, CASE WHEN octet_length(s.text_body) <= \(bind: maxTextBytes) THEN s.text_body END AS body,
                   (SELECT count(*)::integer FROM im.message_media_references ref
                    WHERE ref.message_id = s.message_id AND ref.room_id = s.room_id) AS attachment_count
            FROM selected s ORDER BY s.room_sequence \(order)
            """).all(decoding: MessageRow.self)

        var history: [ComplianceRevision] = []
        var truncated = false
        if scope.allowHistory, query.messageID != nil, let row = rows.first, row.content_revision > 1 {
            // 只有按 ID 打开的单条消息才读取历史。另一次读仍须限定授权、消息 ID 和同一修订。
            let versions = try await sql.raw("""
                SELECT v.message_revision, v.archived_at,
                       CASE WHEN octet_length(v.text_body) <= \(bind: maxTextBytes) THEN v.text_body END AS body
                FROM im.messages m JOIN im.message_content_versions v USING (message_id)
                WHERE \(access) AND m.message_id = \(bind: row.message_id)
                  AND m.content_revision = \(bind: row.content_revision) AND v.message_revision < m.content_revision
                ORDER BY v.message_revision DESC LIMIT \(bind: historyLimit + 1)
                """).all(decoding: RevisionRow.self)
            guard !versions.isEmpty else { throw AdminError.conflict }
            truncated = versions.count > historyLimit
            history = try versions.prefix(historyLimit).map { version in
                guard let body = version.body else { throw AdminError.unavailable }
                return .init(revision: String(version.message_revision), text: body, archivedAt: version.archived_at)
            }
        }
        let messages: [ComplianceMessage] = try rows.prefix(pageSize).map { row in
            guard let body = row.body else { throw AdminError.unavailable }
            return ComplianceMessage(id: row.message_id, sequence: String(row.room_sequence), senderID: row.sender_user_id,
                                     createdAt: row.created_at, text: body, revision: String(row.content_revision),
                                     withdrawnAt: row.withdrawn_at, attachmentCount: row.attachment_count,
                                     history: history, historyTruncated: truncated)
        }
        return .init(items: messages, next: rows.count > pageSize ? messages.last?.sequence : nil)
    }

    private static func select(scope: ComplianceScope, query: ComplianceQuery) throws -> SQLQueryString {
        let keyword = query.keyword ?? ""
        if query.messageID != nil || query.around != nil {
            guard query.senderID == nil, query.status == nil, query.before == nil, keyword.isEmpty,
                  query.messageID == nil || query.around == nil else { throw AdminError.invalidInput }
        }
        if let anchor = query.around {
            return """
                WITH center AS MATERIALIZED (SELECT * FROM authorized WHERE message_id = \(bind: anchor))
                (SELECT * FROM authorized WHERE room_sequence < (SELECT room_sequence FROM center)
                 ORDER BY room_sequence DESC LIMIT 5)
                UNION ALL SELECT * FROM center
                UNION ALL
                (SELECT * FROM authorized WHERE room_sequence > (SELECT room_sequence FROM center)
                 ORDER BY room_sequence ASC LIMIT 5)
                """
        }
        if let id = query.messageID {
            return "SELECT * FROM authorized WHERE message_id = \(bind: id)"
        }
        guard keyword.utf8.count <= 80, !keyword.utf8.contains(0) else { throw AdminError.invalidInput }
        if let senderID = query.senderID, let granted = scope.senderID, senderID != granted {
            throw AdminError.forbidden
        }
        let cursor: SQLQueryString
        if let before = query.before {
            guard let sequence = Int64(before), sequence > 0, String(sequence) == before else { throw AdminError.invalidInput }
            cursor = "AND room_sequence < \(bind: sequence)"
        } else { cursor = "" }
        let status: SQLQueryString
        switch query.status {
        case nil: status = ""
        case "active": status = "AND withdrawn_at IS NULL"
        case "edited": status = "AND withdrawn_at IS NULL AND content_revision > 1"
        case "withdrawn":
            guard scope.allowWithdrawn else { throw AdminError.forbidden }
            status = "AND withdrawn_at IS NOT NULL"
        default: throw AdminError.invalidInput
        }
        let author: SQLQueryString = query.senderID.map { "AND sender_user_id = \(bind: $0)" } ?? ""
        let content: SQLQueryString = keyword.isEmpty ? "" : "AND strpos(lower(text_body), lower(\(bind: keyword))) > 0"
        return """
            SELECT * FROM authorized WHERE TRUE \(cursor) \(status) \(author) \(content)
            ORDER BY room_sequence DESC LIMIT \(bind: pageSize + 1)
            """
    }

    private struct MessageRow: Decodable {
        let message_id: UUID
        let room_sequence: Int64
        let sender_user_id: UUID
        let created_at: Date
        let content_revision: Int64
        let withdrawn_at: Date?
        let body: String?
        let attachment_count: Int
    }

    private struct RevisionRow: Decodable {
        let message_revision: Int64
        let archived_at: Date
        let body: String?
    }
}
