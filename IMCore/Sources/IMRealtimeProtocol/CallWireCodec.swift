import Foundation
import IMCore
import SwiftProtobuf

/// 音视频通话领域类型与 Protobuf 线格式的双向编码器。
public enum CallWireCodec {
    public static func encode(kind: CallKind) -> IMCallKind {
        switch kind {
        case .audio: .audio
        case .video: .video
        }
    }

    public static func decode(kind: IMCallKind) throws -> CallKind {
        switch kind {
        case .audio: .audio
        case .video: .video
        case .unspecified, .UNRECOGNIZED:
            throw RealtimeWireCodecError.invalidEnum
        }
    }

    public static func encode(topology: CallTopology) -> IMCallTopology {
        switch topology {
        case .direct: .direct
        case .group: .group
        }
    }

    public static func decode(topology: IMCallTopology) throws -> CallTopology {
        switch topology {
        case .direct: .direct
        case .group: .group
        case .unspecified, .UNRECOGNIZED:
            throw RealtimeWireCodecError.invalidEnum
        }
    }

    public static func encode(state: CallState) -> IMCallState {
        switch state {
        case .ringing: .ringing
        case .connecting: .connecting
        case .active: .active
        case .ended: .ended
        }
    }

    public static func decode(state: IMCallState) throws -> CallState {
        switch state {
        case .ringing: .ringing
        case .connecting: .connecting
        case .active: .active
        case .ended: .ended
        case .unspecified, .UNRECOGNIZED:
            throw RealtimeWireCodecError.invalidEnum
        }
    }

    public static func encode(endReason: CallEndReason) -> IMCallEndReason {
        switch endReason {
        case .completed: .completed
        case .cancelled: .cancelled
        case .rejected: .rejected
        case .missed: .missed
        case .busy: .busy
        case .failed: .failed
        case .answeredElsewhere: .answeredElsewhere
        }
    }

    public static func decode(endReason: IMCallEndReason) throws -> CallEndReason {
        switch endReason {
        case .completed: .completed
        case .cancelled: .cancelled
        case .rejected: .rejected
        case .missed: .missed
        case .busy: .busy
        case .failed: .failed
        case .answeredElsewhere: .answeredElsewhere
        case .unspecified, .UNRECOGNIZED:
            throw RealtimeWireCodecError.invalidEnum
        }
    }

    public static func encode(role: CallParticipantRole) -> IMCallParticipantRole {
        switch role {
        case .caller: .caller
        case .callee: .callee
        case .member: .member
        }
    }

    public static func decode(role: IMCallParticipantRole) throws -> CallParticipantRole {
        switch role {
        case .caller: .caller
        case .callee: .callee
        case .member: .member
        case .unspecified, .UNRECOGNIZED:
            throw RealtimeWireCodecError.invalidEnum
        }
    }

    public static func encode(participantState: CallParticipantState) -> IMCallParticipantState {
        switch participantState {
        case .invited: .invited
        case .accepted: .accepted
        case .joined: .joined
        case .left: .left
        case .rejected: .rejected
        }
    }

    public static func decode(participantState: IMCallParticipantState) throws -> CallParticipantState {
        switch participantState {
        case .invited: .invited
        case .accepted: .accepted
        case .joined: .joined
        case .left: .left
        case .rejected: .rejected
        case .unspecified, .UNRECOGNIZED:
            throw RealtimeWireCodecError.invalidEnum
        }
    }

    public static func encode(iceServer: CallIceServer) -> IMCallIceServer {
        var wire = IMCallIceServer()
        wire.urls = iceServer.urls
        wire.username = iceServer.username
        wire.credential = iceServer.credential
        return wire
    }

    public static func decode(iceServer: IMCallIceServer) -> CallIceServer {
        CallIceServer(urls: iceServer.urls, username: iceServer.username, credential: iceServer.credential)
    }

    public static func encode(mediaGrant: CallMediaGrant) -> IMCallMediaGrant {
        var wire = IMCallMediaGrant()
        wire.signalingURL = mediaGrant.signalingURL
        wire.accessToken = mediaGrant.accessToken
        wire.expiresAtMs = mediaGrant.expiresAtUnixMilliseconds
        wire.iceServers = mediaGrant.iceServers.map(encode(iceServer:))
        return wire
    }

