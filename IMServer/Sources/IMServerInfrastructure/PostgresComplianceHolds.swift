import Foundation
import IMServerContracts
import SQLKit

/// 只接受已通过工单授权且持有工单锁的事务。保全、释放与访问审计同成同败。
package enum PostgresComplianceHolds {
    package static func place(on sql: any SQLDatabase, caseID: UUID, roomID: UUID, messageID: UUID,
                              principal: String) async throws -> ComplianceHold {
        // 与编辑和撤回互斥。二次校验精确到房间、发送人和消息发送时间，禁止任意主键探测。
        guard try await sql.raw("""
            SELECT 1 FROM im.messages m JOIN im_compliance.cases c ON c.room_id = m.room_id
            WHERE c.id = \(bind: caseID) AND c.applicant = \(bind: principal)
              AND c.status = 'approved' AND c.allow_hold AND c.expires_at > clock_timestamp()
              AND m.room_id = \(bind: roomID) AND m.message_id = \(bind: messageID)
              AND m.created_at >= c.from_at AND m.created_at < c.to_at
              AND (c.sender_id IS NULL OR c.sender_id = m.sender_user_id)
            FOR UPDATE OF m
            """).first() != nil else { throw AdminError.notFound }
        if let existing = try await find(on: sql, caseID: caseID, messageID: messageID) {
            // 一个案件对一条消息只有一次保全生命周期。迟到的请求不能重新锁住已释放的数据。
            guard existing.releasedAt == nil else { throw AdminError.conflict }
            return existing
        }
        // 调用方已取得工单排他锁，限制一案累计保全数量，释放后的凭据也计入此上限。
        guard try await sql.raw("""
            SELECT 1 FROM im_compliance.legal_holds WHERE case_id = \(bind: caseID) OFFSET 999 LIMIT 1
            """).first() == nil else { throw AdminError.conflict }
        try await lockSources(on: sql, messageID: messageID)
        let id = UUID()
        // 与媒体清理共用 media_objects 行锁。锁定后另起 SQL 语句，读取最新已提交的清理状态。
        // 已撤回但仍有有效放置的原件可保全。已进入物理清理、不可用或放置不匹配的只记录缺失。
        guard let inserted = try await sql.raw("""
            WITH refs AS MATERIALIZED (
                SELECT r.media_id, r.ordinal, p.placement_id, p.generation, p.sha256, p.byte_count
                FROM im.message_media_references r
                JOIN im.media_objects m ON m.media_id = r.media_id
                LEFT JOIN im.resource_catalog c ON c.media_id = r.media_id
                    AND c.home_kind = 'room' AND c.home_id = r.room_id AND c.usage_kind = 'message_attachment'
                    AND c.storage_purged_at IS NULL
                LEFT JOIN im.resource_blob_placements p ON p.media_id = c.media_id AND p.generation = c.generation
                    AND p.state = 'active' AND p.byte_count = m.byte_count AND m.state = 'available'
                    AND NOT EXISTS (SELECT 1 FROM im.media_purge_outbox q WHERE q.media_id = r.media_id)
                WHERE r.message_id = \(bind: messageID) AND r.room_id = \(bind: roomID)
            ), receipt AS (
                INSERT INTO im_compliance.legal_holds
                    (id, case_id, room_id, message_id, created_by, resource_count, missing_count)
                SELECT \(bind: id), \(bind: caseID), \(bind: roomID), \(bind: messageID), \(bind: principal),
                       count(*)::integer, count(*) FILTER (WHERE placement_id IS NULL)::integer FROM refs
                RETURNING *
            ), source AS (
                INSERT INTO im_compliance.held_messages
                    (hold_id, message_id, revision, sent_at, sender_id, room_sequence, withdrawn_at, withdrawn_by,
                     reply_to, forwarded_from, forwarded_by)
                SELECT h.id, m.message_id, m.content_revision, m.created_at, m.sender_user_id, m.room_sequence,
                       m.withdrawn_at, m.withdrawn_by_user_id, m.reply_to_message_id,
                       m.forwarded_from_message_id, m.forwarded_from_user_id
                FROM receipt h JOIN im.messages m USING (message_id)
                RETURNING hold_id
            ), resources AS (
                INSERT INTO im_compliance.held_resources
                    (hold_id, media_id, ordinal, placement_id, generation, sha256, byte_count)
                SELECT source.hold_id, refs.* FROM source CROSS JOIN refs
            )
            SELECT * FROM receipt
            """).first(decoding: HoldRow.self) else { throw AdminError.unavailable }
        // 后续编辑沿用业务库的归档触发器，被固定的版本在最后一份保全释放前不可修改或删除。
        try await sql.raw("""
            INSERT INTO im_compliance.held_versions (hold_id, message_id, revision, content_sha256)
            SELECT \(bind: id), message_id, revision, sha256(convert_to(jsonb_build_array(text_body, rich_entities)::text, 'UTF8'))
            FROM (
                SELECT message_id, content_revision AS revision, text_body, rich_entities
                FROM im.messages WHERE message_id = \(bind: messageID)
                UNION ALL
                SELECT message_id, message_revision, text_body, rich_entities
                FROM im.message_content_versions WHERE message_id = \(bind: messageID)
            ) versions
            """).run()
        return inserted.value
    }

    private static func lockSources(on sql: any SQLDatabase, messageID: UUID) async throws {
        try await sql.raw("""
            SELECT 1 FROM im.message_content_versions WHERE message_id = \(bind: messageID)
            ORDER BY message_revision FOR SHARE
            """).run()
        try await sql.raw("""
            SELECT 1 FROM im.message_media_references r JOIN im.media_objects m USING (media_id)
            WHERE r.message_id = \(bind: messageID) ORDER BY r.media_id
            FOR SHARE OF r FOR UPDATE OF m
            """).run()
        try await sql.raw("""
            SELECT 1 FROM im.message_media_references r JOIN im.resource_catalog c USING (media_id)
            JOIN im.resource_blob_placements p ON p.media_id = c.media_id AND p.generation = c.generation
            WHERE r.message_id = \(bind: messageID) ORDER BY r.media_id FOR SHARE OF c, p
            """).run()
    }

    package static func release(on sql: any SQLDatabase, caseID: UUID, messageID: UUID,
                                principal: String) async throws -> ComplianceHold {
        // 只释放本工单的引用，不直接删除原件，不恢复已失效的访问权限。
        try await sql.raw("""
            UPDATE im_compliance.legal_holds SET released_at = clock_timestamp(), released_by = \(bind: principal)
            WHERE case_id = \(bind: caseID) AND message_id = \(bind: messageID) AND released_at IS NULL
            """).run()
        guard let released = try await find(on: sql, caseID: caseID, messageID: messageID),
              released.releasedAt != nil else { throw AdminError.notFound }
        return released
    }

    package static func find(on sql: any SQLDatabase, caseID: UUID, messageID: UUID) async throws -> ComplianceHold? {
        try await sql.raw("""
            SELECT * FROM im_compliance.legal_holds
            WHERE case_id = \(bind: caseID) AND message_id = \(bind: messageID)
            """).first(decoding: HoldRow.self)?.value
    }

    package static func list(on sql: any SQLDatabase, caseID: UUID) async throws -> [ComplianceHold] {
        try await sql.raw("""
            SELECT * FROM im_compliance.legal_holds WHERE case_id = \(bind: caseID)
            ORDER BY released_at IS NOT NULL, created_at DESC, id
            """).all(decoding: HoldRow.self).map(\.value)
    }

    private struct HoldRow: Decodable {
        let id: UUID
        let message_id: UUID
        let created_at: Date
        let released_at: Date?
        let resource_count: Int
        let missing_count: Int

        var value: ComplianceHold {
            .init(id: id, messageID: message_id, createdAt: created_at, releasedAt: released_at,
                  resourceCount: resource_count, missingCount: missing_count)
        }
    }
}
