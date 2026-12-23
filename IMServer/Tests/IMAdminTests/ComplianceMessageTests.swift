import FluentPostgresDriver
import Foundation
import IMServer
import IMServerContracts
import IMServerInfrastructure
import Logging
import NIOPosix
import SQLKit
import Testing

@Suite("合规调取范围", .serialized)
struct ComplianceMessageTests {
    private typealias Store = PostgresComplianceMessages

    @Test("房间、作者、时间窗和撤回权限同时约束检索、上下文、版本及保全",
          .enabled(if: ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_IS_DISPOSABLE"] == "1"))
    func retrieval() async throws {
        let url = try #require(ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_URL"])
        let loops = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let resources = DatabaseResources(eventLoopGroup: loops, logger: Logger(label: "compliance-query"), ownsEventLoopGroup: true)
        resources.databases.use(try .postgres(url: url), as: .psql)
        do {
            let fixture = Fixture()
            try await resources.database().transaction { db in
                let sql = try #require(db as? any SQLDatabase)
                try await fixture.seed(sql)
                try await fixture.verifyScope(sql)
                try await fixture.verifyRevisions(sql)
            }
            try await resources.shutdown()
        } catch {
            try? await resources.shutdown()
            throw error
        }
    }

    private struct Fixture: Sendable {
        let alice = UUID(), bob = UUID(), room = UUID(), otherRoom = UUID()
        let withdrawn = UUID(), edited = UUID(), otherAuthor = UUID(), foreign = UUID(), late = UUID()
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        func scope(full: Bool) -> ComplianceScope {
            .init(roomID: room, senderID: alice, from: start.addingTimeInterval(2), to: start.addingTimeInterval(33),
                  allowWithdrawn: full, allowHistory: full, allowHold: full)
        }

        func seed(_ sql: any SQLDatabase) async throws {
            try await sql.raw("""
                INSERT INTO im.rooms(room_id,room_kind,room_shard_id,capacity_profile_id,room_sequence,timeline_sequence)
                VALUES (\(bind: room),'direct','local','standard',34,34), (\(bind: otherRoom),'group','other','standard',1,1)
                """).run()
            try await sql.raw("""
                INSERT INTO im.direct_room_pairs(lower_user_id,higher_user_id,room_id,created_at)
                VALUES (least(\(bind: alice)::uuid,\(bind: bob)::uuid),greatest(\(bind: alice)::uuid,\(bind: bob)::uuid),
                        \(bind: room),now())
                """).run()
            try await sql.raw("""
                INSERT INTO im.messages(message_id,room_id,room_sequence,timeline_sequence,sender_user_id,
                    client_message_id,text_body,created_at,accepted_event_storage,accepted_event_id,accepted_membership_revision,
                    is_direct_message_row)
                SELECT CASE n WHEN 3 THEN \(bind: withdrawn) WHEN 4 THEN \(bind: otherAuthor) WHEN 5 THEN \(bind: edited)
                              WHEN 33 THEN \(bind: late) ELSE gen_random_uuid() END,
                       \(bind: room),n,n, CASE WHEN n=4 THEN \(bind: bob)::uuid ELSE \(bind: alice)::uuid END,
                       gen_random_uuid(), CASE WHEN n=5 THEN '初稿' WHEN n=7 THEN '测试 KEY_%' ELSE '普通消息' END,
                       \(bind: start)::timestamptz+n*interval '1 second','message_row',gen_random_uuid(),0,true
                FROM generate_series(1,34) n
                """).run()
            try await sql.raw("""
                INSERT INTO im.messages(message_id,room_id,room_sequence,timeline_sequence,sender_user_id,
                    client_message_id,text_body,created_at,accepted_event_storage,accepted_event_id,accepted_membership_revision)
                VALUES (\(bind: foreign),\(bind: otherRoom),1,1,\(bind: alice),gen_random_uuid(),'其他房间',
                        \(bind: start.addingTimeInterval(5)),'message_row',gen_random_uuid(),0)
                """).run()
            try await sql.raw("""
                UPDATE im.messages SET withdrawn_at=now(),withdrawn_by_user_id=sender_user_id,content_revision=2
                WHERE message_id=\(bind: withdrawn)
                """).run()
            try await sql.raw("""
                UPDATE im.messages SET text_body='修订',content_revision=2 WHERE message_id=\(bind: edited)
                """).run()
            try await sql.raw("""
                WITH media AS (
                    INSERT INTO im.media_objects(media_id,owner_user_id,content_type,byte_count,state,upload_session_id,
                                                 expires_at,state_updated_at,created_at)
                    VALUES (gen_random_uuid(),\(bind: alice),'image/png',16,'available',gen_random_uuid(),now(),now(),now())
                    RETURNING media_id
                )
                INSERT INTO im.message_media_references(message_id,media_id,ordinal,referenced_at)
                SELECT \(bind: edited),media_id,0,now() FROM media
                """).run()
        }

        func verifyScope(_ sql: any SQLDatabase) async throws {
            let target = try await Store.resolveDirectRoom(on: sql, first: bob, second: alice)
            #expect(target == room)
            try await Store.requireRoom(on: sql, roomID: target, localShards: ["local"])
            await #expect(throws: AdminError.self) {
                try await Store.requireRoom(on: sql, roomID: otherRoom, localShards: ["local"])
            }
            await #expect(throws: AdminError.self) {
                _ = try await Store.resolveDirectRoom(on: sql, first: alice, second: alice)
            }
            let grant = scope(full: false)
            let page = try await Store.read(on: sql, scope: grant, query: .init())
            #expect(page.items.count == 25 && page.items.first?.sequence == "32" && page.next == "8")
            let tail = try await Store.read(on: sql, scope: grant, query: .init(before: page.next))
            #expect(tail.items.map(\.sequence) == ["7", "6", "5", "2"] && tail.next == nil)
            let context = try await Store.read(on: sql, scope: grant, query: .init(around: edited))
            #expect(context.items.map(\.sequence) == ["2", "5", "6", "7", "8", "9", "10"])
            #expect(context.items.allSatisfy { $0.history.isEmpty })
            let matches = try await Store.read(on: sql, scope: grant, query: .init(keyword: "key_%"))
            #expect(matches.items.map(\.sequence) == ["7"])
            let visible = try await Store.read(on: sql, scope: grant, query: .init(messageID: edited))
            #expect(visible.items.first?.text == "修订" && visible.items.first?.history.isEmpty == true)
            for id in [withdrawn, otherAuthor, foreign, late] {
                let exact = try await Store.read(on: sql, scope: grant, query: .init(messageID: id))
                let around = try await Store.read(on: sql, scope: grant, query: .init(around: id))
                #expect(exact.items.isEmpty && around.items.isEmpty)
            }
            let invalid: [ComplianceQuery] = [
                .init(status: "withdrawn"), .init(before: "0"), .init(before: "-1"), .init(senderID: bob),
                .init(messageID: edited, around: edited), .init(keyword: "x", around: edited),
                .init(keyword: String(repeating: "字", count: 27)), .init(status: "unknown")
            ]
            for query in invalid {
                await #expect(throws: AdminError.self) { _ = try await Store.read(on: sql, scope: grant, query: query) }
            }
            await #expect(throws: AdminError.self) {
                try await Store.requireHoldTarget(on: sql, scope: grant, messageID: edited)
            }
        }

