import Crypto
import FluentKit
import Foundation
import IMServerContracts
import SQLKit

/// 服务端只通过此入口调取。案件行锁、业务结果和成功审计共用一次提交，失败不返回正文。
package struct PostgresAdminCompliance: AdminCompliance {
    let database: any Database
    let localShards: Set<String>?

    /// 仅本机隔离演示库和测试可省略分片白名单。
    package init(database: any Database, localShards: Set<String>?) {
        self.database = database
        self.localShards = localShards
    }

    package func verifySchema() async throws {
        guard let sql = database as? any SQLDatabase,
              try await sql.raw("""
                SELECT 1 FROM im_compliance.schema_version
                WHERE version = 1 AND to_regclass('im_compliance.cases') IS NOT NULL
                  AND to_regclass('im_compliance.audit') IS NOT NULL
                  AND to_regclass('im_compliance.otp_steps') IS NOT NULL
                  AND to_regclass('im_compliance.query_limits') IS NOT NULL
                  AND to_regclass('im_compliance.legal_holds') IS NOT NULL
                  AND to_regclass('im_compliance.held_messages') IS NOT NULL
                  AND to_regclass('im_compliance.held_versions') IS NOT NULL
                  AND to_regclass('im_compliance.held_resources') IS NOT NULL
                  AND to_regprocedure('im.compliance_media_held(uuid)') IS NOT NULL
                  AND (SELECT count(*) FROM pg_trigger
                       WHERE tgenabled IN ('O','A') AND (tgrelid,tgname) IN (
                        ('im_compliance.audit'::regclass,'compliance_audit_guard'),
                        ('im_compliance.cases'::regclass,'compliance_case_guard'),
                        ('im.messages'::regclass,'compliance_revision_archive'),
                        ('im.message_content_versions'::regclass,'compliance_revision_guard'),
                        ('im.media_objects'::regclass,'compliance_media_guard'),
                        ('im.resource_blob_placements'::regclass,'compliance_placement_guard'),
                        ('im.resource_catalog'::regclass,'compliance_catalog_guard'))) = 7
                """).first() != nil else { throw AdminError.unavailable }
    }

    package func perform(identity: AdminIdentity, action: ComplianceAction) async throws -> ComplianceResult {
        guard let sql = database as? any SQLDatabase else { throw AdminError.unavailable }
        let intent = try ComplianceIntent(action)
        do {
            guard identity.expiresAt > Date(), intent.allowed(for: identity.role) else { throw AdminError.forbidden }
            if case .messages = action {
                try await consumeReadBudget(on: sql, principal: identity.principal)
            }
            return try await database.transaction { db in
                guard let connection = db as? any SQLDatabase else { throw AdminError.unavailable }
                try await connection.raw("SET LOCAL statement_timeout = '3000ms'").run()
                try await connection.raw("SET LOCAL lock_timeout = '1500ms'").run()
                let replay = try await intent.replayed(on: connection, principal: identity.principal)
                let result = try await execute(action, as: identity, replay: replay, on: connection)
                try await intent.record(on: connection, principal: identity.principal, result: result, replay: replay)
                guard identity.expiresAt > Date() else { throw AdminError.unauthorized }
                // 等待房间锁或读取历史期间若已到期，回滚操作及成功回执。
                if intent.requiresGrant {
                    guard try await connection.raw("""
                        SELECT 1 FROM im_compliance.cases WHERE id = \(bind: intent.caseID)::uuid
                          AND status = 'approved' AND expires_at > clock_timestamp()
                        """).first() != nil else { throw AdminError.forbidden }
                }
                return result
            }
        } catch {
            try await intent.record(on: sql, principal: identity.principal, result: nil, replay: false)
            throw error
        }
    }

    private func consumeReadBudget(on sql: any SQLDatabase, principal: String) async throws {
        guard try await sql.raw("""
            INSERT INTO im_compliance.query_limits AS q (principal, window_start, attempts)
            VALUES (\(bind: principal), clock_timestamp(), 1)
            ON CONFLICT(principal) DO UPDATE SET
                attempts = CASE WHEN q.window_start + interval '60 seconds' <= now() THEN 1 ELSE q.attempts + 1 END,
                window_start = CASE WHEN q.window_start + interval '60 seconds' <= now() THEN now() ELSE q.window_start END
            WHERE q.attempts < 30 OR q.window_start + interval '60 seconds' <= now()
            RETURNING principal
            """).first() != nil else { throw AdminError.rateLimited }
    }

    private func execute(_ action: ComplianceAction, as identity: AdminIdentity, replay: Bool,
                         on sql: any SQLDatabase) async throws -> ComplianceResult {
        switch action {
        case .cases(let id, let before):
            return .cases(try await listCases(on: sql, identity: identity, id: id, before: before))
        case .submit(let input):
            if !replay { try await submit(on: sql, input: input, applicant: identity.principal) }
            return .item(try await lockedCase(on: sql, id: input.operationID, identity: identity))
        case .decide(let decision):
            let item = try await lockedCase(on: sql, id: decision.caseID, identity: identity)
            guard item.applicant != identity.principal else { throw AdminError.forbidden }
            if replay { return .item(item) }
            try await decide(on: sql, input: decision, item: item, reviewer: identity.principal)
            return .item(try await lockedCase(on: sql, id: item.id, identity: identity))
        case .messages(let id, let query):
            let item = try await grantedCase(on: sql, id: id, identity: identity)
            guard !item.scope.holdOnly else { throw AdminError.forbidden }
            return .messages(try await PostgresComplianceMessages.read(on: sql, scope: item.scope, query: query))
        case .holds(let id):
            _ = try await lockedCase(on: sql, id: id, identity: identity)
            return .holds(try await PostgresComplianceHolds.list(on: sql, caseID: id))
        case .hold(let request):
            let item = try await grantedCase(on: sql, id: request.caseID, identity: identity)
            guard item.scope.allowHold else { throw AdminError.forbidden }
            try await PostgresComplianceMessages.requireHoldTarget(on: sql, scope: item.scope, messageID: request.messageID)
            if replay { return try await existingHold(on: sql, request: request) }
            return .hold(try await PostgresComplianceHolds.place(on: sql, caseID: item.id, roomID: item.scope.roomID,
                messageID: request.messageID, principal: identity.principal))
        case .release(let request):
            // 关闭/到期撤销调阅权限，不自动释放证据。只有另一位审批员可以显式解除。
            let item = try await lockedCase(on: sql, id: request.caseID, identity: identity)
            guard item.applicant != identity.principal, item.scope.allowHold else { throw AdminError.forbidden }
            if replay { return try await existingHold(on: sql, request: request) }
            return .hold(try await PostgresComplianceHolds.release(on: sql, caseID: item.id, messageID: request.messageID,
                                                                    principal: identity.principal))
        case .audit(let id, let before):
            return .audit(try await listAudit(on: sql, id: id, before: before))
        }
    }

    private func existingHold(on sql: any SQLDatabase, request: ComplianceHoldRequest) async throws -> ComplianceResult {
        guard let row = try await PostgresComplianceHolds.find(on: sql, caseID: request.caseID, messageID: request.messageID)
        else { throw AdminError.conflict }
        return .hold(row)
    }

    private func grantedCase(on sql: any SQLDatabase, id: UUID, identity: AdminIdentity) async throws -> ComplianceCase {
        let item = try await lockedCase(on: sql, id: id, identity: identity)
        guard item.applicant == identity.principal, item.status == "approved",
              let expires = item.expiresAt, expires > Date() else { throw AdminError.forbidden }
        try await PostgresComplianceMessages.requireRoom(on: sql, roomID: item.scope.roomID, localShards: localShards)
        if let first = item.scope.firstUserID, let second = item.scope.secondUserID {
            guard try await PostgresComplianceMessages.resolveDirectRoom(on: sql, first: first, second: second) == item.scope.roomID
            else { throw AdminError.forbidden }
        }
        return item
    }
}

