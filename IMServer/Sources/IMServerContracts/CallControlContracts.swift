import Foundation
import IMCore

/// 通话控制面业务错误。
public enum CallControlError: Error, Equatable, Sendable {
    case permissionDenied
    case busy
    case callNotFound
    case invalidState
    case notParticipant
    case mediaProviderUnavailable
    case upgradeNotPending
    case upgradeExpired
    case invalidRequest
}

/// 由服务端主动下发给在线设备（`request_id = 0`）的通话实时信令事件。
public enum CallSignalPushBody: Equatable, Sendable {
    case incoming(
        callID: CallID,
        roomID: RoomID,
        topology: CallTopology,
        callerUserID: UserID,
        kind: CallKind,
        ringDeadlineUnixMilliseconds: Int64,
        serverCreatedAtUnixMilliseconds: Int64
    )
    case accepted(
        callID: CallID,
        roomID: RoomID,
        kind: CallKind,
        acceptedByUserID: UserID,
        acceptedDeviceID: DeviceID,
        mediaGrant: CallMediaGrant
    )
    case ended(
        callID: CallID,
        roomID: RoomID,
        reason: CallEndReason,
        durationMilliseconds: UInt64,
        endedByUserID: UserID?,
        endedAtUnixMilliseconds: Int64
    )
    case dismissed(
        callID: CallID,
        roomID: RoomID,
        reason: CallEndReason,
        handledByDeviceID: DeviceID?
    )
    case mediaUpgradeRequested(
        callID: CallID,
        requesterUserID: UserID,
        targetKind: CallKind,
        expiresAtUnixMilliseconds: Int64
    )
    case mediaUpgradeResponded(
        callID: CallID,
        responderUserID: UserID,
        accepted: Bool,
        currentKind: CallKind
    )
    case mediaDowngraded(
        callID: CallID,
        actorUserID: UserID,
        currentKind: CallKind
    )
}

/// 带定向设备路由语义的服务端通话信令投递指令。
public struct CallSignalPushDirective: Equatable, Sendable {
    public let targetUserID: UserID
    public let targetDeviceID: DeviceID?
    public let excludedDeviceID: DeviceID?
    public let body: CallSignalPushBody

    public init(
        targetUserID: UserID,
        targetDeviceID: DeviceID? = nil,
        excludedDeviceID: DeviceID? = nil,
        body: CallSignalPushBody
    ) {
        self.targetUserID = targetUserID
        self.targetDeviceID = targetDeviceID
        self.excludedDeviceID = excludedDeviceID
        self.body = body
    }
}

/// `CallCreate` 响应结果（含普通振铃与同秒互拨 Glare 合并两种路径）。
public struct CallCreateOutcome: Equatable, Sendable {
    public let callID: CallID
    public let roomID: RoomID
    public let topology: CallTopology
    public let kind: CallKind
    public let state: CallState
    public let ringDeadlineUnixMilliseconds: Int64
    public let mergedFromGlare: Bool
    public let mediaGrant: CallMediaGrant?
    public let peerUserID: UserID

    public init(
        callID: CallID,
        roomID: RoomID,
        topology: CallTopology,
        kind: CallKind,
        state: CallState,
        ringDeadlineUnixMilliseconds: Int64,
        mergedFromGlare: Bool,
        mediaGrant: CallMediaGrant?,
        peerUserID: UserID
    ) {
        self.callID = callID
        self.roomID = roomID
        self.topology = topology
        self.kind = kind
        self.state = state
        self.ringDeadlineUnixMilliseconds = ringDeadlineUnixMilliseconds
        self.mergedFromGlare = mergedFromGlare
        self.mediaGrant = mediaGrant
        self.peerUserID = peerUserID
    }
}

/// `CallAccept` 响应结果。
public struct CallAcceptOutcome: Equatable, Sendable {
    public let callID: CallID
    public let roomID: RoomID
    public let kind: CallKind
    public let acceptedByUserID: UserID
    public let acceptedDeviceID: DeviceID
    public let mediaGrant: CallMediaGrant

