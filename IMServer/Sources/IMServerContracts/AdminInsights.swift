import Foundation

/// 单个快照中的消息和呼叫按采集时刻向前滚动 24 小时。在线人数为网关采样值，缺失时不可推断为零。
public struct AdminOverview: Codable, Sendable, Equatable {
    public let sampledAt: Date
    public let registeredUsers: Int64
    public let onlineUsers: Int?
    public let activeDevices: Int64
    public let messageCount: Int64
    public let resourceBytes: Int64
    public let callAttempts: Int64
    public let connectedCalls: Int64

    public init(sampledAt: Date, registeredUsers: Int64, onlineUsers: Int?, activeDevices: Int64,
                messageCount: Int64, resourceBytes: Int64, callAttempts: Int64, connectedCalls: Int64) {
        self.sampledAt = sampledAt
        self.registeredUsers = registeredUsers
        self.onlineUsers = onlineUsers
        self.activeDevices = activeDevices
        self.messageCount = messageCount
        self.resourceBytes = resourceBytes
        self.callAttempts = callAttempts
        self.connectedCalls = connectedCalls
    }
}

/// 设备会话的数据库状态和网关在线标记相互独立。只传送展示字段，绝不传送令牌或凭据摘要。
public struct AdminDevice: Codable, Sendable, Equatable {
    public let userID: UUID
    public let deviceID: UUID
    public let publicHandle: String
    public let displayName: String
    public let platform: String
    public let clientVersion: String?
    public let createdAt: Date
    public let lastActiveAt: Date
    public let sessionExpiresAt: Date
    public let revokedAt: Date?
    public let status: String
    public let online: Bool?
    public let sessionVersion: String

    public init(userID: UUID, deviceID: UUID, publicHandle: String, displayName: String, platform: String,
                clientVersion: String?, createdAt: Date, lastActiveAt: Date, sessionExpiresAt: Date,
                revokedAt: Date?, status: String, online: Bool?, sessionVersion: String) {
        self.userID = userID
        self.deviceID = deviceID
        self.publicHandle = publicHandle
        self.displayName = displayName
        self.platform = platform
        self.clientVersion = clientVersion
        self.createdAt = createdAt
        self.lastActiveAt = lastActiveAt
        self.sessionExpiresAt = sessionExpiresAt
        self.revokedAt = revokedAt
        self.status = status
        self.online = online
        self.sessionVersion = sessionVersion
    }
}

public struct AdminDevicePage: Codable, Sendable, Equatable {
    public let items: [AdminDevice]
    public let next: String?
    public init(items: [AdminDevice], next: String?) {
        self.items = items
        self.next = next
    }
}

public protocol AdminInsights: Sendable {
    func overview() async throws -> AdminOverview
    func devices(userID: UUID?, query: String, status: String?, after: String?, limit: Int) async throws -> AdminDevicePage
    func revokeDevice(userID: UUID, deviceID: UUID, sessionVersion: String, operationID: UUID, principal: String) async throws -> String
}

/// 仅供同一网络命名空间中的管理进程对单个网关做有界读取，不向浏览器开放。
package struct AdminPresenceRequest: Codable, Sendable {
    package static let maximumDevices = 50
    package let deviceIDs: [UUID]
    package init(deviceIDs: [UUID]) { self.deviceIDs = deviceIDs }
}

package struct AdminPresenceSnapshot: Codable, Sendable {
    package let userCount: Int
    package let onlineDeviceIDs: Set<UUID>
    package init(userCount: Int, onlineDeviceIDs: Set<UUID>) {
        self.userCount = userCount
        self.onlineDeviceIDs = onlineDeviceIDs
    }
}

package typealias AdminPresenceReader = @Sendable ([UUID]) async throws -> AdminPresenceSnapshot
