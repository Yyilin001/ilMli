import Foundation

/// 合规调取仅在独立后台调用，权限、时间和范围由服务端的工单绑定。
public enum ComplianceVerdict: String, Codable, Sendable { case approve, reject, close }

public struct ComplianceScope: Codable, Sendable {
    public let roomID: UUID
    public let senderID: UUID?
    public let from: Date
    public let to: Date
    public let allowWithdrawn: Bool
    public let allowHistory: Bool
    public let allowHold: Bool
    public let holdOnly: Bool

    public let firstUserID: UUID?
    public let secondUserID: UUID?

    public init(roomID: UUID, senderID: UUID?, from: Date, to: Date, allowWithdrawn: Bool, allowHistory: Bool,
                allowHold: Bool, firstUserID: UUID? = nil, secondUserID: UUID? = nil, holdOnly: Bool = false) {
        self.firstUserID = firstUserID
        self.secondUserID = secondUserID
        self.roomID = roomID
        self.senderID = senderID
        self.from = from
        self.to = to
        self.allowWithdrawn = allowWithdrawn
        self.allowHistory = allowHistory
        self.allowHold = allowHold
        self.holdOnly = holdOnly
    }
}

public struct ComplianceQuery: Codable, Sendable {
    public let messageID: UUID?
    public let senderID: UUID?
    public let keyword: String?
    public let status: String?
    public let before: String?
    public let around: UUID?

    public init(messageID: UUID? = nil, senderID: UUID? = nil, keyword: String? = nil, status: String? = nil,
                before: String? = nil, around: UUID? = nil) {
        self.messageID = messageID
        self.senderID = senderID
        self.keyword = keyword
        self.status = status
        self.before = before
        self.around = around
    }
}

public struct CompliancePage: Codable, Sendable {
    public let items: [ComplianceMessage]
    public let next: String?

    public init(items: [ComplianceMessage], next: String?) {
        self.items = items
        self.next = next
    }
}

public struct ComplianceMessage: Codable, Sendable {
    public let id: UUID
    public let sequence: String
    public let senderID: UUID
    public let createdAt: Date
    public let text: String
    public let revision: String
    public let withdrawnAt: Date?
    public let attachmentCount: Int
    public let history: [ComplianceRevision]
    public let historyTruncated: Bool

    public init(id: UUID, sequence: String, senderID: UUID, createdAt: Date, text: String, revision: String,
                withdrawnAt: Date?, attachmentCount: Int, history: [ComplianceRevision],
                historyTruncated: Bool = false) {
        self.id = id
        self.sequence = sequence
        self.senderID = senderID
        self.createdAt = createdAt
        self.text = text
        self.revision = revision
        self.withdrawnAt = withdrawnAt
        self.attachmentCount = attachmentCount
        self.history = history
        self.historyTruncated = historyTruncated
    }
}

public struct ComplianceRevision: Codable, Sendable {
    public let revision: String
    public let text: String
    public let archivedAt: Date

    public init(revision: String, text: String, archivedAt: Date) {
        self.revision = revision
        self.text = text
        self.archivedAt = archivedAt
    }
}

public struct ComplianceHold: Codable, Sendable {
    public let id: UUID
    public let messageID: UUID
    public let createdAt: Date
    public let releasedAt: Date?
    public let resourceCount: Int
    public let missingCount: Int

    public init(id: UUID, messageID: UUID, createdAt: Date, releasedAt: Date?, resourceCount: Int,
                missingCount: Int) {
        self.id = id
        self.messageID = messageID
        self.createdAt = createdAt
        self.releasedAt = releasedAt
        self.resourceCount = resourceCount
        self.missingCount = missingCount
    }
}

public struct ComplianceCase: Codable, Sendable {
    public let id: UUID
    public let sequence: String
    public let reference: String
    public let basis: String
    public let applicant: String
    public let createdAt: Date
    public let status: String
    public let scope: ComplianceScope
    public let expiresAt: Date?
    public let reviewer: String?
    public let note: String?