    public init(
        callID: CallID,
        roomID: RoomID,
        kind: CallKind,
        acceptedByUserID: UserID,
        acceptedDeviceID: DeviceID,
        mediaGrant: CallMediaGrant
    ) {
        self.callID = callID
        self.roomID = roomID
        self.kind = kind
        self.acceptedByUserID = acceptedByUserID
        self.acceptedDeviceID = acceptedDeviceID
        self.mediaGrant = mediaGrant
    }
}

/// `CallSyncActive` 响应结果。
public struct CallActiveStateOutcome: Equatable, Sendable {
    public let activeCall: CallSessionSnapshot?
    public let mediaGrant: CallMediaGrant?

    public init(activeCall: CallSessionSnapshot?, mediaGrant: CallMediaGrant?) {
        self.activeCall = activeCall
        self.mediaGrant = mediaGrant
    }
}

/// 存储层返回的通话记录与参与者集合。
public struct StoredCallSession: Equatable, Sendable {
    public let callID: CallID
    public let clientCallID: ClientCallID
    public let roomID: RoomID
    public let topology: CallTopology
    public let callerUserID: UserID
    public let callerDeviceID: DeviceID
    public let initialKind: CallKind
    public let currentKind: CallKind
    public let state: CallState
    public let endReason: CallEndReason?
    public let livekitRoomName: String
    public let ringDeadlineAt: Date
    public let answeredAt: Date?
    public let connectedAt: Date?
    public let endedAt: Date?
    public let pendingUpgradeRequesterUserID: UserID?
    public let pendingUpgradeTargetKind: CallKind?
    public let pendingUpgradeExpiresAt: Date?
    public let recordMessageID: MessageID?
    public let createdAt: Date
    public let participants: [CallParticipantSnapshot]

    public init(
        callID: CallID,
        clientCallID: ClientCallID,
        roomID: RoomID,
        topology: CallTopology,
        callerUserID: UserID,
        callerDeviceID: DeviceID,
        initialKind: CallKind,
        currentKind: CallKind,
        state: CallState,
        endReason: CallEndReason?,
        livekitRoomName: String,
        ringDeadlineAt: Date,
        answeredAt: Date?,
        connectedAt: Date?,
        endedAt: Date?,
        pendingUpgradeRequesterUserID: UserID? = nil,
        pendingUpgradeTargetKind: CallKind? = nil,
        pendingUpgradeExpiresAt: Date? = nil,
        recordMessageID: MessageID? = nil,
        createdAt: Date,
        participants: [CallParticipantSnapshot]
    ) {
        self.callID = callID
        self.clientCallID = clientCallID
        self.roomID = roomID
        self.topology = topology
        self.callerUserID = callerUserID
        self.callerDeviceID = callerDeviceID
        self.initialKind = initialKind
        self.currentKind = currentKind
        self.state = state
        self.endReason = endReason
        self.livekitRoomName = livekitRoomName
        self.ringDeadlineAt = ringDeadlineAt
        self.answeredAt = answeredAt
        self.connectedAt = connectedAt
        self.endedAt = endedAt
        self.pendingUpgradeRequesterUserID = pendingUpgradeRequesterUserID
        self.pendingUpgradeTargetKind = pendingUpgradeTargetKind
        self.pendingUpgradeExpiresAt = pendingUpgradeExpiresAt
        self.recordMessageID = recordMessageID
        self.createdAt = createdAt
        self.participants = participants
    }

    public var durationMilliseconds: UInt64 {
        guard let connectedAt, let endedAt, endedAt > connectedAt else { return 0 }
        return UInt64(max(0, Int64((endedAt.timeIntervalSince(connectedAt) * 1_000).rounded())))
    }

    public func peerUserID(for userID: UserID) -> UserID? {
        participants.first(where: { $0.userID != userID })?.userID
    }

