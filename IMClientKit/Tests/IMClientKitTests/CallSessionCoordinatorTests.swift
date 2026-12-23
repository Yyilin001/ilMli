import Foundation
import IMCore
import Testing
@testable import IMClientKit

@Suite("CallSessionCoordinator & CallRecord Projection Tests", .timeLimit(.minutes(1)))
struct CallSessionCoordinatorTests {
    @Test("Outgoing call connects only after CallAccepted push, supports video upgrade and audio downgrade")
    func outgoingCallLifecycleAndMediaSwitch() async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer)
        let rtc = StubRTCClientTransport()
        let audio = RecordingAudioArbitrator()
        let coordinator = CallSessionCoordinator(
            currentUserID: me,
            signaling: signaling,
            rtcTransport: rtc,
            audioArbitrator: audio
        )

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .audio)
        let ringing = await coordinator.currentState()
        #expect(ringing.phase == .outgoingRinging)
        #expect(await rtc.connectCalls == 0)
        #expect(await audio.acquiredCount() == 1)

        let callID = try #require(ringing.callID)
        await coordinator.handleIncomingSignal(accepted(callID: callID, room: room, peer: peer))
        await rtc.waitForConnect()
        #expect(await rtc.connectCalls == 1)

        // A local room connection alone must not start the call duration timer.
        rtc.emit(.connectionStateChanged(.connected))
        rtc.emit(.networkQualityChanged(isPoor: true))
        let localOnly = await coordinator.stateStream().first { $0.isNetworkPoor }
        #expect(localOnly?.phase == .connecting)
        #expect(localOnly?.connectedAt == nil)
        rtc.emit(.remoteParticipantJoined(identity: "peer"))
        let active = await coordinator.stateStream().first { $0.phase == .active }
        #expect(active?.connectedAt != nil)

        // Peer requests video upgrade -> accept
        await coordinator.handleIncomingSignal(.mediaUpgradeRequested(
            callID: callID, requesterUserID: peer, targetKind: .video,
            expiresAtUnixMilliseconds: Int64(Date().addingTimeInterval(15).timeIntervalSince1970 * 1_000)
        ))
        #expect(await coordinator.currentState().pendingUpgradePrompt != nil)

        await coordinator.respondToVideoUpgrade(accept: true)
        let upgraded = await coordinator.currentState()
        #expect(upgraded.currentKind == .video)
        #expect(upgraded.isCameraEnabled)
        #expect(upgraded.pendingUpgradePrompt == nil)

        // Downgrade to audio
        await coordinator.downgradeToAudio()
        let downgraded = await coordinator.currentState()
        #expect(downgraded.currentKind == .audio)
        #expect(!downgraded.isCameraEnabled)

        // Hangup releases audio and disconnects RTC
        await coordinator.cancelOrHangupCall()
        #expect(await coordinator.currentState().phase == .ended(.completed))
        #expect(await rtc.disconnectCalls >= 1)
        #expect(await audio.releasedCount() == 1)
    }

    @Test("Glare merged CallCreate immediately connects RTC media without waiting for accept push")
    func glareMergedImmediateConnect() async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, mergeOnGlare: true)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: me, signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .video)
        let state = await coordinator.currentState()
        #expect(state.phase == .connecting)
        #expect(state.currentKind == .video)
        #expect(await rtc.connectCalls == 1)
    }

    @Test("Missing camera access prevents an outgoing video invitation")
    func outgoingPermissionDeniedBeforeCreate() async {
        let peer = UserID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer)
        let rtc = StubRTCClientTransport(permissionError: .cameraDenied)
        let coordinator = CallSessionCoordinator(currentUserID: UserID(uuid: UUID()), signaling: signaling, rtcTransport: rtc)

        await #expect(throws: CallMediaPermissionError.cameraDenied) {
            try await coordinator.startOutgoingCall(roomID: RoomID(uuid: UUID()), peerUserID: peer, kind: .video)
        }
        #expect(await coordinator.currentState() == .idle)
        #expect(await signaling.createCalls == 0)
        #expect(await signaling.hangups.isEmpty)
        #expect(await rtc.connectCalls == 0)
    }

    @Test("Callee permission denial ends both calls while caller media is pending, with private guidance only on the callee")
    func deniedIncomingMicrophoneEndsPendingCaller() async throws {
        let callerID = UserID(uuid: UUID())
        let calleeID = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let pending = AsyncStream<Void>.makeStream()
        defer { pending.continuation.finish() }
        let callerRTC = StubRTCClientTransport {
            for await _ in pending.stream { break }
        }
        let callerSignaling = StubCallSignalingTransport(peerUserID: calleeID)
        let caller = CallSessionCoordinator(currentUserID: callerID, signaling: callerSignaling, rtcTransport: callerRTC)
        let calleeRTC = StubRTCClientTransport(permissionError: .microphoneDenied)
        let calleeSignaling = StubCallSignalingTransport(peerUserID: callerID)
        let callee = CallSessionCoordinator(currentUserID: calleeID, signaling: calleeSignaling, rtcTransport: calleeRTC)

        try await caller.startOutgoingCall(roomID: room, peerUserID: calleeID, kind: .audio)
        let callID = try #require(await caller.currentState().callID)
        await callee.stageIncomingCall(
            callID: callID, roomID: room, callerUserID: callerID, kind: .audio,
            ringDeadlineUnixMilliseconds: Int64(Date().addingTimeInterval(45).timeIntervalSince1970 * 1_000)
        )
        let acceptedPush = accepted(callID: callID, room: room, peer: calleeID)
        await caller.handleIncomingSignal(acceptedPush)
        await callerRTC.waitForConnect()
        #expect(await caller.currentState().phase == .connecting)
        await #expect(throws: CallMediaPermissionError.microphoneDenied) {
            try await callee.acceptIncomingCall()
        }
        #expect(await calleeRTC.connectCalls == 0)

        // Echo the server's failed end signal to both devices using only the ID sent by the callee.
        let endedID = try #require(await calleeSignaling.waitForHangup())
        let ended = ClientCallSignalPush.ended(
            callID: endedID, roomID: room, reason: .failed, durationMilliseconds: 0,
            endedByUserID: calleeID, endedAtUnixMilliseconds: Int64(Date().timeIntervalSince1970 * 1_000)
        )
        await caller.handleIncomingSignal(ended)
        await callee.handleIncomingSignal(ended)
        let remote = await caller.currentState()
        #expect(remote.phase == .ended(.failed))
        #expect(remote.statusBannerText == "通话连接失败，请稍后重试")
        let local = await callee.currentState()
        #expect(local.phase == .ended(.failed))
        #expect(local.statusBannerText == CallMediaPermissionError.microphoneDenied.message)

        await caller.handleIncomingSignal(acceptedPush)
        #expect(await caller.currentState() == remote)
        // Immediately redial, then replay both stale pushes from the previous call.
        try await caller.startOutgoingCall(roomID: room, peerUserID: calleeID, kind: .audio)
        let redial = await caller.currentState()
        #expect(redial.phase == .outgoingRinging)
        #expect(redial.callID != callID)
        await caller.handleIncomingSignal(ended)
        await caller.handleIncomingSignal(acceptedPush)
        #expect(await caller.currentState() == redial)
        #expect(await callerSignaling.hangups.isEmpty)
        #expect(await calleeSignaling.hangups == [callID])
    }

    @Test("Caller media failure sends a single hangup after acceptance", arguments: [false, true])
    func outgoingMediaFailureNotifiesPeer(disconnectEvent: Bool) async throws {
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer)
        let rtc = StubRTCClientTransport {
            if !disconnectEvent { throw URLError(.cannotConnectToHost) }
        }
        let coordinator = CallSessionCoordinator(currentUserID: UserID(uuid: UUID()), signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .audio)
        let callID = try #require(await coordinator.currentState().callID)
        await coordinator.handleIncomingSignal(accepted(callID: callID, room: room, peer: peer))
        if disconnectEvent {
            await rtc.waitForConnect()
            rtc.emit(.disconnected(reason: "RTC diagnostic"))
        }
        #expect(await signaling.waitForHangup() == callID)
        let ended = await coordinator.stateStream().first { $0.phase == .ended(.failed) }
        #expect(ended?.callID == callID)
        #expect(ended?.statusBannerText == "通话连接失败，请稍后重试")
        #expect(await signaling.hangups == [callID])
    }

    @Test("Multi-device accept returning nil silently finishes as answeredElsewhere")
    func multiDeviceLateAcceptDismisses() async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let callID = CallID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, acceptReturnsNil: true)
        let rtc = StubRTCClientTransport(permissionError: .microphoneDenied)
        let coordinator = CallSessionCoordinator(currentUserID: me, signaling: signaling, rtcTransport: rtc)

        await coordinator.stageIncomingCall(
            callID: callID, roomID: room, callerUserID: peer, kind: .audio,
            ringDeadlineUnixMilliseconds: Int64(Date().addingTimeInterval(45).timeIntervalSince1970 * 1_000)
        )
        try await coordinator.acceptIncomingCall()
        #expect(await coordinator.currentState().phase == .ended(.answeredElsewhere))
        #expect(await rtc.connectCalls == 0)
        #expect(await signaling.hangups.isEmpty)
    }

    @Test("Hanging up during acceptance ends only the call won by this device", arguments: [false, true])
    func hangupDuringAccept(acceptedElsewhere: Bool) async throws {
        let peer = UserID(uuid: UUID())
        let callID = CallID(uuid: UUID())
        let started = AsyncStream<Void>.makeStream()
        let resume = AsyncStream<Void>.makeStream()
        let signaling = StubCallSignalingTransport(peerUserID: peer, acceptReturnsNil: acceptedElsewhere) {
            started.continuation.finish()
            for await _ in resume.stream {}
        }
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: UserID(uuid: UUID()), signaling: signaling, rtcTransport: rtc)
        await coordinator.stageIncomingCall(
            callID: callID, roomID: RoomID(uuid: UUID()), callerUserID: peer, kind: .audio,
            ringDeadlineUnixMilliseconds: Int64(Date().addingTimeInterval(45).timeIntervalSince1970 * 1_000)
        )

        async let accepting: Void = coordinator.acceptIncomingCall()
        for await _ in started.stream {}
        await coordinator.cancelOrHangupCall()
        #expect(await signaling.hangups.isEmpty)
        #expect(await coordinator.currentState().isInCallOrRinging == false)

        resume.continuation.finish()
        try await accepting
        #expect(await signaling.hangups == (acceptedElsewhere ? [] : [callID]))
        #expect(await rtc.connectCalls == 0)
        #expect(await coordinator.currentState().isInCallOrRinging == false)
    }

    @Test("Backgrounding suspends local video camera and foregrounding restores it")
    func backgroundSuspendsAndRestoresLocalCamera() async throws {
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, mergeOnGlare: true)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: UserID(uuid: UUID()), signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .video)
        rtc.emit(.remoteParticipantJoined(identity: peer.rawValue))
        _ = await coordinator.stateStream().first { $0.phase == .active }
        #expect(await coordinator.currentState().isCameraEnabled == true)

        await coordinator.setCameraSuspendedForBackground(true)
        #expect(await coordinator.currentState().isCameraEnabled == false)
        #expect(await rtc.cameraStates == [false])

        await coordinator.setCameraSuspendedForBackground(false)
        #expect(await coordinator.currentState().isCameraEnabled == true)
        #expect(await rtc.cameraStates == [false, true])

        // If the user explicitly turns camera off, backgrounding/foregrounding does not re-enable it.
        await coordinator.toggleCamera()
        #expect(await coordinator.currentState().isCameraEnabled == false)
        await coordinator.setCameraSuspendedForBackground(true)
        await coordinator.setCameraSuspendedForBackground(false)
        #expect(await coordinator.currentState().isCameraEnabled == false)
        #expect(await rtc.cameraStates == [false, true, false])
    }

    @Test("Reconcile on reconnect restores active incoming ringing call and ignores expired ones")
    func reconcileOnReconnectRestoresIncomingRingingCall() async throws {
        let me = UserID(uuid: UUID())
        let caller = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let expiredSnapshot = CallSessionSnapshot(
            callID: CallID(uuid: UUID()),
            roomID: room,
            topology: .direct,
            callerUserID: caller,
            initialKind: .audio,
            currentKind: .audio,
            state: .ringing,
            ringDeadlineUnixMilliseconds: Int64((now.addingTimeInterval(-5).timeIntervalSince1970 * 1_000).rounded()),
            connectedAtUnixMilliseconds: nil,
            participants: [
                CallParticipantSnapshot(userID: caller, role: .caller, state: .accepted, activeDeviceID: nil),
                CallParticipantSnapshot(userID: me, role: .callee, state: .invited, activeDeviceID: nil),
            ]
        )
        let liveCallID = CallID(uuid: UUID())
        let liveSnapshot = CallSessionSnapshot(
            callID: liveCallID,
            roomID: room,
            topology: .direct,
            callerUserID: caller,
            initialKind: .video,
            currentKind: .video,
            state: .ringing,
            ringDeadlineUnixMilliseconds: Int64((now.addingTimeInterval(30).timeIntervalSince1970 * 1_000).rounded()),
            connectedAtUnixMilliseconds: nil,
            participants: [
                CallParticipantSnapshot(userID: caller, role: .caller, state: .accepted, activeDeviceID: nil),
                CallParticipantSnapshot(userID: me, role: .callee, state: .invited, activeDeviceID: nil),
            ]
        )
        let signaling = StubCallSignalingTransport(peerUserID: caller)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(
            currentUserID: me,
            signaling: signaling,
            rtcTransport: rtc,
            clock: { now }
        )

        await signaling.setActiveState(.init(activeCall: expiredSnapshot, mediaGrant: nil))
        await coordinator.reconcileActiveCallOnReconnect()
        #expect(await coordinator.currentState().phase == .idle)

        await signaling.setActiveState(.init(activeCall: liveSnapshot, mediaGrant: nil))
        await coordinator.reconcileActiveCallOnReconnect()
        let recovered = await coordinator.currentState()
        #expect(recovered.phase == .incomingRinging)
        #expect(recovered.callID == liveCallID)
        #expect(recovered.peerUserID == caller)
        #expect(recovered.currentKind == .video)
    }

    @Test("LiveKit roomDeleted disconnect before CallEnded completes normally without duplicate hangup")
    func roomDeletedDisconnectCompletesNormally() async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, mergeOnGlare: true)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: me, signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .audio)
        let callID = try #require(await coordinator.currentState().callID)
        await rtc.waitForConnect()
        rtc.emit(.remoteParticipantJoined(identity: peer.rawValue))
        _ = await coordinator.stateStream().first { $0.phase == .active }

        rtc.emit(.disconnected(reason: "room deleted", roomDeleted: true))
        let ended = await coordinator.stateStream().first { $0.phase == .ended(.completed) }
        #expect(ended?.callID == callID)
        #expect(ended?.connectedAt != nil)
        #expect(ended?.statusBannerText == "通话已结束")
        #expect(await signaling.hangups.isEmpty)
    }

    @Test("Active call normalizes server CallEnded(.failed) to .completed when local media already connected")
    func activeCallNormalizesDelayedWebhookFailedReasonToCompleted() async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, mergeOnGlare: true)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: me, signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .audio)
        let callID = try #require(await coordinator.currentState().callID)
        await rtc.waitForConnect()
        rtc.emit(.remoteParticipantJoined(identity: peer.rawValue))
        _ = await coordinator.stateStream().first { $0.phase == .active }

        await coordinator.handleIncomingSignal(.ended(
            callID: callID,
            roomID: room,
            reason: .failed,
            durationMilliseconds: 0,
            endedByUserID: peer,
            endedAtUnixMilliseconds: Int64(Date().timeIntervalSince1970 * 1_000)
        ))
        let ended = await coordinator.currentState()
        #expect(ended.phase == .ended(.completed))
        #expect(ended.connectedAt != nil)
        #expect(ended.statusBannerText == "通话已结束")
        #expect(await signaling.hangups.isEmpty)
    }

    @Test("Active call non-roomDeleted disconnect reconciles with server before reporting failure", arguments: [false, true])
    func activeCallUnexpectedDisconnectReconcilesWithServer(serverStillActive: Bool) async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, mergeOnGlare: true)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: me, signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .audio)
        let callID = try #require(await coordinator.currentState().callID)
        await rtc.waitForConnect()
        rtc.emit(.remoteParticipantJoined(identity: peer.rawValue))
        _ = await coordinator.stateStream().first { $0.phase == .active }

        if serverStillActive {
            let activeSnapshot = CallSessionSnapshot(
                callID: callID,
                roomID: room,
                topology: .direct,
                callerUserID: me,
                initialKind: .audio,
                currentKind: .audio,
                state: .active,
                ringDeadlineUnixMilliseconds: Int64(Date().addingTimeInterval(30).timeIntervalSince1970 * 1_000),
                connectedAtUnixMilliseconds: Int64(Date().timeIntervalSince1970 * 1_000),
                participants: [
                    CallParticipantSnapshot(userID: me, role: .caller, state: .joined, activeDeviceID: nil),
                    CallParticipantSnapshot(userID: peer, role: .callee, state: .joined, activeDeviceID: nil),
                ]
            )
            await signaling.setActiveState(.init(
                activeCall: activeSnapshot,
                mediaGrant: CallMediaGrant(
                    signalingURL: "wss://rtc.example",
                    accessToken: "jwt-token",
                    expiresAtUnixMilliseconds: Int64(Date().addingTimeInterval(180).timeIntervalSince1970 * 1_000)
                )
            ))
        } else {
            await signaling.setActiveState(.init(activeCall: nil, mediaGrant: nil))
        }

        rtc.emit(.disconnected(reason: "transport closed", roomDeleted: false))
        let expectedPhase: CallSessionPhase = serverStillActive ? .ended(.failed) : .ended(.completed)
        let ended = await coordinator.stateStream().first { $0.phase == expectedPhase }
        #expect(ended?.callID == callID)
        if serverStillActive {
            #expect(ended?.statusBannerText == "通话连接失败，请稍后重试")
            #expect(await signaling.hangups == [callID])
        } else {
            #expect(ended?.statusBannerText == "通话已结束")
            #expect(await signaling.hangups.isEmpty)
        }
    }

    @Test("Remote participant leaving active call reconciles remote hangup promptly")
    func remoteParticipantLeftReconcilesPromptly() async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, mergeOnGlare: true)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: me, signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .audio)
        let callID = try #require(await coordinator.currentState().callID)
        await rtc.waitForConnect()
        rtc.emit(.remoteParticipantJoined(identity: peer.rawValue))
        _ = await coordinator.stateStream().first { $0.phase == .active }

        await signaling.setActiveState(.init(activeCall: nil, mediaGrant: nil))
        rtc.emit(.remoteParticipantLeft(identity: peer.rawValue))
        let ended = await coordinator.stateStream().first { $0.phase == .ended(.completed) }
        #expect(ended?.callID == callID)
        #expect(ended?.connectedAt != nil)
        #expect(await signaling.hangups.isEmpty)
    }

    @Test("Outgoing CallCreate retries transient notConnected socket during foreground reconnect")
    func outgoingCreateCallRetriesTransientDisconnect() async throws {
        let me = UserID(uuid: UUID())
        let peer = UserID(uuid: UUID())
        let room = RoomID(uuid: UUID())
        let signaling = StubCallSignalingTransport(peerUserID: peer, transientNotConnectedFailures: 2)
        let rtc = StubRTCClientTransport()
        let coordinator = CallSessionCoordinator(currentUserID: me, signaling: signaling, rtcTransport: rtc)

        try await coordinator.startOutgoingCall(roomID: room, peerUserID: peer, kind: .audio)
        let current = await coordinator.currentState()
        #expect(current.phase == .outgoingRinging)
        #expect(current.callID != nil)
        #expect(await signaling.createCalls == 3)
    }

    private func accepted(callID: CallID, room: RoomID, peer: UserID) -> ClientCallSignalPush {
        .accepted(
            callID: callID, roomID: room, kind: .audio,
            acceptedByUserID: peer, acceptedDeviceID: DeviceID(uuid: UUID()),
            mediaGrant: CallMediaGrant(
                signalingURL: "wss://rtc.example", accessToken: "jwt-token",
                expiresAtUnixMilliseconds: Int64(Date().addingTimeInterval(180).timeIntervalSince1970 * 1_000)
            )
        )
    }
}

