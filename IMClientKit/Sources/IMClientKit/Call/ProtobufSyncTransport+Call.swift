import Foundation
import IMCore
import IMRealtimeProtocol

extension ProtobufSyncTransport: CallSignalingTransport {
    public func createCall(roomID: RoomID, clientCallID: ClientCallID, kind: CallKind) async throws -> ClientCallCreateResult {
        var req = IMCallCreate()
        req.clientCallID = try clientCallID.requireWireBytes()
        req.roomID = try roomID.requireWireBytes()
        req.kind = CallWireCodec.encode(kind: kind)
        var envelope = IMEnvelope()
        envelope.callCreate = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
        guard case .callCreated(let wire)? = response.body else {
            throw RealtimeTransportError.unexpectedResponse
        }
        return ClientCallCreateResult(
            callID: try CallID(wireBytes: wire.callID),
            roomID: try RoomID(wireBytes: wire.roomID),
            topology: try CallWireCodec.decode(topology: wire.topology),
            kind: try CallWireCodec.decode(kind: wire.kind),
            state: try CallWireCodec.decode(state: wire.state),
            ringDeadlineUnixMilliseconds: wire.ringDeadlineMs,
            mergedFromGlare: wire.mergedFromGlare,
            mediaGrant: wire.hasMediaGrant ? try CallWireCodec.decode(mediaGrant: wire.mediaGrant) : nil,
            peerUserID: try UserID(wireBytes: wire.peerUserID)
        )
    }

    public func acceptCall(callID: CallID) async throws -> ClientCallAcceptResult? {
        var req = IMCallAccept()
        req.callID = try callID.requireWireBytes()
        var envelope = IMEnvelope()
        envelope.callAccept = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
        switch response.body {
        case .callAccepted(let wire)?:
            guard wire.hasMediaGrant else { throw RealtimeTransportError.unexpectedResponse }
            return ClientCallAcceptResult(
                callID: try CallID(wireBytes: wire.callID),
                roomID: try RoomID(wireBytes: wire.roomID),
                kind: try CallWireCodec.decode(kind: wire.kind),
                acceptedByUserID: try UserID(wireBytes: wire.acceptedByUserID),
                acceptedDeviceID: try DeviceID(wireBytes: wire.acceptedDeviceID),
                mediaGrant: try CallWireCodec.decode(mediaGrant: wire.mediaGrant)
            )
        case .acknowledged?:
            return nil
        default:
            throw RealtimeTransportError.unexpectedResponse
        }
    }

    public func rejectCall(callID: CallID) async throws {
        var req = IMCallReject()
        req.callID = try callID.requireWireBytes()
        var envelope = IMEnvelope()
        envelope.callReject = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
    }

    public func cancelCall(callID: CallID) async throws {
        var req = IMCallCancel()
        req.callID = try callID.requireWireBytes()
        var envelope = IMEnvelope()
        envelope.callCancel = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
    }

    public func hangupCall(callID: CallID) async throws {
        var req = IMCallHangup()
        req.callID = try callID.requireWireBytes()
        var envelope = IMEnvelope()
        envelope.callHangup = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
    }

    public func requestCallMediaUpgrade(callID: CallID, targetKind: CallKind) async throws {
        var req = IMCallMediaUpgradeRequest()
        req.callID = try callID.requireWireBytes()
        req.targetKind = CallWireCodec.encode(kind: targetKind)
        var envelope = IMEnvelope()
        envelope.callMediaUpgradeRequest = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
    }

    public func respondCallMediaUpgrade(callID: CallID, accepted: Bool) async throws {
        var req = IMCallMediaUpgradeRespond()
        req.callID = try callID.requireWireBytes()
        req.accepted = accepted
        var envelope = IMEnvelope()
        envelope.callMediaUpgradeRespond = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
    }

    public func downgradeCallMedia(callID: CallID, targetKind: CallKind) async throws {
        var req = IMCallMediaDowngrade()
        req.callID = try callID.requireWireBytes()
        req.targetKind = CallWireCodec.encode(kind: targetKind)
        var envelope = IMEnvelope()
        envelope.callMediaDowngrade = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
    }

    public func renewCallMediaGrant(callID: CallID) async throws -> CallMediaGrant {
        var req = IMCallRenewMediaGrant()
        req.callID = try callID.requireWireBytes()
        var envelope = IMEnvelope()
        envelope.callRenewMediaGrant = req
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
        guard case .callMediaGrantRenewed(let wire)? = response.body, wire.hasMediaGrant else {
            throw RealtimeTransportError.unexpectedResponse
        }
        return try CallWireCodec.decode(mediaGrant: wire.mediaGrant)
    }

    public func syncActiveCall() async throws -> ClientCallActiveState {
        var envelope = IMEnvelope()
        envelope.callSyncActive = IMCallSyncActive()
        let response = try await requestEnvelope(envelope)
        try throwServerErrorIfPresent(response)
        guard case .callActiveState(let wire)? = response.body else {
            throw RealtimeTransportError.unexpectedResponse
        }
        return ClientCallActiveState(
            activeCall: wire.hasActiveCall ? try CallWireCodec.decode(snapshot: wire.activeCall) : nil,
            mediaGrant: wire.hasMediaGrant ? try CallWireCodec.decode(mediaGrant: wire.mediaGrant) : nil
        )
    }
}
