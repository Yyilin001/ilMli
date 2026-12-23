import IMActorContracts
import IMServerApplication
import IMServerContracts
import FluentKit
import Foundation
import IMCore
import SQLKit


/// 基于 PostgreSQL 的账号停用实现。
public struct PostgresAccountDisableService: AccountDisabling, Sendable {
    private let policyOwners: any PolicyMutationExecuting
    private let operatorPrincipal: String

    /// 配置固定的运维主体及负责执行策略变更的 Owner。
    ///
    /// - Parameters:
    ///   - operatorPrincipal: 运维主体标识，需符合通用运维主体格式。
    ///   - policyOwners: 负责提交停用策略变更的 Owner。
    /// - Throws: 运维主体格式非法时抛出
    ///   ``AccountDisableError/invalidOperatorPrincipal``。
    package init(operatorPrincipal: String, policyOwners: any PolicyMutationExecuting) throws {
        guard DurableWorkOperatorReplayService.isValidPrincipal(operatorPrincipal) else {
            throw AccountDisableError.invalidOperatorPrincipal
        }
        self.operatorPrincipal = operatorPrincipal
        self.policyOwners = policyOwners
    }

    /// 在单个事务内停用账号并吊销其全部凭据。
    ///
    /// 凭据签发与刷新会先获取同一账号状态锁后才返回凭据，因此顺序保证：
    /// 要么新签发的凭据被本事务吊销，要么签发流程观察到停用状态而拒绝签发。
    /// 事务内依次处理操作幂等、账号既有停用、停用记录写入、直发策略修订递增、
    /// 设备与令牌吊销、公开资料暂停及传播发件箱写入，最后登记设备吊销事件，
    /// 让各网关副本关闭已建立的连接。
    ///
    /// - Parameter command: 已校验的停用命令。
    /// - Returns: 停用结果。
    /// - Throws: 用户标识非法时抛出 ``AccountDisableError/invalidUserID``；
    ///   同一操作标识已用于其他账号时抛出 ``AccountDisableError/operationConflict``；
    ///   连接不可用、时刻不可编码、计数已饱和或资料暂停未生效时抛出
    ///   ``AccountDisableError/unavailable``。
    public func disable(_ command: AccountDisableCommand) async throws -> AccountDisableOutcome {
        guard let userUUID = command.userID.uuidValue else { throw AccountDisableError.invalidUserID }
        do {
            let execution = try await policyOwners.changeExecution(.disable(.init(command: command, operatorPrincipal: operatorPrincipal)))
            guard case .disable(let receipt) = execution.result else { throw AccountDisableError.unavailable }
            // 历史回执可能属于已解封的账号，不能用旧回执覆盖当前状态。
            if !execution.replayed && receipt.kind == .disabled {
                SessionRevocationFloorCache.recordAccountDisabled(userID: userUUID)
            } else {
                SessionRevocationFloorCache.scheduleImmediateRefresh()
            }
            if execution.replayed, receipt.kind == .disabled { return .idempotent(disabledAt: receipt.disabledAt) }
            return receipt.outcome
        } catch PolicyAuthorizationLifecycleError.identityConflict { throw AccountDisableError.operationConflict }
    }

    public func restore(_ command: AccountRestoreCommand) async throws -> AccountRestoreOutcome {
        guard let userUUID = command.userID.uuidValue else { throw AccountDisableError.invalidUserID }
        let wire = PolicyAccountRestoreCommandWire(userID: userUUID, operationID: command.operationID,
            disableOperationID: command.disableOperationID, operatorPrincipal: operatorPrincipal)
        do {
            let result = try await policyOwners.change(.restore(wire))
            guard case .restore(let restored) = result else { throw AccountDisableError.unavailable }
            // 下一次认证重新拉取账号停用快照，设备撤销水位仍然有效。
            SessionRevocationFloorCache.scheduleImmediateRefresh()
            return restored ? .restored : .notCurrent
        } catch PolicyAuthorizationLifecycleError.identityConflict { throw AccountDisableError.operationConflict }
    }