// MARK: - Doubles

private actor StubCallSignalingTransport: CallSignalingTransport {
    let peerUserID: UserID
    let mergeOnGlare: Bool
    let acceptReturnsNil: Bool
    private var remainingNotConnectedFailures: Int
    private let onAccept: @Sendable () async -> Void
    private(set) var createCalls = 0
    private(set) var hangups: [CallID] = []
    private let hangupEvents = AsyncStream<CallID>.makeStream()
    private var activeState = ClientCallActiveState(activeCall: nil, mediaGrant: nil)

    func setActiveState(_ state: ClientCallActiveState) {
        activeState = state
    }

    init(
        peerUserID: UserID,
        mergeOnGlare: Bool = false,
        acceptReturnsNil: Bool = false,
        transientNotConnectedFailures: Int = 0,
        onAccept: @escaping @Sendable () async -> Void = {}
    ) {
        self.peerUserID = peerUserID
        self.mergeOnGlare = mergeOnGlare
        self.acceptReturnsNil = acceptReturnsNil
        self.remainingNotConnectedFailures = transientNotConnectedFailures
        self.onAccept = onAccept
    }

    func createCall(roomID: RoomID, clientCallID: ClientCallID, kind: CallKind) async throws -> ClientCallCreateResult {
        createCalls += 1
        if remainingNotConnectedFailures > 0 {
            remainingNotConnectedFailures -= 1
            throw TLSFrameConnectionError.notConnected
        }
        let callID = CallID(uuid: UUID())
        let grant = mergeOnGlare ? CallMediaGrant(
            signalingURL: "ws://203.0.113.10:7880",
            accessToken: "glare-jwt",
            expiresAtUnixMilliseconds: Int64(Date().addingTimeInterval(180).timeIntervalSince1970 * 1_000)
        ) : nil
        return ClientCallCreateResult(
            callID: callID, roomID: roomID, topology: .direct, kind: kind,
            state: mergeOnGlare ? .connecting : .ringing,
            ringDeadlineUnixMilliseconds: Int64(Date().addingTimeInterval(45).timeIntervalSince1970 * 1_000),
            mergedFromGlare: mergeOnGlare, mediaGrant: grant, peerUserID: peerUserID
        )
    }

    func acceptCall(callID: CallID) async throws -> ClientCallAcceptResult? {
        await onAccept()
        if acceptReturnsNil { return nil }
        return ClientCallAcceptResult(
            callID: callID, roomID: RoomID(uuid: UUID()), kind: .audio,
            acceptedByUserID: peerUserID, acceptedDeviceID: DeviceID(uuid: UUID()),
            mediaGrant: CallMediaGrant(
                signalingURL: "ws://203.0.113.10:7880",
                accessToken: "accept-jwt",
                expiresAtUnixMilliseconds: Int64(Date().addingTimeInterval(180).timeIntervalSince1970 * 1_000)
            )
        )
    }

    func rejectCall(callID: CallID) async throws {}
    func cancelCall(callID: CallID) async throws {}
    func hangupCall(callID: CallID) async throws {
        hangups.append(callID)
        hangupEvents.continuation.yield(callID)
    }
    func waitForHangup() async -> CallID? {
        var iterator = hangupEvents.stream.makeAsyncIterator()
        return await iterator.next()
    }
    func requestCallMediaUpgrade(callID: CallID, targetKind: CallKind) async throws {}
    func respondCallMediaUpgrade(callID: CallID, accepted: Bool) async throws {}
    func downgradeCallMedia(callID: CallID, targetKind: CallKind) async throws {}
    func renewCallMediaGrant(callID: CallID) async throws -> CallMediaGrant {
        CallMediaGrant(signalingURL: "ws://203.0.113.10:7880", accessToken: "renewed", expiresAtUnixMilliseconds: Int64(Date().addingTimeInterval(180).timeIntervalSince1970 * 1_000))
    }
    func syncActiveCall() async throws -> ClientCallActiveState { activeState }
}

