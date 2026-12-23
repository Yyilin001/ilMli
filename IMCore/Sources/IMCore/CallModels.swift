import Foundation

/// 通话媒体类型。
public enum CallKind: Int16, Hashable, Codable, Sendable {
    case audio = 1
    case video = 2

    public var isVideo: Bool { self == .video }
}

/// 通话拓扑结构，预留群音视频通话扩展位。
public enum CallTopology: Int16, Hashable, Codable, Sendable {
    case direct = 1
    case group = 2
}

/// 通话控制面状态机主状态。
public enum CallState: Int16, Hashable, Codable, Sendable {
    case ringing = 1
    case connecting = 2
    case active = 3
    case ended = 4

    public var isTerminal: Bool { self == .ended }
}

/// 通话终态或多端停振原因。
public enum CallEndReason: Int16, Hashable, Codable, Sendable {
    case completed = 1
    case cancelled = 2
    case rejected = 3
    case missed = 4
    case busy = 5
    case failed = 6
    case answeredElsewhere = 7
}

/// 通话参与方角色。
public enum CallParticipantRole: Int16, Hashable, Codable, Sendable {
    case caller = 1
    case callee = 2
    case member = 3
}

/// 通话参与方状态。
public enum CallParticipantState: Int16, Hashable, Codable, Sendable {
    case invited = 1
    case accepted = 2
    case joined = 3
    case left = 4
    case rejected = 5

    public var isActive: Bool {
        switch self {
        case .invited, .accepted, .joined: true
        case .left, .rejected: false
        }
    }
}

/// 可选 ICE / TURN 服务器覆盖描述。
public struct CallIceServer: Hashable, Codable, Sendable {
    public let urls: [String]
    public let username: String
    public let credential: String

    public init(urls: [String], username: String = "", credential: String = "") {
        self.urls = urls
        self.username = username
        self.credential = credential
    }
}

/// 短期 LiveKit 媒体面授权票据，仅在接听/自动合并/续票时下发，绝不持久化到磁盘。
public struct CallMediaGrant: Hashable, Codable, Sendable {
    public let signalingURL: String
    public let accessToken: String
    public let expiresAtUnixMilliseconds: Int64
    public let iceServers: [CallIceServer]

    public init(
        signalingURL: String,
        accessToken: String,
        expiresAtUnixMilliseconds: Int64,
        iceServers: [CallIceServer] = []
    ) {
        self.signalingURL = signalingURL
        self.accessToken = accessToken
        self.expiresAtUnixMilliseconds = expiresAtUnixMilliseconds
        self.iceServers = iceServers
    }

    public var expiresAt: Date {
        Date(timeIntervalSince1970: TimeInterval(expiresAtUnixMilliseconds) / 1_000)
    }
}

/// 落库到聊天时间线的不可变结构化通话记录。
public struct CallRecord: Hashable, Codable, Sendable {
    public let callID: CallID
    public let initialKind: CallKind
    public let finalKind: CallKind
    public let endReason: CallEndReason
    public let durationMilliseconds: UInt64
    public let callerUserID: UserID

    public init(
        callID: CallID,
        initialKind: CallKind,
        finalKind: CallKind,
        endReason: CallEndReason,
        durationMilliseconds: UInt64,
        callerUserID: UserID
    ) {
        self.callID = callID
        self.initialKind = initialKind
        self.finalKind = finalKind
        self.endReason = endReason
        self.durationMilliseconds = durationMilliseconds
        self.callerUserID = callerUserID
    }

    /// 供会话列表最新可见摘要及不可变文本兜底字段使用的简短标签。
    public var summaryPreviewText: String {
        switch finalKind {
        case .audio: "[语音通话]"
        case .video: "[视频通话]"
        }
    }

    /// 面向当前用户的可读状态文案（供气泡与无障碍标签复用）。
    public func statusText(isOutgoing: Bool) -> String {
        switch endReason {
        case .completed:
            let totalSeconds = Int(durationMilliseconds / 1_000)
            let hours = totalSeconds / 3600
            let minutes = (totalSeconds % 3600) / 60
            let seconds = totalSeconds % 60
            if hours > 0 {
                return String(format: "通话时长 %02d:%02d:%02d", hours, minutes, seconds)
            }
            return String(format: "通话时长 %02d:%02d", minutes, seconds)
        case .cancelled:
            return isOutgoing ? "已取消" : "对方已取消"
        case .rejected:
            return isOutgoing ? "对方已拒绝" : "已拒绝"
        case .missed:
            return isOutgoing ? "对方无应答" : "未接来电"
        case .busy:
            return isOutgoing ? "对方忙线" : "忙线未接"
        case .failed:
            return "连接失败"
        case .answeredElsewhere:
            return "已在其他设备接听"
        }
    }
}

/// 参与方快照（支持 1v1 与后续群通话）。
public struct CallParticipantSnapshot: Hashable, Codable, Sendable {
    public let userID: UserID
    public let role: CallParticipantRole
    public let state: CallParticipantState
    public let activeDeviceID: DeviceID?

    public init(
        userID: UserID,
        role: CallParticipantRole,
        state: CallParticipantState,
        activeDeviceID: DeviceID? = nil
    ) {
        self.userID = userID
        self.role = role
        self.state = state
        self.activeDeviceID = activeDeviceID
    }
}

/// 断线重连 / 冷启动恢复时服务端返回的活跃通话权威快照。
public struct CallSessionSnapshot: Hashable, Codable, Sendable {
    public let callID: CallID
    public let roomID: RoomID
    public let topology: CallTopology
    public let callerUserID: UserID
    public let initialKind: CallKind
    public let currentKind: CallKind
    public let state: CallState
    public let ringDeadlineUnixMilliseconds: Int64
    public let connectedAtUnixMilliseconds: Int64?
    public let participants: [CallParticipantSnapshot]

    public init(
        callID: CallID,
        roomID: RoomID,
        topology: CallTopology,
        callerUserID: UserID,
        initialKind: CallKind,
        currentKind: CallKind,
        state: CallState,
        ringDeadlineUnixMilliseconds: Int64,
        connectedAtUnixMilliseconds: Int64? = nil,
        participants: [CallParticipantSnapshot]
    ) {
        self.callID = callID
        self.roomID = roomID
        self.topology = topology
        self.callerUserID = callerUserID
        self.initialKind = initialKind
        self.currentKind = currentKind
        self.state = state
        self.ringDeadlineUnixMilliseconds = ringDeadlineUnixMilliseconds
        self.connectedAtUnixMilliseconds = connectedAtUnixMilliseconds
        self.participants = participants
    }

    public func peerUserID(for viewerUserID: UserID) -> UserID? {
        participants.first(where: { $0.userID != viewerUserID })?.userID
    }
}

/// 共享的通话控制面超时常量。
public enum CallTimingPolicy {
    /// 主叫振铃超时：45 秒。
    public static let ringTimeoutMilliseconds: Int64 = 45_000
    /// 接听后媒体建连超时：20 秒。
    public static let connectTimeoutMilliseconds: Int64 = 20_000
    /// 语音升级视频确认弹窗超时：15 秒。
    public static let mediaUpgradeTimeoutMilliseconds: Int64 = 15_000
    /// 短期 LiveKit JWT 有效期：180 秒。
    public static let mediaGrantTTLSeconds: Int64 = 180
}