        func verifyRevisions(_ sql: any SQLDatabase) async throws {
            let grant = scope(full: true)
            let retracted = try await Store.read(on: sql, scope: grant, query: .init(status: "withdrawn"))
            #expect(retracted.items.map(\.id) == [withdrawn])
            let changes = try await Store.read(on: sql, scope: grant, query: .init(status: "edited"))
            #expect(changes.items.map(\.id) == [edited] && changes.items.first?.history.isEmpty == true)
            let precise = try await Store.read(on: sql, scope: grant, query: .init(messageID: edited))
            let item = try #require(precise.items.first)
            #expect(item.attachmentCount == 1 && item.text == "修订")
            #expect(item.history.first?.text == "初稿" && item.history.first?.revision == "1")
            #expect(!item.historyTruncated)
            let oldText = try await Store.read(on: sql, scope: grant, query: .init(keyword: "初稿"))
            #expect(oldText.items.isEmpty)
            try await Store.requireHoldTarget(on: sql, scope: grant, messageID: withdrawn)
            for id in [otherAuthor, late, foreign] {
                await #expect(throws: AdminError.self) {
                    try await Store.requireHoldTarget(on: sql, scope: grant, messageID: id)
                }
            }
            for _ in 0..<20 {
                try await sql.raw("""
                    UPDATE im.messages SET content_revision=content_revision+1, text_body=content_revision::text
                    WHERE message_id=\(bind: edited)
                    """).run()
            }
            let latest = try await Store.read(on: sql, scope: grant, query: .init(messageID: edited))
            let result = try #require(latest.items.first)
            #expect(result.historyTruncated && result.history.count == 20 && result.history.first?.revision == "21")
        }
    }
}