private actor StubRTCClientTransport: RTCClientTransport {
    private let eventPair = AsyncStream<RTCTransportEvent>.makeStream()
    nonisolated var events: AsyncStream<RTCTransportEvent> { eventPair.stream }
    private let connectEvents = AsyncStream<Void>.makeStream()
    private let permissionError: CallMediaPermissionError?
    private let onConnect: @Sendable () async throws -> Void
    private(set) var connectCalls = 0
    private(set) var disconnectCalls = 0
    private(set) var cameraStates: [Bool] = []

    init(permissionError: CallMediaPermissionError? = nil, onConnect: @escaping @Sendable () async throws -> Void = {}) {
        self.permissionError = permissionError
        self.onConnect = onConnect
    }

    nonisolated func emit(_ event: RTCTransportEvent) { eventPair.continuation.yield(event) }
    func waitForConnect() async {
        var iterator = connectEvents.stream.makeAsyncIterator()
        _ = await iterator.next()
    }
    func prepareMedia(for kind: CallKind) async throws {
        if let permissionError { throw permissionError }
    }
    func connect(grant: CallMediaGrant, initialKind: CallKind) async throws {
        connectCalls += 1
        connectEvents.continuation.yield(())
        try await onConnect()
    }
    func reconnect(grant: CallMediaGrant) async throws {}
    func disconnect() async { disconnectCalls += 1 }
    func setMicrophoneMuted(_ muted: Bool) async throws {}
    func setCameraEnabled(_ enabled: Bool) async throws { cameraStates.append(enabled) }
    func switchCamera() async throws {}
    func setSpeakerEnabled(_ enabled: Bool) async throws {}
}

private actor RecordingAudioArbitrator: CallAudioArbitrating {
    private var acquired = 0
    private var released = 0
    func acquireAudioForCall(isVideo: Bool) async { acquired += 1 }
    func releaseAudioAfterCall() async { released += 1 }
    func acquiredCount() -> Int { acquired }
    func releasedCount() -> Int { released }
}