    public init(id: UUID, sequence: String, reference: String, basis: String, applicant: String,
                createdAt: Date, status: String, scope: ComplianceScope, expiresAt: Date?, reviewer: String?,
                note: String?) {
        self.id = id
        self.sequence = sequence
        self.reference = reference
        self.basis = basis
        self.applicant = applicant
        self.createdAt = createdAt
        self.status = status
        self.scope = scope
        self.expiresAt = expiresAt
        self.reviewer = reviewer
        self.note = note
    }
}

public struct ComplianceCases: Codable, Sendable {
    public let items: [ComplianceCase]
    public let next: String?

    public init(items: [ComplianceCase], next: String?) {
        self.items = items
        self.next = next
    }
}

public struct ComplianceAudit: Codable, Sendable {
    public let sequence: String
    public let caseID: UUID?
    public let principal: String
    public let action: String
    public let outcome: String
    public let occurredAt: Date
    public let count: Int?
    public let messageID: UUID?
    public let note: String?

    public init(sequence: String, caseID: UUID?, principal: String, action: String, outcome: String,
                occurredAt: Date, count: Int?, messageID: UUID?, note: String?) {
        self.sequence = sequence
        self.caseID = caseID
        self.principal = principal
        self.action = action
        self.outcome = outcome
        self.occurredAt = occurredAt
        self.count = count
        self.messageID = messageID
        self.note = note
    }
}

public struct ComplianceAudits: Codable, Sendable {
    public let items: [ComplianceAudit]
    public let next: String?

    public init(items: [ComplianceAudit], next: String?) {
        self.items = items
        self.next = next
    }
}

public struct ComplianceSubmission: Codable, Sendable {
    public let operationID: UUID
    public let reference: String
    public let basis: String
    public let roomID: UUID?
    public let firstUserID: UUID?
    public let secondUserID: UUID?
    public let senderID: UUID?
    public let from: Date
    public let to: Date
    public let allowWithdrawn: Bool
    public let allowHistory: Bool
    public let allowHold: Bool
    public let holdOnly: Bool

    public init(operationID: UUID, reference: String, basis: String, roomID: UUID?, firstUserID: UUID?,
                secondUserID: UUID?, senderID: UUID?, from: Date, to: Date, allowWithdrawn: Bool,
                allowHistory: Bool, allowHold: Bool, holdOnly: Bool = false) {
        self.operationID = operationID
        self.reference = reference
        self.basis = basis
        self.roomID = roomID
        self.firstUserID = firstUserID
        self.secondUserID = secondUserID
        self.senderID = senderID
        self.from = from
        self.to = to
        self.allowWithdrawn = allowWithdrawn
        self.allowHistory = allowHistory
        self.allowHold = allowHold
        self.holdOnly = holdOnly
    }
}

public struct ComplianceDecision: Codable, Sendable {
    public let caseID: UUID
    public let operationID: UUID
    public let decision: ComplianceVerdict
    public let note: String

    public init(caseID: UUID, operationID: UUID, decision: ComplianceVerdict, note: String) {
        self.caseID = caseID
        self.operationID = operationID
        self.decision = decision
        self.note = note
    }
}

public struct ComplianceHoldRequest: Codable, Sendable {
    public let caseID: UUID
    public let messageID: UUID
    public let operationID: UUID
    public let note: String

    public init(caseID: UUID, messageID: UUID, operationID: UUID, note: String) {
        self.caseID = caseID
        self.messageID = messageID
        self.operationID = operationID
        self.note = note
    }
}

public enum ComplianceAction: Sendable {
    case cases(caseID: UUID?, before: String?)
    case submit(ComplianceSubmission)
    case decide(ComplianceDecision)
    case messages(caseID: UUID, query: ComplianceQuery)
    case holds(caseID: UUID)
    case hold(ComplianceHoldRequest)
    case release(ComplianceHoldRequest)
    case audit(caseID: UUID?, before: String?)
}

public enum ComplianceResult: Sendable {
    case cases(ComplianceCases)
    case item(ComplianceCase)
    case messages(CompliancePage)
    case holds([ComplianceHold])
    case hold(ComplianceHold)
    case audit(ComplianceAudits)
}

public protocol AdminCompliance: Sendable {
    func perform(identity: AdminIdentity, action: ComplianceAction) async throws -> ComplianceResult
}
