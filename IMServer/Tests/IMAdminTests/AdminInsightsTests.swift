import FluentPostgresDriver
import Foundation
import HTTPTypes
import IMServer
import IMServerContracts
import IMServerHTTP
import IMServerInfrastructure
import Logging
import NIOPosix
import SQLKit
import Testing
import Vapor
import VaporTesting

@Suite("后台设备与数据概览", .serialized)
struct AdminInsightsTests {
    @Test("网关在线观测只接受独立鉴权的有界回环请求")
    func presence() async throws {
        let app = try Application(.testing)
        let key = Data(repeating: 1, count: 32).base64EncodedString()
        let device = UUID()
        let initialRoutes = app.routes.all.count
        app.serverConfiguration.hostname = "0.0.0.0"
        GatewayAdminPresenceRoute.register(on: app, secret: key) { _ in .init(userCount: 0, onlineDeviceIDs: []) }
        app.serverConfiguration.hostname = "127.0.0.1"
        GatewayAdminPresenceRoute.register(on: app, secret: nil) { _ in .init(userCount: 0, onlineDeviceIDs: []) }
        GatewayAdminPresenceRoute.register(on: app, secret: "bad") { _ in .init(userCount: 0, onlineDeviceIDs: []) }
        #expect(app.routes.all.count == initialRoutes)
        GatewayAdminPresenceRoute.register(on: app, secret: key) { ids in
            .init(userCount: 7, onlineDeviceIDs: Set(ids.filter { $0 == device }))
        }
        do {
            try await app.testing { client in
                let path = URI(string: "internal/admin/presence")
                let headers: HTTPFields = [.authorization: "Bearer \(key)"]
                let unauthorized = try await client.send(.post, headers: [:], to: path)
                #expect(unauthorized.status == .unauthorized)
                let tooMany = try await client.send(.post, headers: headers, to: path, beforeSend: { request in
                    try request.content.encode(PresenceBody(deviceIDs: Array(repeating: device, count: 51)))
                })
                #expect(tooMany.status == .badRequest)
                let response = try await client.send(.post, headers: headers, to: path, beforeSend: { request in
                    try request.content.encode(PresenceBody(deviceIDs: [device, UUID()]))
                })
                #expect(response.status == .ok)
                #expect(response.headers[.cacheControl] == "no-store")
                let snapshot = try ServerJSON.decode(AdminPresenceSnapshot.self, from: try await response.body.data() ?? Data())
                #expect(snapshot.userCount == 7)
                #expect(snapshot.onlineDeviceIDs == [device])
            }
            try await app.shutdown()
        } catch {
            try? await app.shutdown()
            throw error
        }
    }

