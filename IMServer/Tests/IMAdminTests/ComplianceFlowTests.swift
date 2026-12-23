import FluentPostgresDriver
import Foundation
import HTTPTypes
import IMServer
import IMServerApplication
import IMServerContracts
import IMServerHTTP
import IMServerInfrastructure
import Logging
import NIOPosix
import SQLKit
import Testing
import Vapor
import VaporTesting

@Suite("合规工单与调取权限", .serialized)
struct ComplianceFlowTests {
    // RFC 6238 附录 B 的 SHA1 向量，保留六位。
    let seed = Data("12345678901234567890".utf8).base64EncodedString()
    let gate = Data(repeating: 73, count: 32).base64EncodedString()

    @Test("动态码只在有限时间内可用")
    func totp() {
        let time = Date(timeIntervalSince1970: 2_000_000_000)
        #expect(AdminTOTP.verify("279037", secret: seed, at: time) == 66_666_666)
        #expect(AdminTOTP.verify("279037", secret: seed, at: time.addingTimeInterval(61)) == nil)
        #expect(AdminTOTP.verify("2790370", secret: seed, at: time) == nil)
        #expect(AdminTOTP.verify("287082", secret: seed, at: Date(timeIntervalSince1970: 59)) == 1)
    }

    @Test("独立入口、动态码不可重放、四种角色、审批范围、失败审计及关闭后的保全",
          .enabled(if: ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_IS_DISPOSABLE"] == "1"))
    func flow() async throws {
        let url = try #require(ProcessInfo.processInfo.environment["IM_ADMIN_TEST_DATABASE_URL"])
        let loops = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let resources = DatabaseResources(eventLoopGroup: loops, logger: Logger(label: "compliance-test"), ownsEventLoopGroup: true)
        resources.databases.use(try .postgres(url: url), as: .psql)
        let db = resources.database()
        let app = try Application(.testing)
        let passwords = PasswordHashWorker()
        do {
            let sql = try #require(db as? any SQLDatabase)
            let fixture = Trial()
            try await fixture.seed(sql)
            let backend = PostgresAdminCompliance(database: db, localShards: ["local"])
            try await backend.verifySchema()
            let hash = try await passwords.hash("isolated-test-password")
            let service = try AdminService(accounts: [
                .init(username: "case.requester", passwordHash: hash, role: .investigator, otpSecretBase64: seed)
            ], store: PostgresAdminStore(database: db), passwords: passwords,
                now: { Date(timeIntervalSince1970: 2_000_000_000) }, compliance: backend) { _, _ in throw AdminError.forbidden }
            try AdminRoutes(service: service, origin: "https://admin.example.test", complianceGateBase64: gate).register(on: app)
            try await app.testing { client in
                try await login(client)
            }
            try await fixture.exercise(backend, sql: sql)
            try await fixture.exerciseHoldOnly(backend, sql: sql)
            try await app.shutdown()
            try await passwords.shutdown()
            try await resources.shutdown()
        } catch {
            try? await app.shutdown()
            try? await passwords.shutdown()
            try? await resources.shutdown()
            throw error
        }
    }

    private func login(_ client: any TestClient) async throws {
        struct Body: Content {
            let username: String
            let password: String
            let otp: String
        }
        let body = Body(username: "case.requester", password: "isolated-test-password", otp: "279037")
        var headers: HTTPFields = [.origin: "https://admin.example.test"]
        headers[HTTPField.Name("X-IM-Admin")!] = "1"
        let path: URI = "admin/api/compliance/login"
        let bypass = try await client.send(.post, headers: headers, to: path, beforeSend: { try $0.content.encode(body) })
        #expect(bypass.status == .forbidden)
        headers[HTTPField.Name("X-IM-Compliance-Gate")!] = gate
        let normal = try await client.send(.post, headers: headers, to: "admin/api/login", beforeSend: { try $0.content.encode(body) })
        #expect(normal.status == .unauthorized)
        let ok = try await client.send(.post, headers: headers, to: path, beforeSend: { try $0.content.encode(body) })
        #expect(ok.status == .ok && ok.headers[.cacheControl] == "no-store")
        let duplicate = try await client.send(.post, headers: headers, to: path, beforeSend: { try $0.content.encode(body) })
        #expect(duplicate.status == .unauthorized)
        let cookie = try #require(ok.headers[.setCookie])
        headers[.cookie] = String(cookie.split(separator: ";")[0])
        let ordinary = try await client.send(.get, headers: headers, to: "admin/api/users")
        #expect(ordinary.status == .forbidden)
        struct Empty: Content {}
        let cases = try await client.send(.post, headers: headers, to: "admin/api/compliance/cases", beforeSend: { try $0.content.encode(Empty()) })
        #expect(cases.status == .ok)
    }

    private struct Trial: Sendable {
        let room = UUID(), target = UUID(), sender = UUID(), id = UUID()
        let sent = Date(timeIntervalSince1970: 1_750_000_000)
        let investigator = AdminIdentity(username: "case.requester", role: .investigator, expiresAt: .distantFuture)
        let approver = AdminIdentity(username: "case.approver", role: .approver, expiresAt: .distantFuture)
        let auditor = AdminIdentity(username: "case.auditor", role: .auditor, expiresAt: .distantFuture)

        func seed(_ sql: any SQLDatabase) async throws {
            try await sql.raw("""
                INSERT INTO im.rooms(room_id,room_kind,room_shard_id,capacity_profile_id,room_sequence,timeline_sequence)
                VALUES (\(bind: room),'group','local','standard',1,1)
                """).run()
            try await sql.raw("""
                INSERT INTO im.messages(message_id,room_id,room_sequence,timeline_sequence,sender_user_id,client_message_id,
                    text_body,created_at,accepted_event_storage,accepted_event_id,accepted_membership_revision)
                VALUES (\(bind: target),\(bind: room),1,1,\(bind: sender),gen_random_uuid(),'private-example',
                        \(bind: sent),'message_row',gen_random_uuid(),0)
                """).run()
        }

        func exercise(_ service: PostgresAdminCompliance, sql: any SQLDatabase) async throws {
            let request = ComplianceAction.submit(.init(operationID: id, reference: "trial-100",
                basis: "只读核验指定消息的测试工单", roomID: room, firstUserID: nil, secondUserID: nil,
                senderID: sender, from: sent.addingTimeInterval(-5), to: sent.addingTimeInterval(60),
                allowWithdrawn: true, allowHistory: true, allowHold: true))
            let read = ComplianceAction.messages(caseID: id, query: .init(keyword: "private-example"))
            let approval = ComplianceAction.decide(.init(caseID: id, operationID: UUID(), decision: .approve, note: "测试同意"))
            let stranger = AdminIdentity(username: "case.other", role: .investigator, expiresAt: .distantFuture)
            let general = AdminIdentity(username: "ops.test", role: .operatorRole, expiresAt: .distantFuture)
            let samePerson = AdminIdentity(username: investigator.username, role: .approver, expiresAt: .distantFuture)
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: general, action: request) }
            for _ in 0...1 {
                guard case .item(let item) = try await service.perform(identity: investigator, action: request)
                    else { Issue.record("未创建工单"); return }
                #expect(item.id == id && item.status == "pending")
            }
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: investigator, action: read) }
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: samePerson, action: approval) }
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: investigator, action: approval) }
            for _ in 0...1 {
                guard case .item(let item) = try await service.perform(identity: approver, action: approval)
                    else { Issue.record("审批失败"); return }
                #expect(item.status == "approved" && item.expiresAt != nil)
            }
            for actor in [general, approver, auditor, stranger] {
                await #expect(throws: AdminError.self) { _ = try await service.perform(identity: actor, action: read) }
            }
            guard case .messages(let page) = try await service.perform(identity: investigator, action: read)
                else { Issue.record("未返回查询结果"); return }
            #expect(page.items.map(\.id) == [target])
            try await testAuditFailure(service, sql: sql, action: read)
            let hold = ComplianceAction.hold(.init(caseID: id, messageID: target, operationID: UUID(), note: "固定测试证据"))
            guard case .hold(let held) = try await service.perform(identity: investigator, action: hold)
                else { Issue.record("保全失败"); return }
            #expect(held.releasedAt == nil)
            let close = ComplianceAction.decide(.init(caseID: id, operationID: UUID(), decision: .close, note: "测试结束"))
            _ = try await service.perform(identity: approver, action: close)
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: investigator, action: read) }
            guard case .holds(let holds) = try await service.perform(identity: investigator, action: .holds(caseID: id))
                else { Issue.record("无保全记录"); return }
            #expect(holds.count == 1 && holds.first?.releasedAt == nil)
            let release = ComplianceAction.release(.init(caseID: id, messageID: target, operationID: UUID(), note: "测试解除保全"))
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: investigator, action: release) }
            _ = try await service.perform(identity: approver, action: release)
            let audit = ComplianceAction.audit(caseID: id, before: nil)
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: investigator, action: audit) }
            guard case .audit(let log) = try await service.perform(identity: auditor, action: audit)
                else { Issue.record("无审计记录"); return }
            #expect(log.items.contains { $0.action == "messages" && $0.outcome == "denied" })
            #expect(log.items.contains { $0.action == "messages" && $0.count == 1 })
            let data = try JSONEncoder().encode(log)
            #expect(!String(decoding: data, as: UTF8.self).contains("private-example"))
            await #expect(throws: (any Error).self) {
                try await sql.raw("DELETE FROM im_compliance.audit WHERE case_id = \(bind: id)").run()
            }
            await #expect(throws: (any Error).self) {
                try await sql.raw("UPDATE im_compliance.cases SET sender_id = NULL WHERE id = \(bind: id)").run()
            }
        }

        func exerciseHoldOnly(_ service: PostgresAdminCompliance, sql: any SQLDatabase) async throws {
            let ticket = UUID()
            let request = ComplianceAction.submit(.init(operationID: ticket, reference: "trial-200",
                basis: "本测试只允许固定已知编号不得读取原文", roomID: room, firstUserID: nil, secondUserID: nil,
                senderID: nil, from: sent.addingTimeInterval(-1), to: sent.addingTimeInterval(60),
                allowWithdrawn: true, allowHistory: true, allowHold: true, holdOnly: true))
            _ = try await service.perform(identity: investigator, action: request)
            let changed = ComplianceAction.submit(.init(operationID: ticket, reference: "trial-200",
                basis: "本测试只允许固定已知编号不得读取原文", roomID: room, firstUserID: nil, secondUserID: nil,
                senderID: nil, from: sent.addingTimeInterval(-1), to: sent.addingTimeInterval(60),
                allowWithdrawn: true, allowHistory: true, allowHold: true, holdOnly: false))
            await #expect(throws: AdminError.self) { _ = try await service.perform(identity: investigator, action: changed) }
            let approval = ComplianceAction.decide(.init(caseID: ticket, operationID: UUID(), decision: .approve, note: "同意仅保全"))
            _ = try await service.perform(identity: approver, action: approval)
            for query in [ComplianceQuery(), .init(messageID: target), .init(around: target)] {
                await #expect(throws: AdminError.self) {
                    _ = try await service.perform(identity: investigator, action: .messages(caseID: ticket, query: query))
                }
            }
            let hold = ComplianceAction.hold(.init(caseID: ticket, messageID: target, operationID: UUID(), note: "保全已知编号"))
            for _ in 0..<2 {
                guard case .hold(let held) = try await service.perform(identity: investigator, action: hold)
                else { Issue.record("仅保全失败"); return }
                #expect(held.releasedAt == nil && held.messageID == target)
            }
            let release = ComplianceAction.release(.init(caseID: ticket, messageID: target, operationID: UUID(), note: "解除测试保全"))
            _ = try await service.perform(identity: approver, action: release)
            let expired = UUID()
            try await sql.raw("""
                INSERT INTO im_compliance.cases(id,reference,basis,applicant,room_id,from_at,to_at,status,reviewer,note,expires_at)
                VALUES (\(bind: expired),'trial-300','本测试检查已到期的工单授权',\(bind: investigator.principal),
                        \(bind: room),\(bind: sent),\(bind: sent.addingTimeInterval(30)),
                        'approved',\(bind: approver.principal),'测试批准',now() - interval '30 seconds')
                """).run()
            await #expect(throws: AdminError.self) {
                _ = try await service.perform(identity: investigator, action: .messages(caseID: expired, query: .init()))
            }
            guard case .cases(let page) = try await service.perform(identity: investigator, action: .cases(caseID: expired, before: nil))
            else { Issue.record("无法查看已过期工单"); return }
            #expect(page.items.first?.status == "expired")
        }

        func testAuditFailure(_ service: PostgresAdminCompliance, sql: any SQLDatabase, action: ComplianceAction) async throws {
            try await sql.raw("""
                CREATE FUNCTION im_compliance.test_no_read_audit() RETURNS trigger LANGUAGE plpgsql AS $$
                BEGIN IF NEW.action='messages' AND NEW.outcome='succeeded' THEN RAISE EXCEPTION 'test unavailable'; END IF;
                RETURN NEW; END; $$
                """).run()
            try await sql.raw("""
                CREATE TRIGGER test_no_read_audit BEFORE INSERT ON im_compliance.audit
                FOR EACH ROW EXECUTE FUNCTION im_compliance.test_no_read_audit()
                """).run()
            await #expect(throws: (any Error).self) { _ = try await service.perform(identity: investigator, action: action) }
            try await sql.raw("DROP TRIGGER test_no_read_audit ON im_compliance.audit").run()
            try await sql.raw("DROP FUNCTION im_compliance.test_no_read_audit()").run()
        }
    }
}
