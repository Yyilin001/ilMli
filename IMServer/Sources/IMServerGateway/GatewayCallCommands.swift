import Foundation
import IMActorContracts
import IMCore
import IMRealtimeProtocol
import IMServerApplication
import IMServerContracts
import SwiftProtobuf

/// 把已认证客户端发来的通话信令帧路由到 `CallControlHandling`。
struct GatewayCallCommands: Sendable {
    let callControl: (any CallControlHandling)?

    func handleCreate(_ request: IMCallCreate, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let roomID = try RoomID(wireBytes: request.roomID)
        let clientCallID = try ClientCallID(wireBytes: request.clientCallID)
        let kind = try CallWireCodec.decode(kind: request.kind)
        let outcome = try await callControl.createCall(
            roomID: roomID,
            callerUserID: identity.userID,
            callerDeviceID: identity.deviceID,
            clientCallID: clientCallID,
            kind: kind
        )
        var wire = IMCallCreated()
        wire.callID = try outcome.callID.requireWireBytes()
        wire.roomID = try outcome.roomID.requireWireBytes()
        wire.topology = CallWireCodec.encode(topology: outcome.topology)
        wire.kind = CallWireCodec.encode(kind: outcome.kind)
        wire.state = CallWireCodec.encode(state: outcome.state)
        wire.ringDeadlineMs = outcome.ringDeadlineUnixMilliseconds
        wire.mergedFromGlare = outcome.mergedFromGlare
        if let grant = outcome.mediaGrant {
            wire.mediaGrant = CallWireCodec.encode(mediaGrant: grant)
        }
        wire.peerUserID = try outcome.peerUserID.requireWireBytes()
        var response = IMEnvelope()
        response.callCreated = wire
        return response
    }

    func handleAccept(_ request: IMCallAccept, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        if let outcome = try await callControl.acceptCall(
            callID: callID,
            actorUserID: identity.userID,
            actorDeviceID: identity.deviceID
        ) {
            var wire = IMCallAccepted()
            wire.callID = try outcome.callID.requireWireBytes()
            wire.roomID = try outcome.roomID.requireWireBytes()
            wire.kind = CallWireCodec.encode(kind: outcome.kind)
            wire.acceptedByUserID = try outcome.acceptedByUserID.requireWireBytes()
            wire.acceptedDeviceID = try outcome.acceptedDeviceID.requireWireBytes()
            wire.mediaGrant = CallWireCodec.encode(mediaGrant: outcome.mediaGrant)
            var response = IMEnvelope()
            response.callAccepted = wire
            return response
        }
        // 同账号另一设备已先一步接听，返回 Acknowledged 并由服务端推送 CallDismissed 静默收起。
        return gatewaySuccessEnvelope()
    }

    func handleReject(_ request: IMCallReject, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        try await callControl.rejectCall(callID: callID, actorUserID: identity.userID, actorDeviceID: identity.deviceID)
        return gatewaySuccessEnvelope()
    }

    func handleCancel(_ request: IMCallCancel, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        try await callControl.cancelCall(callID: callID, actorUserID: identity.userID, actorDeviceID: identity.deviceID)
        return gatewaySuccessEnvelope()
    }

    func handleHangup(_ request: IMCallHangup, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        try await callControl.hangupCall(callID: callID, actorUserID: identity.userID, actorDeviceID: identity.deviceID)
        return gatewaySuccessEnvelope()
    }

    func handleMediaUpgradeRequest(_ request: IMCallMediaUpgradeRequest, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        let targetKind = try CallWireCodec.decode(kind: request.targetKind)
        try await callControl.requestMediaUpgrade(callID: callID, actorUserID: identity.userID, targetKind: targetKind)
        return gatewaySuccessEnvelope()
    }

    func handleMediaUpgradeRespond(_ request: IMCallMediaUpgradeRespond, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        try await callControl.respondMediaUpgrade(callID: callID, actorUserID: identity.userID, accepted: request.accepted)
        return gatewaySuccessEnvelope()
    }

    func handleMediaDowngrade(_ request: IMCallMediaDowngrade, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        let targetKind = try CallWireCodec.decode(kind: request.targetKind)
        try await callControl.downgradeMedia(callID: callID, actorUserID: identity.userID, targetKind: targetKind)
        return gatewaySuccessEnvelope()
    }

    func handleRenewMediaGrant(_ request: IMCallRenewMediaGrant, identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else { return gatewayErrorEnvelope(code: "CALL_UNAVAILABLE", retryable: false) }
        let callID = try CallID(wireBytes: request.callID)
        let grant = try await callControl.renewMediaGrant(
            callID: callID,
            actorUserID: identity.userID,
            actorDeviceID: identity.deviceID
        )
        var wire = IMCallMediaGrantRenewed()
        wire.callID = try callID.requireWireBytes()
        wire.mediaGrant = CallWireCodec.encode(mediaGrant: grant)
        var response = IMEnvelope()
        response.callMediaGrantRenewed = wire
        return response
    }

    func handleSyncActive(identity: AuthenticatedConnection) async throws -> IMEnvelope {
        guard let callControl else {
            var response = IMEnvelope()
            response.callActiveState = IMCallActiveState()
            return response
        }
        let outcome = try await callControl.syncActiveCall(actorUserID: identity.userID, actorDeviceID: identity.deviceID)
        var wire = IMCallActiveState()
        if let active = outcome.activeCall {
            wire.activeCall = try CallWireCodec.encode(snapshot: active)
        }
        if let grant = outcome.mediaGrant {
            wire.mediaGrant = CallWireCodec.encode(mediaGrant: grant)
        }
        var response = IMEnvelope()
        response.callActiveState = wire
        return response
    }
}

