import Foundation
import IMCore

/// `CallCreate` 响应值。
public struct ClientCallCreateResult: Equatable, Sendable {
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

/// `CallAccept` 响应值。
public struct ClientCallAcceptResult: Equatable, Sendable {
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

/// `CallSyncActive` 响应值。
public struct ClientCallActiveState: Equatable, Sendable {
    public let activeCall: CallSessionSnapshot?
    public let mediaGrant: CallMediaGrant?

    public init(activeCall: CallSessionSnapshot?, mediaGrant: CallMediaGrant?) {
        self.activeCall = activeCall
        self.mediaGrant = mediaGrant
    }
}

/// 服务端主动下发（`request_id == 0`）的通话实时信令。
public enum ClientCallSignalPush: Equatable, Sendable {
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

/// 通话控制面客户端信令传输协议（由 `ProtobufSyncTransport` 实现，便于 `CallSessionCoordinator` 脱离网络单测）。
public protocol CallSignalingTransport: Sendable {
    func createCall(roomID: RoomID, clientCallID: ClientCallID, kind: CallKind) async throws -> ClientCallCreateResult
    func acceptCall(callID: CallID) async throws -> ClientCallAcceptResult?
    func rejectCall(callID: CallID) async throws
    func cancelCall(callID: CallID) async throws
    func hangupCall(callID: CallID) async throws
    func requestCallMediaUpgrade(callID: CallID, targetKind: CallKind) async throws
    func respondCallMediaUpgrade(callID: CallID, accepted: Bool) async throws
    func downgradeCallMedia(callID: CallID, targetKind: CallKind) async throws
    func renewCallMediaGrant(callID: CallID) async throws -> CallMediaGrant
    func syncActiveCall() async throws -> ClientCallActiveState
}