    public func toSnapshot() -> CallSessionSnapshot {
        CallSessionSnapshot(
            callID: callID,
            roomID: roomID,
            topology: topology,
            callerUserID: callerUserID,
            initialKind: initialKind,
            currentKind: currentKind,
            state: state,
            ringDeadlineUnixMilliseconds: Int64((ringDeadlineAt.timeIntervalSince1970 * 1_000).rounded()),
            connectedAtUnixMilliseconds: connectedAt.map { Int64(($0.timeIntervalSince1970 * 1_000).rounded()) },
            participants: participants
        )
    }

    public func makeCallRecord(reason: CallEndReason) -> CallRecord {
        CallRecord(
            callID: callID,
            initialKind: initialKind,
            finalKind: currentKind,
            endReason: reason,
            durationMilliseconds: durationMilliseconds,
            callerUserID: callerUserID
        )
    }
}

/// 事务化创建 / Glare 合并结果。
public enum CallCreateStoreResult: Equatable, Sendable {
    /// 正常新建振铃通话（或同 client_call_id 幂等重放）。
    case created(session: StoredCallSession, peerUserID: UserID, isReplay: Bool)
    /// 检测到同房间对方正在呼叫（Glare 冲突），已按 caller_user_id 字典序较小一方的 call_id 自动合并并置为 connecting。
    case mergedFromGlare(
        winningSession: StoredCallSession,
        originalCallerUserID: UserID,
        originalCallerDeviceID: DeviceID,
        joiningUserID: UserID,
        joiningDeviceID: DeviceID
    )
}

/// 事务化接听 CAS 结果。
public enum CallAcceptStoreResult: Equatable, Sendable {
    case accepted(session: StoredCallSession, callerUserID: UserID, callerDeviceID: DeviceID)
    /// 同账号另一设备已先一步接听，调用端应静默停振。
    case alreadyAnsweredElsewhere(callID: CallID, roomID: RoomID, handledByDeviceID: DeviceID?)
}

/// 事务化终态结算结果（严格保证 `shouldPersistCallRecord` 对同一 callID 仅返回一次 true）。
public struct CallFinalizeStoreResult: Equatable, Sendable {
    public let session: StoredCallSession
    public let transitionedToEnded: Bool
    public let shouldPersistCallRecord: Bool
    public let endReason: CallEndReason

    public init(
        session: StoredCallSession,
        transitionedToEnded: Bool,
        shouldPersistCallRecord: Bool,
        endReason: CallEndReason
    ) {
        self.session = session
        self.transitionedToEnded = transitionedToEnded
        self.shouldPersistCallRecord = shouldPersistCallRecord
        self.endReason = endReason
    }
}

/// LiveKit Webhook 已验签事件。
public struct LiveKitWebhookEvent: Equatable, Sendable {
    public enum EventKind: String, Equatable, Sendable {
        case participantJoined = "participant_joined"
        case participantLeft = "participant_left"
        case roomFinished = "room_finished"
        case other
    }

    public let kind: EventKind
    public let roomName: String
    public let participantIdentity: String?
    public let createdAtUnixSeconds: Int64?

    public init(kind: EventKind, roomName: String, participantIdentity: String?, createdAtUnixSeconds: Int64?) {
        self.kind = kind
        self.roomName = roomName
        self.participantIdentity = participantIdentity
        self.createdAtUnixSeconds = createdAtUnixSeconds
    }
}

/// LiveKit 等 SFU 媒体面提供方抽象，便于未来平滑替换引擎与单测替身。
public protocol CallMediaProvider: Sendable {
    func issueGrant(
        callID: CallID,
        roomName: String,
        userID: UserID,
        deviceID: DeviceID,
        ttlSeconds: Int64,
        now: Date
    ) throws -> CallMediaGrant
    func ensureRoomExists(roomName: String, emptyTimeoutSeconds: Int, departureTimeoutSeconds: Int) async throws
    func deleteRoom(roomName: String) async throws
    func removeParticipant(roomName: String, identity: String) async throws
    func roomExists(roomName: String) async throws -> Bool
    func activeParticipantCount(roomName: String) async throws -> Int
    func verifyAndDecodeWebhook(authorizationHeader: String, body: Data, now: Date) throws -> LiveKitWebhookEvent
}