    @Test("统计口径、设备筛选、过期命令和吊销事件",
          .enabled(if: ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_IS_DISPOSABLE"] == "1"))
    func persistence() async throws {
        let url = try #require(ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_URL"])
        let loops = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let resources = DatabaseResources(eventLoopGroup: loops, logger: Logger(label: "admin-insights-test"), ownsEventLoopGroup: true)
        resources.databases.use(try .postgres(url: url), as: .psql)
        do {
            let db = resources.database()
            let sql = try #require(db as? any SQLDatabase)
            let user = UUID(), target = UUID(), sibling = UUID()
            let offline = PostgresAdminInsights(database: db)
            let baseline = try await offline.overview()
            #expect(baseline.onlineUsers == nil)
            try await seed(sql, user: user, target: target, sibling: sibling)
            let insights = PostgresAdminInsights(database: db) { ids in
                .init(userCount: 1, onlineDeviceIDs: Set(ids.filter { $0 == target }))
            }
            let reading = try await insights.overview()
            #expect(reading.registeredUsers >= baseline.registeredUsers + 1)
            #expect(reading.activeDevices >= 2)
            #expect(reading.onlineUsers == 1)
            #expect(reading.messageCount == baseline.messageCount + 1)
            #expect(reading.resourceBytes == baseline.resourceBytes + 300)
            #expect(reading.callAttempts == baseline.callAttempts + 2)
            #expect(reading.connectedCalls == baseline.connectedCalls + 1)
            #expect(try await insights.overview() == reading)

            let active = try await insights.devices(userID: nil, query: "@INSIGHT_SCOPE", status: "active", after: nil, limit: 1)
            let next = try #require(active.next)
            let second = try await insights.devices(userID: user, query: "", status: "active", after: next, limit: 1)
            #expect(second.next == nil)
            let page = active.items + second.items
            #expect(Set(page.map(\.deviceID)) == [target, sibling])
            let item = try #require(page.first { $0.deviceID == target })
            #expect(item.online == true && item.clientVersion == "1.0")
            #expect(page.first { $0.deviceID == sibling }?.online == false)
            let byName = try await offline.devices(userID: user, query: "%_", status: nil, after: nil, limit: 50)
            #expect(byName.items.map(\.deviceID) == [target] && byName.items.first?.online == nil)
            let unreachable = PostgresAdminInsights(database: db) { _ in throw AdminError.unavailable }
            #expect(try await unreachable.overview().onlineUsers == nil)
            let unknown = try await unreachable.devices(userID: user, query: target.uuidString, status: nil, after: nil, limit: 1)
            #expect(unknown.items == byName.items)
            let expired = try await insights.devices(userID: user, query: user.uuidString, status: "expired", after: nil, limit: 50)
            #expect(expired.items.count == 1)
            await #expect(throws: AdminError.self) {
                _ = try await insights.devices(userID: user, query: "", status: nil, after: "invalid", limit: 1)
            }
            try await checkRevoke(sql, insights: insights, item: item, sibling: sibling)
            try await resources.shutdown()
        } catch {
            try? await resources.shutdown()
            throw error
        }
    }

    private func checkRevoke(_ sql: any SQLDatabase, insights: PostgresAdminInsights, item: AdminDevice, sibling: UUID) async throws {
        let user = item.userID, target = item.deviceID, principal = "admin:insights"
        func request(_ version: String) async throws -> UUID {
            let operation = UUID()
            try await sql.raw("""
                INSERT INTO im_admin.audit(operation_id, principal, action, target_user_id, device_id, session_version, outcome, occurred_at)
                VALUES (\(bind: operation), \(bind: principal), 'device_revoke', \(bind: user), \(bind: target), \(bind: version), 'pending', now())
                """).run()
            return operation
        }
        func revoke(_ operation: UUID, _ version: String) async throws -> String {
            try await insights.revokeDevice(userID: user, deviceID: target, sessionVersion: version,
                                            operationID: operation, principal: principal)
        }
        await #expect(throws: AdminError.self) { _ = try await revoke(UUID(), item.sessionVersion) }
        let stale = try await request("stale")
        #expect(try await revoke(stale, "stale") == "stale")
        #expect(try await sql.raw("SELECT 1 FROM im.auth_devices WHERE device_id = \(bind: target) AND revoked_at IS NULL").first() != nil)
        let fresh = try await request(item.sessionVersion)
        #expect(try await revoke(fresh, item.sessionVersion) == "revoked")
        #expect(try await revoke(fresh, item.sessionVersion) == "revoked")
        let duplicate = try await request(item.sessionVersion)
        #expect(try await revoke(duplicate, item.sessionVersion) == "already_revoked")
        let revoked = try await insights.devices(userID: nil, query: target.uuidString, status: "revoked", after: nil, limit: 1)
        #expect(revoked.items.first?.revokedAt != nil)
        let propagated = try await sql.raw("""
            SELECT 1 FROM im_admin.audit WHERE operation_id = \(bind: fresh) AND completed_at IS NOT NULL AND outcome = 'revoked'
              AND EXISTS (SELECT 1 FROM im.device_refresh_sessions WHERE device_id = \(bind: target) AND revoked_at IS NOT NULL)
              AND EXISTS (SELECT 1 FROM im.push_device_endpoints WHERE device_id = \(bind: target) AND disabled_at IS NOT NULL)
              AND EXISTS (SELECT 1 FROM im.auth_devices WHERE device_id = \(bind: sibling) AND revoked_at IS NULL)
              AND (SELECT count(*) FROM im.device_revocation_events WHERE user_id = \(bind: user) AND device_id = \(bind: target)) = 1
            """).first()
        #expect(propagated != nil)
    }

    private func seed(_ sql: any SQLDatabase, user: UUID, target: UUID, sibling: UUID) async throws {
        try await sql.raw("""
            INSERT INTO im.public_user_profiles(user_id, public_handle, display_name, created_at, updated_at)
            VALUES (\(bind: user), 'insight_scope', '设备测试', now(), now())
            """).run()
        try await sql.raw("""
            INSERT INTO im.auth_devices(user_id, device_id, display_name, platform, client_version, created_at, last_active_at, session_expires_at)
            VALUES (\(bind: user), \(bind: target), 'Test%_Phone', 'iOS', '1.0', now(), now(), now()+interval '2 days'),
                   (\(bind: user), \(bind: sibling), 'TestMac', 'macOS', NULL, now(), now(), now()+interval '1 day'),
                   (\(bind: user), gen_random_uuid(), 'Old', 'Android', NULL, now()-interval '2 days', now()-interval '2 days', now()-interval '1 day')
            """).run()
        try await sql.raw("""
            INSERT INTO im.device_refresh_sessions(user_id,device_id,refresh_hmac,issued_at,expires_at)
            VALUES (\(bind: user), \(bind: target), repeat('a',64), now(), now()+interval '1 day')
            """).run()
        try await sql.raw("""
            INSERT INTO im.push_device_endpoints(device_id,provider,environment,endpoint_generation,encrypted_token,updated_at)
            VALUES (\(bind: target), 'apns', 'development', gen_random_uuid(), 'unused', now())
            """).run()
        try await sql.raw("""
            WITH room AS (
                INSERT INTO im.rooms(room_id, room_shard_id, capacity_profile_id, room_sequence, timeline_sequence)
                VALUES(gen_random_uuid(), 'test', 'standard', 2, 2) RETURNING room_id
            )
            INSERT INTO im.messages(message_id, room_id, room_sequence, timeline_sequence, sender_user_id,
                                    client_message_id, text_body, created_at, accepted_event_storage, accepted_event_id, accepted_membership_revision)
            SELECT gen_random_uuid(), room_id, n, n, \(bind: user), gen_random_uuid(), '消息', sent_at, 'message_row', gen_random_uuid(), 0
            FROM room CROSS JOIN (VALUES (1, now()-interval '25 hours'), (2, now())) sends(n, sent_at)
            """).run()
        try await sql.raw("""
            INSERT INTO im.call_sessions(call_id,client_call_id,room_id,topology,caller_user_id,caller_device_id,initial_kind,current_kind,
                state,end_reason,livekit_room_name,ring_deadline_at,connected_at,ended_at,created_at)
            SELECT gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),1,\(bind: user),\(bind: target),1,1,4,1,
                gen_random_uuid()::text,started,CASE WHEN connected THEN started END,started,started
            FROM (VALUES (now(), true), (now(), false), (now()-interval '25 hours', true)) calls(started, connected)
            """).run()
        try await sql.raw("""
            WITH media AS (
                INSERT INTO im.media_objects(media_id,owner_user_id,content_type,byte_count,state,upload_session_id,expires_at,state_updated_at,created_at)
                VALUES(gen_random_uuid(),\(bind: user),'image/png',300,'available',gen_random_uuid(),now(),now(),now()) RETURNING media_id
            )
            INSERT INTO im.resource_blob_placements(placement_id,media_id,generation,reference_json,byte_count,sha256,state,verified_at)
            SELECT gen_random_uuid(),media_id,n,'{}',300,decode(repeat('00',32),'hex'),state,now()
            FROM media CROSS JOIN (VALUES (1,'retiring'), (2,'active')) placements(n,state)
            """).run()
    }
}

private struct PresenceBody: Content { let deviceIDs: [UUID] }