/// 写请求仅保存规范化参数摘要与审核说明。调取关键词、消息正文、凭据均不得进入审计。
private struct ComplianceIntent: Sendable {
    let name: String
    let caseID: UUID?
    var messageID: UUID?
    var operationID: UUID?
    var digest: String?
    var note: String?
    var requiresGrant: Bool { name == "messages" || name == "hold" }

    init(_ action: ComplianceAction) throws {
        switch action {
        case .cases(let id, _): name = "cases"; caseID = id
        case .audit(let id, _): name = "audit"; caseID = id
        case .submit(let v):
            name = "submit"; caseID = v.operationID; operationID = v.operationID
            digest = try Self.digest(v)
        case .decide(let v):
            name = v.decision.rawValue; caseID = v.caseID; operationID = v.operationID
            digest = try Self.digest(v); note = v.note
        case .messages(let id, let query):
            name = "messages"; caseID = id; messageID = query.messageID ?? query.around
        case .holds(let id): name = "holds"; caseID = id
        case .hold(let v), .release(let v):
            if case .hold = action { name = "hold" } else { name = "release" }
            caseID = v.caseID; messageID = v.messageID; operationID = v.operationID
            digest = try Self.digest(v); note = v.note
        }
    }

    private static func digest(_ input: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return SHA256.hash(data: try encoder.encode(input)).map { String(format: "%02x", $0) }.joined()
    }

    func allowed(for role: AdminRole) -> Bool {
        switch name {
        case "cases", "holds": role.isCompliance
        case "submit", "messages", "hold": role == .investigator
        case "approve", "reject", "close", "release": role == .approver
        case "audit": role == .auditor
        default: false
        }
    }

    func replayed(on sql: any SQLDatabase, principal: String) async throws -> Bool {
        guard let operationID else { return false }
        if let note { try validateComplianceText(note, size: 3...300) }
        try await sql.raw("SELECT pg_advisory_xact_lock(hashtextextended(\(bind: "compliance:" + operationID.uuidString), 0))").run()
        struct Previous: Decodable { let principal: String; let action: String; let request_digest: String }
        guard let row = try await sql.raw("""
            SELECT principal, action, request_digest FROM im_compliance.audit WHERE operation_id = \(bind: operationID)
            """).first(decoding: Previous.self) else { return false }
        guard row.principal == principal, row.action == name, row.request_digest == digest else { throw AdminError.conflict }
        return true
    }

    func record(on sql: any SQLDatabase, principal: String, result: ComplianceResult?, replay: Bool) async throws {
        let count: Int? = switch result {
        case .cases(let page): page.items.count
        case .messages(let page): page.items.count
        case .holds(let holds): holds.count
        case .audit(let page): page.items.count
        case .hold, .item: 1
        case nil: nil
        }
        let commit = result != nil && !replay
        try await sql.raw("""
            INSERT INTO im_compliance.audit(case_id,principal,action,outcome,result_count,message_id,note,operation_id,request_digest)
            VALUES (\(bind: caseID),\(bind: principal),\(bind: name),\(bind: result == nil ? "denied" : "succeeded"),
                    \(bind: count),\(bind: messageID),\(bind: commit ? note : nil),
                    \(bind: commit ? operationID : nil),\(bind: commit ? digest : nil))
            """).run()
    }
}