public extension CallMediaProvider {
    func activeParticipantCount(roomName: String) async throws -> Int { 0 }
}

/// 通话持久化与原子状态机存储协议。
public protocol CallSessionStore: Sendable {
    /// 校验单聊通话权限（互为好友、双方未拉黑、账户与设备均正常），返回对端 userID。
    func validateDirectCallEligibility(roomID: RoomID, callerUserID: UserID, callerDeviceID: DeviceID, now: Date) async throws -> UserID
    /// 创建新呼叫，或在检测到同房间反向振铃时执行确定性 Glare 合并。
    func createOrMergeDirectCall(
        callID: CallID,
        clientCallID: ClientCallID,
        roomID: RoomID,
        callerUserID: UserID,
        callerDeviceID: DeviceID,
        calleeUserID: UserID,
        kind: CallKind,
        ringDeadlineAt: Date,
        now: Date
    ) async throws -> CallCreateStoreResult
    /// 被叫多端 CAS 接听。
    func acceptCall(
        callID: CallID,
        calleeUserID: UserID,
        calleeDeviceID: DeviceID,
        connectDeadlineAt: Date,
        now: Date
    ) async throws -> CallAcceptStoreResult
    /// 被叫拒接。
    func rejectCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult
    /// 主叫取消。
    func cancelCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult
    /// 任一方挂断。
    func hangupCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult
    /// LiveKit `participant_joined` 回调更新参与者入房状态；双方均入房时转入 `active`。
    func markParticipantJoined(livekitRoomName: String, userID: UserID, deviceID: DeviceID?, now: Date) async throws -> StoredCallSession?
    /// LiveKit `participant_left` 回调；1v1 对端离房或全部离开时结算。
    func markParticipantLeft(livekitRoomName: String, userID: UserID, now: Date) async throws -> CallFinalizeStoreResult?
    /// LiveKit `room_finished` 兜底结算。
    func finalizeRoomFinished(livekitRoomName: String, now: Date) async throws -> CallFinalizeStoreResult?
    /// 发起语音 → 视频升级申请（15s 有效）。
    func requestMediaUpgrade(callID: CallID, requesterUserID: UserID, targetKind: CallKind, expiresAt: Date, now: Date) async throws -> StoredCallSession
    /// 响应语音 → 视频升级申请。
    func respondMediaUpgrade(callID: CallID, responderUserID: UserID, accepted: Bool, now: Date) async throws -> (session: StoredCallSession, accepted: Bool)
    /// 视频 → 语音降级（单向立即生效）。
    func downgradeMedia(callID: CallID, actorUserID: UserID, targetKind: CallKind, now: Date) async throws -> StoredCallSession
    /// 断线重连续票读取校验。
    func loadCallForGrantRenew(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID, now: Date) async throws -> StoredCallSession
    /// 查询当前用户的活跃通话（用于重连恢复/冷启动对账）。
    func loadActiveCall(for userID: UserID, now: Date) async throws -> StoredCallSession?
    /// 读取已过建连截止时间、仍停留在 `connecting` 的会话（供巡检前向 LiveKit 兜底核对在线人数）。
    func loadExpiredConnectingCalls(now: Date, limit: Int) async throws -> [StoredCallSession]
    /// 当 LiveKit Webhook 延迟或未送达、但房间内双方均已在线时，将 `connecting` 会话原子推进为 `active`。
    func promoteConnectingCallToActive(callID: CallID, now: Date) async throws -> StoredCallSession?
    /// 超时巡检：收敛 `ringing` 超时（missed）与 `connecting` 超时（failed）。
    func reapExpiredCalls(now: Date, limit: Int) async throws -> [CallFinalizeStoreResult]
    /// 权限失效巡检：收敛通话期间双方拉黑、解除好友或账号停用的活跃通话。
    func reapIneligibleActiveCalls(now: Date, limit: Int) async throws -> [CallFinalizeStoreResult]
    /// 读取已接通超过指定时长的活跃通话，供后台通过 LiveKit `ListRooms` 核对僵尸房间。
    func loadActiveCallsForMediaReconciliation(olderThan: Date, limit: Int) async throws -> [StoredCallSession]
    /// 原子认领通话记录落库权并回填 `record_message_id`（幂等锁）。
    func claimAndRecordMessageID(callID: CallID, messageID: MessageID) async throws -> Bool
}

