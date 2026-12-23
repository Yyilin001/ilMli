import FluentPostgresDriver
import Foundation
import IMServer
import IMServerContracts
import IMServerInfrastructure
import Logging
import NIOPosix
import SQLKit
import Testing

@Suite("合规消息与原件保全", .serialized)
struct ComplianceHoldTests {
    @Test("按案件独立固定原文和附件，释放最后一案才允许物理清理",
          .enabled(if: ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_IS_DISPOSABLE"] == "1"))
    func preservation() async throws {
        let url = try #require(ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_URL"])
        let loops = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let resources = DatabaseResources(eventLoopGroup: loops, logger: Logger(label: "hold-test"), ownsEventLoopGroup: true)
        resources.databases.use(try .postgres(url: url), as: .psql)
        do {
            let db = resources.database()
            let sql = try #require(db as? any SQLDatabase)
            let first = UUID(), second = UUID(), afterPurge = UUID(), room = UUID(), message = UUID(), original = UUID()
            try await seed(sql, room: room, message: message, media: original, cases: [first, second, afterPurge])
            func place(_ id: UUID, in target: UUID) async throws -> ComplianceHold {
                try await db.transaction { transaction in
                    try await PostgresComplianceHolds.place(on: #require(transaction as? any SQLDatabase),
                        caseID: id, roomID: target, messageID: message, principal: "admin:hold.author")
                }
            }
            func release(_ id: UUID) async throws -> ComplianceHold {
                try await db.transaction { transaction in
                    try await PostgresComplianceHolds.release(on: #require(transaction as? any SQLDatabase),
                        caseID: id, messageID: message, principal: "admin:hold.checker")
                }
            }
            await #expect(throws: AdminError.self) { _ = try await place(first, in: UUID()) }
            // 模拟访问审计写入失败，保全引用必须和工单事务一起回滚。
            struct ForcedRollback: Error {}
            await #expect(throws: ForcedRollback.self) {
                try await db.transaction { transaction -> Void in
                    _ = try await PostgresComplianceHolds.place(on: #require(transaction as? any SQLDatabase),
                        caseID: first, roomID: room, messageID: message, principal: "admin:hold.author")
                    throw ForcedRollback()
                }
            }
            #expect(try await PostgresComplianceHolds.list(on: sql, caseID: first).isEmpty)
            let hold = try await place(first, in: room)
            #expect(hold.resourceCount == 2 && hold.missingCount == 1 && hold.releasedAt == nil)
            #expect(try await place(first, in: room).id == hold.id)
            let other = try await place(second, in: room)
            #expect(other.id != hold.id)
            try await checkGuards(sql, message: message, media: original, hold: hold.id)
            let retention = PostgresMediaRetentionStore(database: db)
            func sweep() async throws {
                _ = try await retention.expireEligibleMedia(now: Date(), withdrawnRetention: 60, limit: 100)
            }
            try await sweep()
            #expect(try await release(first).releasedAt != nil)
            #expect(try await release(first).id == hold.id)
            await #expect(throws: AdminError.self) { _ = try await place(first, in: room) }
            try await sweep()
            #expect(try await sql.raw("SELECT 1 FROM im.media_purge_outbox WHERE media_id = \(bind: original)").first() == nil)
            #expect(try await sql.raw("SELECT 1 WHERE im.compliance_media_held(\(bind: original))").first() != nil)
            #expect(try await release(second).releasedAt != nil)
            try await sweep()
            #expect(try await sql.raw("SELECT 1 FROM im.media_purge_outbox WHERE media_id = \(bind: original)").first() != nil)
            #expect(try await sql.raw("SELECT 1 FROM im_compliance.held_versions WHERE message_id = \(bind: message)").first() == nil)
            let late = try await place(afterPurge, in: room)
            #expect(late.resourceCount == 2 && late.missingCount == 2)
            #expect(try await sql.raw("SELECT 1 WHERE im.compliance_media_held(\(bind: original))").first() == nil)
            #expect(try await release(afterPurge).releasedAt != nil)
            try await resources.shutdown()
        } catch {
            try? await resources.shutdown()
            throw error
        }
    }

    private func checkGuards(_ sql: any SQLDatabase, message: UUID, media: UUID, hold: UUID) async throws {
        try await sql.raw("""
            UPDATE im.messages SET content_revision = 3, text_body = 'edit after preservation'
            WHERE message_id = \(bind: message)
            """).run()
        try await sql.raw("""
            UPDATE im.messages SET content_revision = 4, withdrawn_at = now() - interval '2 minutes',
                withdrawn_by_user_id = sender_user_id WHERE message_id = \(bind: message)
            """).run()
        try await sql.raw("UPDATE im.message_media_references SET revoked_at = now() WHERE message_id = \(bind: message)").run()
        let versions = try await sql.raw("""
            SELECT 1 FROM im_compliance.held_versions v JOIN im.message_content_versions src
              ON v.message_id = src.message_id AND v.revision = src.message_revision
            WHERE v.hold_id = \(bind: hold)
              AND v.content_sha256 = sha256(convert_to(jsonb_build_array(src.text_body, src.rich_entities)::text, 'UTF8'))
            """).all()
        #expect(versions.count == 2)
        await #expect(throws: (any Error).self) {
            try await sql.raw("DELETE FROM im.message_content_versions WHERE message_id = \(bind: message)").run()
        }
        await #expect(throws: (any Error).self) {
            try await sql.raw("DELETE FROM im_compliance.held_resources WHERE hold_id = \(bind: hold)").run()
        }
        await #expect(throws: (any Error).self) {
            try await sql.raw("""
                UPDATE im_compliance.legal_holds SET released_at = now(), released_by = created_by WHERE id = \(bind: hold)
                """).run()
        }
        await #expect(throws: (any Error).self) {
            try await sql.raw("UPDATE im.media_objects SET state = 'expired' WHERE media_id = \(bind: media)").run()
        }
        await #expect(throws: (any Error).self) {
            try await sql.raw("UPDATE im.resource_blob_placements SET state = 'deleted' WHERE media_id = \(bind: media)").run()
        }
    }

    private func seed(_ sql: any SQLDatabase, room: UUID, message: UUID, media: UUID, cases: [UUID]) async throws {
        let user = UUID(), lost = UUID()
        try await sql.raw("""
            INSERT INTO im.rooms(room_id, room_shard_id, capacity_profile_id, room_sequence, timeline_sequence)
            VALUES (\(bind: room), 'test', 'standard', 1, 1)
            """).run()
        try await sql.raw("""
            INSERT INTO im.messages(message_id, room_id, room_sequence, timeline_sequence, sender_user_id,
                                    client_message_id, text_body, created_at, accepted_event_storage, accepted_event_id, accepted_membership_revision)
            VALUES (\(bind: message), \(bind: room), 1, 1, \(bind: user), gen_random_uuid(), 'original',
                    now() - interval '1 hour', 'message_row', gen_random_uuid(), 0)
            """).run()
        try await sql.raw("UPDATE im.messages SET content_revision = 2, text_body = 'edited' WHERE message_id = \(bind: message)").run()
        try await sql.raw("""
            INSERT INTO im.media_objects(media_id,owner_user_id,content_type,byte_count,state,upload_session_id,expires_at,state_updated_at,created_at)
            VALUES (\(bind: media), \(bind: user), 'text/plain', 7, 'available', gen_random_uuid(), now(), now(), now()),
                   (\(bind: lost), \(bind: user), 'text/plain', 7, 'expired', gen_random_uuid(), now(), now(), now())
            """).run()
        try await sql.raw("""
            INSERT INTO im.resource_catalog(media_id,home_kind,home_id,usage_kind,created_at)
            VALUES (\(bind: media), 'room', \(bind: room), 'message_attachment', now())
            """).run()
        try await sql.raw("""
            INSERT INTO im.resource_blob_placements(placement_id,media_id,generation,reference_json,byte_count,sha256,state,verified_at)
            VALUES (gen_random_uuid(), \(bind: media), 1, '{}', 7, sha256('example'::bytea), 'active', now())
            """).run()
        try await sql.raw("""
            INSERT INTO im.message_media_references(message_id, media_id, ordinal, referenced_at)
            VALUES (\(bind: message), \(bind: media), 0, now()), (\(bind: message), \(bind: lost), 1, now())
            """).run()
        for id in cases {
            try await sql.raw("""
                INSERT INTO im_compliance.cases(id, reference, basis, applicant, room_id, sender_id, from_at, to_at,
                    allow_withdrawn, allow_history, allow_hold, status, reviewer, note, expires_at)
                VALUES (\(bind: id), 'hold-test', 'preservation test only', 'admin:hold.author', \(bind: room), \(bind: user),
                    now() - interval '2 hours', now(), true, true, true, 'approved', 'admin:hold.checker', 'approved', now()+interval '10 minutes')
                """).run()
        }
    }
}
