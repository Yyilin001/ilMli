import Foundation

public enum AdminRole: String, Codable, Sendable {
    case viewer, operatorRole = "operator", investigator, approver, auditor
    public var isCompliance: Bool {
        switch self {
        case .investigator, .approver, .auditor: true
        case .viewer, .operatorRole: false
        }
    }
}

/// 由受信部署配置提供，不接受浏览器指定角色或操作主体。
public struct AdminAccount: Codable, Sendable {
    public let username: String
    public let passwordHash: String
    public let role: AdminRole
    public let otpSecretBase64: String?
    public init(username: String, passwordHash: String, role: AdminRole, otpSecretBase64: String? = nil) {
        self.otpSecretBase64 = otpSecretBase64
        self.username = username; self.passwordHash = passwordHash; self.role = role
    }
}

public struct AdminIdentity: Codable, Sendable, Equatable {
    public let username: String
    public let role: AdminRole
    public let expiresAt: Date
    public init(username: String, role: AdminRole, expiresAt: Date) {
        self.username = username; self.role = role; self.expiresAt = expiresAt
    }
    public var principal: String { "admin:\(username)" }
}

public struct AdminSession: Sendable {
    public let digest: String
    public let username: String
    public let credentialVersion: String
    public let expiresAt: Date
    public let otpStep: Int64?
    public init(digest: String, username: String, credentialVersion: String, expiresAt: Date, otpStep: Int64? = nil) {
        self.otpStep = otpStep
        self.digest = digest; self.username = username; self.credentialVersion = credentialVersion; self.expiresAt = expiresAt
    }
}

public struct AdminUser: Codable, Sendable {
    public let userID: UUID
    public let publicHandle: String
    public let displayName: String
    public let state: String
    public let accountKind: String
    public let createdAt: Date
    public let disabledAt: Date?
    public let disableOperationID: UUID?
    public let disabledUntil: Date?
    public let disableReason: String?
    public let activeDevices: Int
    public init(userID: UUID, publicHandle: String, displayName: String, state: String, accountKind: String,
                createdAt: Date, disabledAt: Date?, activeDevices: Int, disableOperationID: UUID? = nil,
                disabledUntil: Date? = nil, disableReason: String? = nil) {
        self.disableOperationID = disableOperationID
        self.disabledUntil = disabledUntil
        self.disableReason = disableReason
        self.userID = userID; self.publicHandle = publicHandle; self.displayName = displayName
        self.state = state; self.accountKind = accountKind; self.createdAt = createdAt
        self.disabledAt = disabledAt; self.activeDevices = activeDevices
    }
}

public struct AdminAudit: Codable, Sendable, Equatable {
    public let sequence: String
    public let operationID: UUID
    public let principal: String?
    public let action: String
    public let targetUserID: UUID?
    public let reason: String?
    public let durationSeconds: Int?
    public let disableOperationID: UUID?
    public let deviceID: UUID?
    public let sessionVersion: String?
    public let outcome: String
    public let occurredAt: Date
    public let completedAt: Date?
    public init(sequence: String, operationID: UUID, principal: String?, action: String, targetUserID: UUID?,
                reason: String?, outcome: String, occurredAt: Date, completedAt: Date?, durationSeconds: Int? = nil,
                disableOperationID: UUID? = nil, deviceID: UUID? = nil, sessionVersion: String? = nil) {
        self.durationSeconds = durationSeconds
        self.disableOperationID = disableOperationID
        self.deviceID = deviceID
        self.sessionVersion = sessionVersion
        self.sequence = sequence; self.operationID = operationID; self.principal = principal; self.action = action
        self.targetUserID = targetUserID; self.reason = reason; self.outcome = outcome
        self.occurredAt = occurredAt; self.completedAt = completedAt
    }
}

public enum AdminError: Error, Sendable { case unauthorized, forbidden, invalidInput, notFound, conflict, rateLimited, unavailable }

/// 同一 operationID 的重放必须完全匹配初始意图，包括临时封禁时长和设备会话版本。
public enum AdminChange: Equatable, Sendable {
    case disable(reason: AccountDisableReason, durationSeconds: Int?)
    case restore(disableOperationID: UUID)
    case revoke(deviceID: UUID, sessionVersion: String)

    public var action: String {
        switch self {
        case .disable: "account_disable"
        case .restore: "account_restore"
        case .revoke: "device_revoke"
        }
    }
}

public struct AdminAuditFilter: Sendable {
    public let principal: String?
    public let action: String?
    public let outcome: String?
    public let from: Date?
    public let to: Date?

    public init(principal: String? = nil, action: String? = nil, outcome: String? = nil,
                from: Date? = nil, to: Date? = nil) {
        self.principal = principal
        self.action = action
        self.outcome = outcome
        self.from = from
        self.to = to
    }
}

public protocol AdminStore: Sendable {
    func consumeLoginBudget(username: String?, now: Date) async throws -> Bool
    func createSession(_ session: AdminSession, replacing digest: String?, now: Date) async throws
    func session(digest: String, now: Date) async throws -> AdminSession?
    func revokeSession(digest: String, principal: String, now: Date) async throws
    func users(query: String, state: String?, kind: String?, after: UUID?, limit: Int) async throws -> [AdminUser]
    func user(id: UUID) async throws -> AdminUser?
    func record(principal: String?, action: String, target: UUID?, outcome: String, now: Date) async throws
    func prepareChange(id: UUID, principal: String, target: UUID, change: AdminChange, now: Date) async throws -> AdminAudit
    func finishChange(id: UUID, outcome: String, now: Date) async throws -> AdminAudit
    func audit(id: UUID) async throws -> AdminAudit?
    func audits(before: Int64?, target: UUID?, filter: AdminAuditFilter, limit: Int) async throws -> [AdminAudit]
}