public extension CallSessionStore {
    func loadExpiredConnectingCalls(now: Date, limit: Int) async throws -> [StoredCallSession] { [] }
    func promoteConnectingCallToActive(callID: CallID, now: Date) async throws -> StoredCallSession? { nil }
}

/// 在线设备通话信令分发器（覆盖本机连接 + 跨 Gateway 集群推送）。
public protocol CallSignalDispatcher: Sendable {
    func dispatch(_ directives: [CallSignalPushDirective]) async
}

/// 将终态 `CallRecord` 写入房间权威消息日志（幂等）。
public protocol CallRecordMessageWriter: Sendable {
    func persistCallRecord(roomID: RoomID, record: CallRecord, now: Date) async throws -> MessageID
}

/// iOS 离线来电双模式推送（PushKit VoIP + 国区 Time-Sensitive APNs 降级）与取消推送。
public protocol CallOfflinePushNotifier: Sendable {
    func notifyIncomingCall(
        callID: CallID,
        roomID: RoomID,
        callerUserID: UserID,
        calleeUserID: UserID,
        kind: CallKind,
        ringDeadlineAt: Date,
        now: Date
    ) async
    func notifyCallEnded(
        callID: CallID,
        roomID: RoomID,
        calleeUserID: UserID,
        reason: CallEndReason,
        now: Date
    ) async
}

/// 默认空实现，供未启用离线推送或单测环境使用。
public struct NoopCallOfflinePushNotifier: CallOfflinePushNotifier {
    public init() {}
    public func notifyIncomingCall(callID: CallID, roomID: RoomID, callerUserID: UserID, calleeUserID: UserID, kind: CallKind, ringDeadlineAt: Date, now: Date) async {}
    public func notifyCallEnded(callID: CallID, roomID: RoomID, calleeUserID: UserID, reason: CallEndReason, now: Date) async {}
}

/// 通话控制面用例接口，供 Gateway 命令处理器与 Webhook HTTP 路由共同调用。
public protocol CallControlHandling: Sendable {
    func createCall(roomID: RoomID, callerUserID: UserID, callerDeviceID: DeviceID, clientCallID: ClientCallID, kind: CallKind) async throws -> CallCreateOutcome
    func acceptCall(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws -> CallAcceptOutcome?
    func rejectCall(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws
    func cancelCall(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws
    func hangupCall(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws
    func requestMediaUpgrade(callID: CallID, actorUserID: UserID, targetKind: CallKind) async throws
    func respondMediaUpgrade(callID: CallID, actorUserID: UserID, accepted: Bool) async throws
    func downgradeMedia(callID: CallID, actorUserID: UserID, targetKind: CallKind) async throws
    func renewMediaGrant(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws -> CallMediaGrant
    func syncActiveCall(actorUserID: UserID, actorDeviceID: DeviceID) async throws -> CallActiveStateOutcome
    func handleLiveKitWebhook(authorizationHeader: String, body: Data) async throws
    func reapExpiredCalls(limit: Int) async throws -> Int
    func reconcileStaleActiveCalls(minAgeSeconds: Int64, limit: Int) async throws -> Int
}
