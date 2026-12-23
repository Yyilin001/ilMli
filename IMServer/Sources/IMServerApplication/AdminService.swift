import Crypto
import Foundation
import IMCore
import IMServerContracts

/// 管理用例统一执行认证与授权，HTTP 层不能自行拼装操作主体。
public struct AdminService: Sendable {
    private let accounts: [String: AdminAccount]
    private let store: any AdminStore
    private let passwords: any PasswordHashing
    private let compliance: (any AdminCompliance)?
    private let insights: (any AdminInsights)?
    private let restoreAccount: @Sendable (String, AccountRestoreCommand) async throws -> AccountRestoreOutcome
    private let disableAccount: @Sendable (String, AccountDisableCommand) async throws -> AccountDisableOutcome
    private let now: @Sendable () -> Date
    public let sessionLifetime: TimeInterval = 1_800

    public init(accounts: [AdminAccount], store: any AdminStore, passwords: any PasswordHashing,
                now: @escaping @Sendable () -> Date = Date.init,
                insights: (any AdminInsights)? = nil,
                compliance: (any AdminCompliance)? = nil,
                restoreAccount: @escaping @Sendable (String, AccountRestoreCommand) async throws -> AccountRestoreOutcome = { _, _ in throw AdminError.unavailable },
                disableAccount: @escaping @Sendable (String, AccountDisableCommand) async throws -> AccountDisableOutcome) throws {
        guard !accounts.isEmpty, accounts.count <= 100,
              Set(accounts.map(\.username)).count == accounts.count,
              accounts.allSatisfy({ $0.username != "system.expiry" && Self.validUsername($0.username) && PasswordHashPolicy.supports($0.passwordHash) }) else {
            throw AdminError.invalidInput
        }
        let protected = accounts.filter { $0.role.isCompliance }
        let seeds = protected.compactMap { $0.otpSecretBase64.flatMap { Data(base64Encoded: $0) } }
        guard (protected.isEmpty || compliance != nil), seeds.count == protected.count,
              Set(seeds).count == protected.count, seeds.allSatisfy({ $0.count == 20 }),
              accounts.allSatisfy({ $0.role.isCompliance || $0.otpSecretBase64 == nil })
        else { throw AdminError.invalidInput }
        self.compliance = compliance
        self.insights = insights
        self.restoreAccount = restoreAccount
        self.accounts = Dictionary(uniqueKeysWithValues: accounts.map { ($0.username, $0) })
        self.store = store; self.passwords = passwords; self.disableAccount = disableAccount; self.now = now
    }

