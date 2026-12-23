import Foundation
import IMServerContracts
import SQLKit

func validateComplianceText(_ text: String, size: ClosedRange<Int>) throws {
    guard size.contains(text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count),
          text.unicodeScalars.count <= size.upperBound, !text.contains("\0")
    else { throw AdminError.invalidInput }
}

extension PostgresAdminCompliance {
    func submit(on sql: any SQLDatabase, input: ComplianceSubmission, applicant: String) async throws {
        try validateComplianceText(input.reference, size: 3...80)
        try validateComplianceText(input.basis, size: 10...500)
        guard input.from < input.to, input.to <= Date(), input.to.timeIntervalSince(input.from) <= 31 * 86400,
              !input.holdOnly || input.allowHold,
              !input.allowHold || (input.allowWithdrawn && input.allowHistory),
              postgresTimestampPrecedes(input.from, input.to) else { throw AdminError.invalidInput }
        let roomID: UUID
        switch (input.roomID, input.firstUserID, input.secondUserID) {
        case (let room?, nil, nil): roomID = room
        case (nil, let first?, let second?):
            guard input.senderID.map({ $0 == first || $0 == second }) ?? true else { throw AdminError.invalidInput }
            roomID = try await PostgresComplianceMessages.resolveDirectRoom(on: sql, first: first, second: second)
        default: throw AdminError.invalidInput
        }
        try await PostgresComplianceMessages.requireRoom(on: sql, roomID: roomID, localShards: localShards)
        try await sql.raw("""
            INSERT INTO im_compliance.cases (id, reference, basis, applicant, room_id, sender_id, from_at, to_at,
                allow_withdrawn, allow_history, allow_hold, first_user_id, second_user_id, hold_only)
            VALUES (\(bind: input.operationID), \(bind: input.reference), \(bind: input.basis), \(bind: applicant),
                \(bind: roomID), \(bind: input.senderID), \(bind: input.from), \(bind: input.to),
                \(bind: input.allowWithdrawn), \(bind: input.allowHistory), \(bind: input.allowHold),
                \(bind: input.firstUserID), \(bind: input.secondUserID), \(bind: input.holdOnly))
            """).run()
    }

    func decide(on sql: any SQLDatabase, input: ComplianceDecision, item: ComplianceCase, reviewer: String) async throws {
        let next: String
        switch (item.status, input.decision) {
        case ("pending", .approve): next = "approved"
        case ("pending", .reject): next = "rejected"
        case ("approved", .close), ("expired", .close): next = "closed"
        default: throw AdminError.conflict
        }
        try await sql.raw("""
            UPDATE im_compliance.cases SET status = \(bind: next), reviewer = \(bind: reviewer), note = \(bind: input.note),
                expires_at = CASE WHEN \(bind: next) = 'approved' THEN clock_timestamp() + interval '30 minutes'
                                  ELSE expires_at END
            WHERE id = \(bind: input.caseID)
            """).run()
    }

    func lockedCase(on sql: any SQLDatabase, id: UUID, identity: AdminIdentity) async throws -> ComplianceCase {
        let applicant = identity.role == .investigator ? identity.principal : nil
        guard let row = try await sql.raw("""
            SELECT * FROM im_compliance.cases WHERE id = \(bind: id)
                AND (\(bind: applicant)::text IS NULL OR applicant = \(bind: applicant)) FOR UPDATE
            """).first(decoding: CaseRow.self) else { throw AdminError.notFound }
        return row.value
    }

    func listCases(on sql: any SQLDatabase, identity: AdminIdentity, id: UUID?, before: String?) async throws -> ComplianceCases {
        let cursor = try Self.cursor(before)
        let applicant = identity.role == .investigator ? identity.principal : nil
        let rows = try await sql.raw("""
            SELECT * FROM im_compliance.cases WHERE (\(bind: applicant)::text IS NULL OR applicant = \(bind: applicant))
                AND (\(bind: id)::uuid IS NULL OR id = \(bind: id))
                AND (\(bind: cursor)::bigint IS NULL OR sequence < \(bind: cursor))
            ORDER BY sequence DESC LIMIT 26
            """).all(decoding: CaseRow.self)
        let items = rows.prefix(25).map(\.value)
        return .init(items: items, next: rows.count > 25 ? items.last?.sequence : nil)
    }

    func listAudit(on sql: any SQLDatabase, id: UUID?, before: String?) async throws -> ComplianceAudits {
        let cursor = try Self.cursor(before)
        let rows = try await sql.raw("""
            SELECT sequence, case_id, principal, action, outcome, occurred_at, result_count, message_id, note
            FROM im_compliance.audit WHERE (\(bind: id)::uuid IS NULL OR case_id = \(bind: id))
                AND (\(bind: cursor)::bigint IS NULL OR sequence < \(bind: cursor))
            ORDER BY sequence DESC LIMIT 26
            """).all(decoding: ComplianceAuditRow.self)
        let items = rows.prefix(25).map(\.value)
        return .init(items: items, next: rows.count > 25 ? items.last?.sequence : nil)
    }

    private static func cursor(_ before: String?) throws -> Int64? {
        guard let before else { return nil }
        guard let number = Int64(before), number > 0 else { throw AdminError.invalidInput }
        return number
    }
}

private struct CaseRow: Decodable {
    let id: UUID
    let sequence: Int64
    let reference: String
    let basis: String
    let applicant: String
    let created_at: Date
    let status: String
    let reviewer: String?
    let note: String?
    let expires_at: Date?
    let room_id: UUID
    let first_user_id: UUID?
    let second_user_id: UUID?
    let sender_id: UUID?
    let from_at: Date
    let to_at: Date
    let allow_withdrawn: Bool
    let allow_history: Bool
    let allow_hold: Bool
    let hold_only: Bool

    var value: ComplianceCase {
        let expired = status == "approved" && (expires_at ?? .distantPast) <= Date()
        return .init(id: id, sequence: String(sequence), reference: reference, basis: basis, applicant: applicant,
            createdAt: created_at, status: expired ? "expired" : status,
            scope: .init(roomID: room_id, senderID: sender_id, from: from_at, to: to_at,
                         allowWithdrawn: allow_withdrawn, allowHistory: allow_history, allowHold: allow_hold,
                         firstUserID: first_user_id, secondUserID: second_user_id, holdOnly: hold_only),
            expiresAt: expires_at, reviewer: reviewer, note: note)
    }
}

private struct ComplianceAuditRow: Decodable {
    let sequence: Int64
    let case_id: UUID?
    let principal: String
    let action: String
    let outcome: String
    let occurred_at: Date
    let result_count: Int?
    let message_id: UUID?
    let note: String?
    var value: ComplianceAudit {
        .init(sequence: String(sequence), caseID: case_id, principal: principal, action: action, outcome: outcome,
              occurredAt: occurred_at, count: result_count, messageID: message_id, note: note)
    }
}