/// 将领域通话推送指令编码为集群/网关可透传的 `RealtimeCallSignal`（`request_id = 0`）。
public enum GatewayCallSignalEncoder {
    public static func encode(_ directive: CallSignalPushDirective) throws -> RealtimeCallSignal {
        var envelope = IMEnvelope()
        envelope.requestID = 0
        envelope.protocolVersion = IMProtocolVersion.current
        let command: FrameCommand

        switch directive.body {
        case .incoming(let callID, let roomID, let topology, let callerUserID, let kind, let ringDeadlineMs, let serverCreatedAtMs):
            var wire = IMCallIncoming()
            wire.callID = try callID.requireWireBytes()
            wire.roomID = try roomID.requireWireBytes()
            wire.topology = CallWireCodec.encode(topology: topology)
            wire.callerUserID = try callerUserID.requireWireBytes()
            wire.kind = CallWireCodec.encode(kind: kind)
            wire.ringDeadlineMs = ringDeadlineMs
            wire.serverCreatedAtMs = serverCreatedAtMs
            envelope.callIncoming = wire
            command = .callIncoming

        case .accepted(let callID, let roomID, let kind, let acceptedByUserID, let acceptedDeviceID, let mediaGrant):
            var wire = IMCallAccepted()
            wire.callID = try callID.requireWireBytes()
            wire.roomID = try roomID.requireWireBytes()
            wire.kind = CallWireCodec.encode(kind: kind)
            wire.acceptedByUserID = try acceptedByUserID.requireWireBytes()
            wire.acceptedDeviceID = try acceptedDeviceID.requireWireBytes()
            wire.mediaGrant = CallWireCodec.encode(mediaGrant: mediaGrant)
            envelope.callAccepted = wire
            command = .callAccepted

        case .ended(let callID, let roomID, let reason, let durationMilliseconds, let endedByUserID, let endedAtMs):
            var wire = IMCallEnded()
            wire.callID = try callID.requireWireBytes()
            wire.roomID = try roomID.requireWireBytes()
            wire.reason = CallWireCodec.encode(endReason: reason)
            wire.durationMs = durationMilliseconds
            if let endedByUserID { wire.endedByUserID = try endedByUserID.requireWireBytes() }
            wire.endedAtMs = endedAtMs
            envelope.callEnded = wire
            command = .callEnded

        case .dismissed(let callID, let roomID, let reason, let handledByDeviceID):
            var wire = IMCallDismissed()
            wire.callID = try callID.requireWireBytes()
            wire.roomID = try roomID.requireWireBytes()
            wire.reason = CallWireCodec.encode(endReason: reason)
            if let handledByDeviceID { wire.handledByDeviceID = try handledByDeviceID.requireWireBytes() }
            envelope.callDismissed = wire
            command = .callDismissed

        case .mediaUpgradeRequested(let callID, let requesterUserID, let targetKind, let expiresAtMs):
            var wire = IMCallMediaUpgradeRequested()
            wire.callID = try callID.requireWireBytes()
            wire.requesterUserID = try requesterUserID.requireWireBytes()
            wire.targetKind = CallWireCodec.encode(kind: targetKind)
            wire.expiresAtMs = expiresAtMs
            envelope.callMediaUpgradeRequested = wire
            command = .callMediaUpgradeRequested

        case .mediaUpgradeResponded(let callID, let responderUserID, let accepted, let currentKind):
            var wire = IMCallMediaUpgradeResponded()
            wire.callID = try callID.requireWireBytes()
            wire.responderUserID = try responderUserID.requireWireBytes()
            wire.accepted = accepted
            wire.currentKind = CallWireCodec.encode(kind: currentKind)
            envelope.callMediaUpgradeResponded = wire
            command = .callMediaUpgradeResponded

        case .mediaDowngraded(let callID, let actorUserID, let currentKind):
            var wire = IMCallMediaDowngraded()
            wire.callID = try callID.requireWireBytes()
            wire.actorUserID = try actorUserID.requireWireBytes()
            wire.currentKind = CallWireCodec.encode(kind: currentKind)
            envelope.callMediaDowngraded = wire
            command = .callMediaDowngraded
        }

        return RealtimeCallSignal(
            targetUserID: directive.targetUserID,
            targetDeviceID: directive.targetDeviceID,
            excludedDeviceID: directive.excludedDeviceID,
            frameCommand: command.rawValue,
            envelopePayload: try envelope.serializedData()
        )
    }
}

/// 在线通话信令分发器：有集群发布器时走 `.userSync` 主题路由到所有持有目标用户连接的网关，
/// 否则直接投递到本机 `DeviceConnectionRegistry`。
public final class GatewayCallSignalDispatcher: CallSignalDispatcher, Sendable {
    private let registry: DeviceConnectionRegistry
    private let clusterPublisher: (any CallSignalClusterPublishing)?

    public init(
        registry: DeviceConnectionRegistry,
        clusterPublisher: (any CallSignalClusterPublishing)? = nil
    ) {
        self.registry = registry
        self.clusterPublisher = clusterPublisher
    }

    public func dispatch(_ directives: [CallSignalPushDirective]) async {
        for directive in directives {
            guard let signal = try? GatewayCallSignalEncoder.encode(directive) else { continue }
            if let clusterPublisher {
                await clusterPublisher.publishCallSignal(signal)
            } else {
                await registry.deliverCallSignal(signal)
            }
        }
    }
}