    public static func decode(mediaGrant: IMCallMediaGrant) throws -> CallMediaGrant {
        guard !mediaGrant.signalingURL.isEmpty,
              !mediaGrant.accessToken.isEmpty,
              mediaGrant.expiresAtMs > 0
        else {
            throw RealtimeWireCodecError.invalidPayload
        }
        return CallMediaGrant(
            signalingURL: mediaGrant.signalingURL,
            accessToken: mediaGrant.accessToken,
            expiresAtUnixMilliseconds: mediaGrant.expiresAtMs,
            iceServers: mediaGrant.iceServers.map(decode(iceServer:))
        )
    }

    public static func encode(callRecord: CallRecord) throws -> IMCallRecord {
        var wire = IMCallRecord()
        wire.callID = try callRecord.callID.requireWireBytes()
        wire.initialKind = encode(kind: callRecord.initialKind)
        wire.finalKind = encode(kind: callRecord.finalKind)
        wire.endReason = encode(endReason: callRecord.endReason)
        wire.durationMs = callRecord.durationMilliseconds
        wire.callerUserID = try callRecord.callerUserID.requireWireBytes()
        return wire
    }

    public static func decode(callRecord wire: IMCallRecord) throws -> CallRecord {
        CallRecord(
            callID: try CallID(wireBytes: wire.callID),
            initialKind: try decode(kind: wire.initialKind),
            finalKind: try decode(kind: wire.finalKind),
            endReason: try decode(endReason: wire.endReason),
            durationMilliseconds: wire.durationMs,
            callerUserID: try UserID(wireBytes: wire.callerUserID)
        )
    }

    public static func encode(participant: CallParticipantSnapshot) throws -> IMCallParticipantSnapshot {
        var wire = IMCallParticipantSnapshot()
        wire.userID = try participant.userID.requireWireBytes()
        wire.role = encode(role: participant.role)
        wire.state = encode(participantState: participant.state)
        if let activeDeviceID = participant.activeDeviceID {
            wire.activeDeviceID = try activeDeviceID.requireWireBytes()
        }
        return wire
    }

    public static func decode(participant wire: IMCallParticipantSnapshot) throws -> CallParticipantSnapshot {
        CallParticipantSnapshot(
            userID: try UserID(wireBytes: wire.userID),
            role: try decode(role: wire.role),
            state: try decode(participantState: wire.state),
            activeDeviceID: wire.hasActiveDeviceID ? try DeviceID(wireBytes: wire.activeDeviceID) : nil
        )
    }

    public static func encode(snapshot: CallSessionSnapshot) throws -> IMCallSessionSnapshot {
        var wire = IMCallSessionSnapshot()
        wire.callID = try snapshot.callID.requireWireBytes()
        wire.roomID = try snapshot.roomID.requireWireBytes()
        wire.topology = encode(topology: snapshot.topology)
        wire.callerUserID = try snapshot.callerUserID.requireWireBytes()
        wire.initialKind = encode(kind: snapshot.initialKind)
        wire.currentKind = encode(kind: snapshot.currentKind)
        wire.state = encode(state: snapshot.state)
        wire.ringDeadlineMs = snapshot.ringDeadlineUnixMilliseconds
        if let connectedAtMs = snapshot.connectedAtUnixMilliseconds {
            wire.connectedAtMs = connectedAtMs
        }
        wire.participants = try snapshot.participants.map(encode(participant:))
        return wire
    }

    public static func decode(snapshot wire: IMCallSessionSnapshot) throws -> CallSessionSnapshot {
        CallSessionSnapshot(
            callID: try CallID(wireBytes: wire.callID),
            roomID: try RoomID(wireBytes: wire.roomID),
            topology: try decode(topology: wire.topology),
            callerUserID: try UserID(wireBytes: wire.callerUserID),
            initialKind: try decode(kind: wire.initialKind),
            currentKind: try decode(kind: wire.currentKind),
            state: try decode(state: wire.state),
            ringDeadlineUnixMilliseconds: wire.ringDeadlineMs,
            connectedAtUnixMilliseconds: wire.hasConnectedAtMs ? wire.connectedAtMs : nil,
            participants: try wire.participants.map(decode(participant:))
        )
    }
}