    /// 只读、有界地扫描到期项。到期操作 ID 与封禁同时提交，让重复扫描和多个副本共用同一份回执。
    public static func expiredDisables(database: any Database, limit: Int = 25) async throws
        -> [(userID: UUID, disableOperationID: UUID, operationID: UUID)] {
        guard let sql = database as? any SQLDatabase, (1...100).contains(limit) else { throw AccountDisableError.unavailable }
        let rows = try await sql.raw("""
            SELECT user_id, operation_id, expiry_operation_id FROM im.account_disables
            WHERE expires_at <= CURRENT_TIMESTAMP
            ORDER BY expires_at, user_id LIMIT \(bind: limit)
            """).all(decoding: ExpiredDisable.self)
        return rows.map { ($0.user_id, $0.operation_id, $0.expiry_operation_id) }
    }

    private struct ExpiredDisable: Decodable {
        let user_id: UUID
        let operation_id: UUID
        let expiry_operation_id: UUID
    }
}

/// Policy Owner 事务内的停用写入；上下文证明负责授权，不能作为业务入口直接提交。
package struct PostgresAccountDisableMutation: Sendable {
    private let operatorPrincipal: String

    package init(operatorPrincipal: String) throws {
        guard DurableWorkOperatorReplayService.isValidPrincipal(operatorPrincipal) else {
            throw AccountDisableError.invalidOperatorPrincipal
        }
        self.operatorPrincipal = operatorPrincipal
    }

    package func applyPolicyOperation(_ command: AccountDisableCommand, occurredAt: Date,
                                      context: PolicyMutationContext) async throws -> AccountDisableOutcome {
        let mutation = DurablePolicyMutation.disable(try .init(command: command, operatorPrincipal: operatorPrincipal))
        try context.require(scope: mutation.scope, operationKey: mutation.operationKey, fingerprint: mutation.fingerprint)
        guard let user = command.userID.uuidValue else { throw AccountDisableError.invalidUserID }
        return try await applyDisable(command, userUUID: user, transaction: context.transaction,
            occurredAt: occurredAt)
    }

    private func applyDisable(_ command: AccountDisableCommand, userUUID: UUID, transaction: any Database,
        occurredAt: Date) async throws -> AccountDisableOutcome {
            guard let sql = transaction as? any SQLDatabase else { throw AccountDisableError.unavailable }
            // 凭据签发和刷新在返回凭据前使用同一把锁。
            // 此顺序保证：新签发的凭据要么被本事务撤销，
            // 要么签发过程看到账号已禁用而不返回凭据。
            try await lockOperation(sql, operationID: command.operationID)
            try await lockAccountState(sql, userID: userUUID)

            if let prior = try await sql.raw("""
                SELECT user_id, disabled_at, operator_principal, reason,
                       extract(epoch FROM (expires_at - disabled_at))::integer AS duration_seconds
                FROM im.account_disables WHERE operation_id = \(bind: command.operationID)
                UNION ALL
                SELECT user_id, disabled_at, operator_principal, reason,
                       extract(epoch FROM (expires_at - disabled_at))::integer AS duration_seconds
                FROM im.account_disable_history WHERE operation_id = \(bind: command.operationID)
                """).first(decoding: PriorDisable.self) {
                guard prior.user_id == userUUID, prior.reason == command.reason.rawValue,
                      prior.operator_principal == operatorPrincipal, prior.duration_seconds == command.durationSeconds
                else { throw AccountDisableError.operationConflict }
                return .idempotent(disabledAt: prior.disabled_at)
            }
            if let prior = try await sql.raw("SELECT user_id, disabled_at FROM im.account_disables WHERE user_id = \(bind: userUUID)").first(decoding: DisableRecord.self) {
                return .alreadyDisabled(disabledAt: prior.disabledAt)
            }

            guard postgresTimestampCanEncode(occurredAt) else { throw AccountDisableError.unavailable }
            let expiresAt = command.durationSeconds.map { occurredAt.addingTimeInterval(TimeInterval($0)) }
            let expiryOperationID = expiresAt.map { _ in UUID() }
            guard let persisted = try await sql.raw("""
                INSERT INTO im.account_disables (user_id, operation_id, reason, operator_principal, disabled_at,
                    expires_at, expiry_operation_id)
                VALUES (\(bind: userUUID), \(bind: command.operationID), \(bind: command.reason.rawValue),
                    \(bind: operatorPrincipal), \(bind: occurredAt), \(bind: expiresAt), \(bind: expiryOperationID))
                RETURNING user_id, disabled_at
                """).first(decoding: DisableRecord.self) else { throw AccountDisableError.unavailable }
            try await advancePolicy(sql, userID: userUUID, occurredAt: occurredAt)
            try await sql.raw("UPDATE im.auth_devices SET revoked_at = COALESCE(revoked_at, \(bind: occurredAt)) WHERE user_id = \(bind: userUUID)").run()
            try await sql.raw("UPDATE im.device_refresh_sessions SET revoked_at = COALESCE(revoked_at, \(bind: occurredAt)) WHERE user_id = \(bind: userUUID)").run()
            if let profile = try await sql.raw("""
                WITH candidate AS MATERIALIZED (
                    SELECT user_id, state
                    FROM im.public_user_profiles
                    WHERE user_id = \(bind: userUUID) AND state <> 'deleted'
                      AND state <> 'suspended'
                    FOR UPDATE
                ), updated AS (
                    UPDATE im.public_user_profiles AS profile
                    SET state = 'suspended', avatar_media_id = NULL,
                        revision = profile.revision + 1,
                        visibility_revision = profile.visibility_revision + 1,
                        updated_at = \(bind: occurredAt)
                    FROM candidate
                    WHERE profile.user_id = candidate.user_id
                      AND profile.revision < \(bind: Int64.max)
                      AND profile.visibility_revision < \(bind: Int64.max)
                    RETURNING profile.revision
                )
                SELECT updated.revision, candidate.state
                FROM candidate LEFT JOIN updated ON TRUE
                """).first(decoding: DisabledProfileRow.self) {
                // 符合条件的资料必须实际被停用。修订号缺失时须区分
                // 计数器耗尽与无需变更资料状态的情形。
                guard let revision = profile.revision else { throw AccountDisableError.unavailable }
                try await sql.raw("""
                    UPDATE im.account_disables
                    SET profile_previous_state = \(bind: profile.state), suspended_revision = \(bind: revision)
                    WHERE user_id = \(bind: userUUID)
                    """).run()
                try await sql.raw("""
                    INSERT INTO im.public_profile_update_outbox
                        (source_event_id, source_user_id, revision, created_at)
                    VALUES (\(bind: command.operationID), \(bind: userUUID), \(bind: revision), \(bind: occurredAt))
                    """).run()
                try await sql.raw("""
                    INSERT INTO im.profile_security_invalidation_outbox
                        (source_event_id, source_user_id, revision, profile_state, profile_updated_at, created_at)
                    VALUES (\(bind: command.operationID), \(bind: userUUID), \(bind: revision), 'suspended',
                            \(bind: occurredAt), \(bind: occurredAt))
                    """).run()
            }
            // 持久化网关工作器在每个网关副本上消费这条逐设备事件流，
            // 并关闭已认证的套接字。
            try await sql.raw("INSERT INTO im.device_revocation_events (user_id, device_id, created_at) SELECT user_id, device_id, \(bind: occurredAt) FROM im.auth_devices WHERE user_id = \(bind: userUUID) ON CONFLICT (device_id) DO NOTHING").run()
            SessionRevocationFloorCache.scheduleImmediateRefresh()
            // 保留上方的原生时间绑定，同时返回后续重放
            // 会解码出的确切已提交回执时间。
            return .disabled(disabledAt: persisted.disabledAt)
    }

    package func applyRestore(_ wire: PolicyAccountRestoreCommandWire, occurredAt: Date,
                              context: PolicyMutationContext) async throws -> AccountRestoreOutcome {
        let mutation = DurablePolicyMutation.restore(wire)
        try context.require(scope: mutation.scope, operationKey: mutation.operationKey, fingerprint: mutation.fingerprint)
        guard wire.operatorPrincipal == operatorPrincipal, let sql = context.transaction as? any SQLDatabase,
              postgresTimestampCanEncode(occurredAt) else { throw AccountDisableError.unavailable }
        try await lockOperation(sql, operationID: wire.operationID)
        try await lockAccountState(sql, userID: wire.userID)

        // 策略日志清理后仍可重放已完成的同一次解封，绝不解除之后重新创建的封禁。
        if let prior = try await sql.raw("""
            SELECT user_id, operation_id, restored_by FROM im.account_disable_history
            WHERE restore_operation_id = \(bind: wire.operationID)
            """).first(decoding: PriorRestore.self) {
            guard prior.user_id == wire.userID, prior.operation_id == wire.disableOperationID,
                  prior.restored_by == operatorPrincipal else { throw AccountDisableError.operationConflict }
            return .restored
        }
        guard let disabled = try await sql.raw("""
            DELETE FROM im.account_disables
            WHERE user_id = \(bind: wire.userID) AND operation_id = \(bind: wire.disableOperationID)
            RETURNING disabled_at, expires_at, operator_principal, reason, profile_previous_state, suspended_revision
            """).first(decoding: RestorableDisable.self) else { return .notCurrent }

        try await sql.raw("""
            INSERT INTO im.account_disable_history
                (user_id, operation_id, disabled_at, expires_at, operator_principal, reason,
                 restore_operation_id, restored_at, restored_by)
            VALUES (\(bind: wire.userID), \(bind: wire.disableOperationID), \(bind: disabled.disabled_at),
                    \(bind: disabled.expires_at), \(bind: disabled.operator_principal), \(bind: disabled.reason),
                    \(bind: wire.operationID), \(bind: occurredAt), \(bind: operatorPrincipal))
            """).run()
        try await advancePolicy(sql, userID: wire.userID, occurredAt: occurredAt)

        // 只解除本次封禁造成的资料暂停。不改已删除、独立暂停或后来被其他操作改写的资料。
        if let previous = disabled.profile_previous_state, let revision = disabled.suspended_revision {
            try await sql.raw("""
                WITH restored AS (
                    UPDATE im.public_user_profiles
                    SET state = \(bind: previous), revision = revision + 1,
                        visibility_revision = visibility_revision + 1, updated_at = \(bind: occurredAt)
                    WHERE user_id = \(bind: wire.userID) AND state = 'suspended' AND revision = \(bind: revision)
                    RETURNING user_id, revision
                )
                INSERT INTO im.public_profile_update_outbox (source_event_id, source_user_id, revision, created_at)
                SELECT \(bind: wire.operationID), user_id, revision, \(bind: occurredAt) FROM restored
                """).run()
        }
        // 旧凭据和撤销事件保持原样，必须重新登录创建新设备会话。
        SessionRevocationFloorCache.scheduleImmediateRefresh()
        return .restored
    }

    private func advancePolicy(_ sql: any SQLDatabase, userID: UUID, occurredAt: Date) async throws {
        guard try await sql.raw("""
            INSERT INTO im.user_direct_send_policy_versions AS version (user_id, revision, updated_at)
            VALUES (\(bind: userID), 2, \(bind: occurredAt))
            ON CONFLICT (user_id) DO UPDATE
            SET revision = version.revision + 1, updated_at = EXCLUDED.updated_at
            WHERE version.revision < \(bind: Int64.max)
            RETURNING user_id
            """).first() != nil else { throw AccountDisableError.unavailable }
    }

    /// 取得账号状态咨询锁。
    ///
    /// - Parameters:
    ///   - sql: 当前事务使用的数据库连接。
    ///   - userID: 目标用户。
    /// - Throws: 加锁失败时抛出。
    private func lockAccountState(_ sql: any SQLDatabase, userID: UUID) async throws {
        let key = "account-state:" + userID.uuidString
        try await sql.raw("SELECT pg_advisory_xact_lock(hashtextextended(\(bind: key), 0))").run()
    }

    /// 取得停用操作咨询锁。
    ///
    /// - Parameters:
    ///   - sql: 当前事务使用的数据库连接。
    ///   - operationID: 操作标识。
    /// - Throws: 加锁失败时抛出。
    private func lockOperation(_ sql: any SQLDatabase, operationID: UUID) async throws {
        let key = "account-disable-operation:" + operationID.uuidString
        try await sql.raw("SELECT pg_advisory_xact_lock(hashtextextended(\(bind: key), 0))").run()
    }
}

private struct DisableRecord: Decodable {
    let userID: UUID
    let disabledAt: Date
    enum CodingKeys: String, CodingKey { case userID = "user_id"; case disabledAt = "disabled_at" }
}

private struct DisabledProfileRow: Decodable {
    let revision: Int64?
    let state: String
}

private struct PriorDisable: Decodable {
    let user_id: UUID
    let disabled_at: Date
    let operator_principal: String
    let reason: String
    let duration_seconds: Int?
}

private struct PriorRestore: Decodable {
    let user_id: UUID
    let operation_id: UUID
    let restored_by: String
}

private struct RestorableDisable: Decodable {
    let disabled_at: Date
    let expires_at: Date?
    let operator_principal: String
    let reason: String
    let profile_previous_state: String?
    let suspended_revision: Int64?
}