    public static func validUsername(_ value: String) -> Bool {
        (3...64).contains(value.utf8.count) && value.utf8.allSatisfy {
            (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 || $0 == 46
        }
    }

    public func login(username: String, password: String, otp: String? = nil, replacing oldToken: String?) async throws -> (token: String, identity: AdminIdentity) {
        guard username.utf8.count <= 64, password.utf8.count <= 1_024 else { throw AdminError.invalidInput }
        let account = accounts[username]
        guard try await store.consumeLoginBudget(username: account?.username, now: now()) else { throw AdminError.rateLimited }
        let validPassword = PasswordHashPolicy.accepts(password)
        let matches = try await passwords.verify(validPassword ? password : "invalid-password-input", created: account?.passwordHash ?? PasswordHashPolicy.dummyDigest)
        let step = account.flatMap { AdminTOTP.verify(otp, secret: $0.otpSecretBase64, at: now()) }
        guard let account, validPassword, matches, account.role.isCompliance == (otp != nil),
              !account.role.isCompliance || step != nil else {
            try await store.record(principal: account.map { "admin:\($0.username)" }, action: "login", target: nil, outcome: "rejected", now: now())
            throw AdminError.unauthorized
        }
        let token = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).map { String(format: "%02x", $0) }.joined() }
        let expires = now().addingTimeInterval(sessionLifetime)
        try await store.createSession(.init(digest: Self.digest(token), username: username,
            credentialVersion: Self.version(account), expiresAt: expires, otpStep: step), replacing: tokenDigest(token: oldToken), now: now())
        return (token, .init(username: username, role: account.role, expiresAt: expires))
    }

    public func identity(token: String?) async throws -> AdminIdentity {
        guard let digest = tokenDigest(token: token), let session = try await store.session(digest: digest, now: now()),
              let account = accounts[session.username], session.credentialVersion == Self.version(account), session.expiresAt > now() else {
            throw AdminError.unauthorized
        }
        return .init(username: account.username, role: account.role, expiresAt: session.expiresAt)
    }

    public func logout(token: String?) async throws {
        let identity = try await identity(token: token)
        guard let digest = tokenDigest(token: token) else { throw AdminError.unauthorized }
        try await store.revokeSession(digest: digest, principal: identity.principal, now: now())
    }

    public func complianceAction(token: String?, action: ComplianceAction) async throws -> ComplianceResult {
        let identity = try await identity(token: token)
        guard let compliance else { throw AdminError.forbidden }
        return try await compliance.perform(identity: identity, action: action)
    }

    public func generalIdentity(token: String?) async throws -> AdminIdentity {
        let current = try await identity(token: token)
        guard !current.role.isCompliance else { throw AdminError.forbidden }
        return current
    }

    public func overview(token: String?) async throws -> AdminOverview {
        _ = try await generalIdentity(token: token)
        guard let insights else { throw AdminError.unavailable }
        return try await insights.overview()
    }

    public func devices(token: String?, userID: UUID?, query: String, status: String?, after: String?, limit: Int) async throws -> AdminDevicePage {
        let identity = try await generalIdentity(token: token)
        guard let insights else { throw AdminError.unavailable }
        guard query.utf8.count <= 128, (1...50).contains(limit),
              status.map({ ["active", "revoked", "expired"].contains($0) }) ?? true,
              after.map({ UUID(uuidString: $0) != nil }) ?? true else { throw AdminError.invalidInput }
        let result = try await insights.devices(userID: userID, query: query, status: status, after: after, limit: limit)
        try await store.record(principal: identity.principal, action: "devices_search", target: userID, outcome: "succeeded", now: now())
        return result
    }

    public func users(token: String?, query: String, state: String? = nil, kind: String? = nil,
                      after: UUID?, limit: Int) async throws -> [AdminUser] {
        let identity = try await generalIdentity(token: token)
        guard query.utf8.count <= 80, (1...50).contains(limit),
              state.map({ ["active", "hidden", "deleted", "suspended", "disabled", "temporary", "permanent"].contains($0) }) ?? true,
              kind.map({ ["regular", "system", "customer_support"].contains($0) }) ?? true
        else { throw AdminError.invalidInput }
        let rows = try await store.users(query: query, state: state, kind: kind, after: after, limit: limit)
        try await store.record(principal: identity.principal, action: "users_search", target: nil, outcome: "succeeded", now: now())
        return rows
    }

    public func user(token: String?, id: UUID) async throws -> AdminUser {
        let identity = try await generalIdentity(token: token)
        guard let user = try await store.user(id: id) else { throw AdminError.notFound }
        try await store.record(principal: identity.principal, action: "user_view", target: id, outcome: "succeeded", now: now())
        return user
    }

    public func change(token: String?, id: UUID, userID: UUID, change: AdminChange) async throws -> AdminAudit {
        let identity = try await generalIdentity(token: token)
        guard identity.role == .operatorRole else {
            try await store.record(principal: identity.principal, action: change.action, target: userID, outcome: "forbidden", now: now())
            throw AdminError.forbidden
        }
        return try await execute(principal: identity.principal, id: id, userID: userID, change: change)
    }

    /// 仅供到期任务调用，使用封禁提交时分配的操作号。多副本、进程重启都复用同一回执。
    package func restoreExpired(id: UUID, userID: UUID, disableOperationID: UUID) async throws {
        _ = try await execute(principal: "admin:system.expiry", id: id, userID: userID,
                              change: .restore(disableOperationID: disableOperationID))
    }

    private func execute(principal: String, id: UUID, userID: UUID, change: AdminChange) async throws -> AdminAudit {
        switch change {
        case .disable(_, let duration):
            guard duration.map({ (60...31_536_000).contains($0) }) ?? true else { throw AdminError.invalidInput }
        case .restore(let original):
            guard id != original else { throw AdminError.invalidInput }
        case .revoke(_, let version):
            guard version.wholeMatch(of: /[0-9a-f]{16}/) != nil else { throw AdminError.invalidInput }
        }
        // 提交前固定目标和参数。响应丢失时，调用方用原操作编号恢复回执。
        let prepared = try await store.prepareChange(id: id, principal: principal, target: userID, change: change, now: now())
        guard prepared.outcome == "pending" else { return prepared }
        let outcome: String
        switch change {
        case .disable(let reason, let duration):
            let command = try AccountDisableCommand(userID: .init(userID.uuidString), operationID: id,
                                                    reason: reason, durationSeconds: duration)
            switch try await disableAccount(principal, command) {
            case .disabled, .idempotent: outcome = "disabled"
            case .alreadyDisabled: outcome = "already_disabled"
            }
        case .restore(let original):
            let command = try AccountRestoreCommand(userID: .init(userID.uuidString), operationID: id, disableOperationID: original)
            switch try await restoreAccount(principal, command) {
            case .restored: outcome = "restored"
            case .notCurrent: outcome = "stale"
            }
        case .revoke(let deviceID, let version):
            guard let insights else { throw AdminError.unavailable }
            outcome = try await insights.revokeDevice(userID: userID, deviceID: deviceID, sessionVersion: version,
                                                      operationID: id, principal: principal)
        }
        return try await store.finishChange(id: id, outcome: outcome, now: now())
    }

    public func audit(token: String?, id: UUID) async throws -> AdminAudit {
        _ = try await generalIdentity(token: token)
        guard let row = try await store.audit(id: id) else { throw AdminError.notFound }
        return row
    }

    public func audits(token: String?, before: Int64?, target: UUID?, filter: AdminAuditFilter = .init(),
                       limit: Int) async throws -> [AdminAudit] {
        _ = try await generalIdentity(token: token)
        guard (1...50).contains(limit), before.map({ $0 > 0 }) ?? true,
              filter.action.map({ ["login", "logout", "users_search", "user_view", "devices_search",
                                   "account_disable", "account_restore", "device_revoke"].contains($0) }) ?? true,
              filter.outcome.map({ ["succeeded", "rejected", "forbidden", "pending", "disabled", "already_disabled",
                                    "restored", "stale", "revoked", "already_revoked"].contains($0) }) ?? true
        else { throw AdminError.invalidInput }
        if let from = filter.from, let to = filter.to, from >= to { throw AdminError.invalidInput }
        let principal = try filter.principal.map { name in
            let username = name.hasPrefix("admin:") ? String(name.dropFirst(6)) : name
            guard Self.validUsername(username) else { throw AdminError.invalidInput }
            return "admin:" + username
        }
        return try await store.audits(before: before, target: target,
            filter: .init(principal: principal, action: filter.action, outcome: filter.outcome, from: filter.from, to: filter.to),
            limit: limit)
    }

    private func tokenDigest(token: String?) -> String? {
        guard let token, token.count == 64, token.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return Self.digest(token)
    }
    private static func digest(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }
    private static func version(_ account: AdminAccount) -> String {
        let base = account.username + ":" + account.passwordHash + ":" + account.role.rawValue
        return digest(base + (account.otpSecretBase64.map { ":" + $0 } ?? ""))
    }
}
