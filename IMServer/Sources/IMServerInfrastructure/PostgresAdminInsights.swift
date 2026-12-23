import FluentKit
import Foundation
import IMServerContracts
import SQLKit

/// 只对已通过管理服务鉴权的请求开放。在线状态取自认证连接目录，不由凭据有效期推断。
public actor PostgresAdminInsights: AdminInsights {
    private let database: any Database
    private let presence: AdminPresenceReader?
    private var cached: (value: Result<AdminOverview, Error>, deadline: ContinuousClock.Instant)?
    private var inFlight: Task<AdminOverview, Error>?

    package init(database: any Database, presence: AdminPresenceReader? = nil) {
        self.database = database
        self.presence = presence
    }

    /// 共享在途采集，成功缓存一分钟，失败退避五秒。超时不会以零或无标记的历史读数代替。
    public func overview() async throws -> AdminOverview {
        if let cached, ContinuousClock.now < cached.deadline { return try cached.value.get() }
        if let inFlight { return try await inFlight.value }
        let task = Task { [database, presence] in
            async let live = try? presence?([])
            let counts = try await Self.counts(database)
            return await AdminOverview(sampledAt: counts.sampled_at, registeredUsers: counts.registered_users,
                onlineUsers: live?.userCount, activeDevices: counts.active_devices,
                messageCount: counts.message_count, resourceBytes: counts.resource_bytes,
                callAttempts: counts.call_attempts, connectedCalls: counts.connected_calls)
        }
        inFlight = task
        let result = await task.result
        if inFlight == task {
            inFlight = nil
            let lifetime: Duration = switch result {
            case .success: .seconds(60)
            case .failure: .seconds(5)
            }
            cached = (result, .now + lifetime)
        }
        return try result.get()
    }

    private static func counts(_ database: any Database) async throws -> OverviewRow {
        try await database.transaction { db in
            guard let sql = db as? any SQLDatabase else { throw AdminError.unavailable }
            try await sql.raw("SET LOCAL statement_timeout = '2000ms'").run()
            // 单条语句采用同一快照。资源按有效物理放置计字节，避免按消息引用重复累加。
            guard let row = try await sql.raw("""
                SELECT CURRENT_TIMESTAMP AS sampled_at,
                    (SELECT count(*) FROM im.public_user_profiles WHERE account_kind = 'regular') AS registered_users,
                    (SELECT count(*) FROM im.auth_devices
                     WHERE revoked_at IS NULL AND session_expires_at > CURRENT_TIMESTAMP) AS active_devices,
                    (SELECT count(*) FROM im.messages
                     WHERE created_at >= CURRENT_TIMESTAMP - interval '24 hours' AND created_at <= CURRENT_TIMESTAMP) AS message_count,
                    (SELECT coalesce(sum(byte_count), 0)::bigint FROM im.resource_blob_placements WHERE state = 'active') AS resource_bytes,
                    count(*) AS call_attempts, count(connected_at) AS connected_calls
                FROM im.call_sessions
                WHERE created_at >= CURRENT_TIMESTAMP - interval '24 hours' AND created_at <= CURRENT_TIMESTAMP
                """).first(decoding: OverviewRow.self) else { throw AdminError.unavailable }
            return row
        }
    }

    public func devices(userID: UUID?, query: String, status: String?, after: String?, limit: Int) async throws -> AdminDevicePage {
        let cursor = after.flatMap(UUID.init(uuidString:))
        guard (1...AdminPresenceRequest.maximumDevices).contains(limit), query.utf8.count <= 128,
              after == nil || cursor != nil,
              status == nil || status == "active" || status == "expired" || status == "revoked"
        else { throw AdminError.invalidInput }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let handle = (text.hasPrefix("@") ? String(text.dropFirst()) : text).lowercased()
        let uuid = UUID(uuidString: text)
        // 设备 ID 全局唯一且不可复活。以它为游标，不因心跳刷新最近活跃时间而出现重复或漏项。
        let rows = try await database.transaction { db in
            guard let sql = db as? any SQLDatabase else { throw AdminError.unavailable }
            try await sql.raw("SET LOCAL statement_timeout = '2000ms'").run()
            return try await sql.raw("""
                SELECT * FROM (
                    SELECT d.user_id, d.device_id, coalesce(p.public_handle, '') AS public_handle,
                           d.display_name, d.platform, d.client_version, d.created_at, d.last_active_at,
                           d.session_expires_at, d.revoked_at, encode(timestamptz_send(d.created_at), 'hex') AS session_version,
                           CASE WHEN d.revoked_at IS NOT NULL THEN 'revoked'
                                WHEN d.session_expires_at <= CURRENT_TIMESTAMP THEN 'expired' ELSE 'active' END AS status
                    FROM im.auth_devices d LEFT JOIN im.public_user_profiles p USING (user_id)
                    WHERE (\(bind: userID)::uuid IS NULL OR d.user_id = \(bind: userID)::uuid)
                      AND (\(bind: cursor)::uuid IS NULL OR d.device_id > \(bind: cursor)::uuid)
                      AND (\(bind: text) = '' OR d.device_id = \(bind: uuid)::uuid OR d.user_id = \(bind: uuid)::uuid
                           OR p.public_handle = \(bind: handle)
                           OR strpos(lower(d.display_name), lower(\(bind: text))) > 0)
                ) devices
                WHERE (\(bind: status)::text IS NULL OR status = \(bind: status)::text)
                ORDER BY device_id LIMIT \(bind: limit + 1)
                """).all(decoding: DeviceRow.self)
        }
        let page = rows.prefix(limit)
        guard !page.isEmpty else { return .init(items: [], next: nil) }
        // 先归还数据库连接，避免网关不可达时占住连接池。
        let live = try? await presence?(page.map(\.device_id))
        return .init(items: page.map { $0.device(online: live?.onlineDeviceIDs.contains($0.device_id)) },
                     next: rows.count > limit ? page.last?.device_id.uuidString : nil)
    }

    /// 锁住管理操作和账号，匹配设备绑定快照后复用账号服务的吊销事务。即使 HTTP 响应丢失，
    /// 同一操作重试也返回已提交回执，不会再次选择或吊销设备。
    public func revokeDevice(userID: UUID, deviceID: UUID, sessionVersion: String, operationID: UUID,
                             principal: String) async throws -> String {
        let result = try await database.transaction { db -> String in
            guard let sql = db as? any SQLDatabase else { throw AdminError.unavailable }
            struct Outcome: Decodable { let outcome: String }
            guard let operation = try await sql.raw("""
                SELECT outcome FROM im_admin.audit
                WHERE operation_id = \(bind: operationID) AND principal = \(bind: principal)
                  AND action = 'device_revoke' AND target_user_id = \(bind: userID)
                  AND device_id = \(bind: deviceID) AND session_version = \(bind: sessionVersion)
                FOR UPDATE
                """).first(decoding: Outcome.self) else { throw AdminError.conflict }
            if operation.outcome != "pending" { return operation.outcome }

            try await PostgresDeviceSessionService.lockAccountState(sql, userID: userID)
            let current = try await sql.raw("""
                SELECT CASE WHEN encode(timestamptz_send(created_at), 'hex') <> \(bind: sessionVersion) THEN 'stale'
                            WHEN revoked_at IS NOT NULL THEN 'already_revoked'
                            WHEN session_expires_at <= clock_timestamp() THEN 'stale'
                            ELSE 'revoked' END AS outcome
                FROM im.auth_devices
                WHERE user_id = \(bind: userID) AND device_id = \(bind: deviceID) FOR UPDATE
                """).first(decoding: Outcome.self)
            let outcome = current?.outcome ?? "stale"
            if outcome == "revoked" {
                try await PostgresDeviceSessionService.revokeSession(sql, userID: userID, deviceID: deviceID, at: Date())
            }
            guard try await sql.raw("""
                UPDATE im_admin.audit SET outcome = \(bind: outcome), completed_at = clock_timestamp()
                WHERE operation_id = \(bind: operationID) AND outcome = 'pending' RETURNING outcome
                """).first() != nil else { throw AdminError.conflict }
            return outcome
        }
        if result == "revoked" {
            SessionRevocationFloorCache.recordDeviceRevoked(deviceID: deviceID)
            cached = nil
            inFlight = nil
        }
        return result
    }
}

private struct OverviewRow: Decodable, Sendable {
    let sampled_at: Date
    let registered_users: Int64
    let active_devices: Int64
    let message_count: Int64
    let resource_bytes: Int64
    let call_attempts: Int64
    let connected_calls: Int64
}

private struct DeviceRow: Decodable, Sendable {
    let user_id: UUID
    let device_id: UUID
    let public_handle: String
    let display_name: String
    let platform: String
    let client_version: String?
    let created_at: Date
    let last_active_at: Date
    let session_expires_at: Date
    let revoked_at: Date?
    let status: String
    let session_version: String

    func device(online: Bool?) -> AdminDevice {
        .init(userID: user_id, deviceID: device_id, publicHandle: public_handle, displayName: display_name,
              platform: platform, clientVersion: client_version, createdAt: created_at, lastActiveAt: last_active_at,
              sessionExpiresAt: session_expires_at, revokedAt: revoked_at, status: status, online: online,
              sessionVersion: session_version)
    }
}
