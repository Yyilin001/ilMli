import Foundation
import IMCore
import IMServerApplication
import IMServerContracts
import IMServerInfrastructure
import Synchronization
import Testing

@Suite("CallControlService & LiveKit Media Provider Tests")
struct CallControlServiceTests {
    // MARK: - 1. Glare Simultaneous Mutual Dialing Auto-Merge

    @Test("Simultaneous mutual dialing merges deterministically with grants for both sides and zero duplicate CallRecord")
    func glareAutoMerge() async throws {
        let env = CallTestHarness()
        let alice = UserID(uuid: UUID())
        let bob = UserID(uuid: UUID())
        let aliceDevice = DeviceID(uuid: UUID())
        let bobDevice = DeviceID(uuid: UUID())
        let roomID = RoomID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: alice, userB: bob)

        // Alice dials Bob (audio)
        let aliceCreated = try await env.service.createCall(
            roomID: roomID,
            callerUserID: alice,
            callerDeviceID: aliceDevice,
            clientCallID: ClientCallID(uuid: UUID()),
            kind: .audio
        )
        #expect(aliceCreated.state == .ringing)
        #expect(!aliceCreated.mergedFromGlare)
        #expect(aliceCreated.mediaGrant == nil)

        // Bob dials Alice in the same room while Alice's call is ringing (video)
        let bobCreated = try await env.service.createCall(
            roomID: roomID,
            callerUserID: bob,
            callerDeviceID: bobDevice,
            clientCallID: ClientCallID(uuid: UUID()),
            kind: .video
        )
        #expect(bobCreated.mergedFromGlare)
        #expect(bobCreated.callID == aliceCreated.callID)
        #expect(bobCreated.state == .connecting)
        #expect(bobCreated.kind == .video)
        #expect(bobCreated.mediaGrant != nil)

        // Original caller (Alice) must receive CallAccepted push with a valid media grant
        let pushes = await env.dispatcher.allDirectives()
        let aliceAccepted = pushes.first {
            $0.targetUserID == alice && $0.targetDeviceID == aliceDevice
        }
        guard case .accepted(let pushCallID, _, let kind, let acceptedBy, _, let grant)? = aliceAccepted?.body else {
            Issue.record("Expected CallAccepted push for Alice on glare merge")
            return
        }
        #expect(pushCallID == aliceCreated.callID)
        #expect(kind == .video)
        #expect(acceptedBy == bob)
        #expect(!grant.accessToken.isEmpty)

        // Bob's other devices must receive CallDismissed(answeredElsewhere)
        let bobDismissed = pushes.first {
            $0.targetUserID == bob && $0.excludedDeviceID == bobDevice
        }
        guard case .dismissed(_, _, let dismissReason, _)? = bobDismissed?.body else {
            Issue.record("Expected CallDismissed for Bob's sibling devices")
            return
        }
        #expect(dismissReason == .answeredElsewhere)
        #expect(await env.media.createdRooms() == ["call_\(aliceCreated.callID.rawValue.lowercased())"])
    }

    // MARK: - 2. Multi-Device Ring & CAS Accept

    @Test("Multi-device accept awards first device and dismisses sibling devices; late accept silently dismisses")
    func multiDeviceAcceptAndDismiss() async throws {
        let env = CallTestHarness()
        let alice = UserID(uuid: UUID())
        let bob = UserID(uuid: UUID())
        let aliceDevice = DeviceID(uuid: UUID())
        let bobPhone = DeviceID(uuid: UUID())
        let bobMac = DeviceID(uuid: UUID())
        let roomID = RoomID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: alice, userB: bob)

        let created = try await env.service.createCall(
            roomID: roomID,
            callerUserID: alice,
            callerDeviceID: aliceDevice,
            clientCallID: ClientCallID(uuid: UUID()),
            kind: .audio
        )
        // Phone wins accept
        let phoneOutcome = try await env.service.acceptCall(
            callID: created.callID,
            actorUserID: bob,
            actorDeviceID: bobPhone
        )
        #expect(phoneOutcome != nil)
        #expect(phoneOutcome?.acceptedDeviceID == bobPhone)

        // Late accept from Mac returns nil and dispatches CallDismissed(answeredElsewhere) to Mac
        let macOutcome = try await env.service.acceptCall(
            callID: created.callID,
            actorUserID: bob,
            actorDeviceID: bobMac
        )
        #expect(macOutcome == nil)
        let macDismiss = await env.dispatcher.allDirectives().last
        #expect(macDismiss?.targetUserID == bob)
        #expect(macDismiss?.targetDeviceID == bobMac)
        if case .dismissed(_, _, let reason, let handledBy)? = macDismiss?.body {
            #expect(reason == .answeredElsewhere)
            #expect(handledBy == bobPhone)
        } else {
            Issue.record("Expected CallDismissed for late Mac accept")
        }
    }

    // MARK: - 3. Ring Timeout & Connect Timeout Reaper

    @Test("45s ring timeout transitions call to missed and persists exactly one CallRecord")
    func ringTimeoutReaper() async throws {
        let clock = MutableTestClock(now: Date(timeIntervalSince1970: 1_700_000_000))
        let env = CallTestHarness(clock: { clock.now })
        let alice = UserID(uuid: UUID())
        let bob = UserID(uuid: UUID())
        let roomID = RoomID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: alice, userB: bob)

        _ = try await env.service.createCall(
            roomID: roomID,
            callerUserID: alice,
            callerDeviceID: DeviceID(uuid: UUID()),
            clientCallID: ClientCallID(uuid: UUID()),
            kind: .audio
        )
        // Before 45s: nothing reaped
        clock.advance(by: 44)
        #expect(try await env.service.reapExpiredCalls(limit: 16) == 0)

        // After 45s: reaped as .missed + single CallRecord written
        clock.advance(by: 2)
        #expect(try await env.service.reapExpiredCalls(limit: 16) == 1)
        let records = await env.records.allRecords()
        #expect(records.count == 1)
        #expect(records.first?.record.endReason == .missed)
        #expect(records.first?.record.durationMilliseconds == 0)
    }

    // MARK: - 4. Webhook Settlement + CallRecord Idempotency

    @Test("Either party failing during setup notifies both users before room cleanup", arguments: [CallParticipantRole.caller, .callee])
    func hangupWhileConnecting(failingRole: CallParticipantRole) async throws {
        let clock = MutableTestClock(now: Date(timeIntervalSince1970: 1_700_000_000))
        let env = CallTestHarness(clock: { clock.now })
        let caller = (user: UserID(uuid: UUID()), device: DeviceID(uuid: UUID()))
        let callee = (user: UserID(uuid: UUID()), device: DeviceID(uuid: UUID()))
        let roomID = RoomID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: caller.user, userB: callee.user)
        let created = try await env.service.createCall(
            roomID: roomID, callerUserID: caller.user, callerDeviceID: caller.device,
            clientCallID: ClientCallID(uuid: UUID()), kind: .video
        )
        _ = try await env.service.acceptCall(callID: created.callID, actorUserID: callee.user, actorDeviceID: callee.device)

        let (failing, peer) = failingRole == .caller ? (caller, callee) : (callee, caller)
        let roomName = "call_\(created.callID.rawValue.lowercased())"
        try await env.deliverWebhook(event: "participant_joined", roomName: roomName, identity: "\(peer.user.rawValue):\(peer.device.rawValue)")
        clock.advance(by: 2)
        await env.dispatcher.observeDispatch { [media = env.media] in
            #expect(await media.deletedRooms().isEmpty)
        }
        try await env.service.hangupCall(callID: created.callID, actorUserID: failing.user, actorDeviceID: failing.device)
        try await env.deliverWebhook(event: "room_finished", roomName: roomName, identity: nil)

        let ended = await env.dispatcher.allDirectives().filter {
            if case .ended = $0.body { return true }
            return false
        }
        #expect(ended.count == 2)
        for user in [caller.user, callee.user] {
            let expected = CallSignalPushDirective(
                targetUserID: user,
                body: .ended(
                    callID: created.callID, roomID: roomID, reason: .failed, durationMilliseconds: 0,
                    endedByUserID: failing.user, endedAtUnixMilliseconds: 1_700_000_002_000
                )
            )
            #expect(ended.contains(expected))
        }
        #expect(await env.media.deletedRooms() == [roomName])
        let records = await env.records.allRecords()
        #expect(records.count == 1)
        #expect(records.first?.record.endReason == .failed)
        #expect(records.first?.record.durationMilliseconds == 0)
    }

    @Test("Missing LiveKit webhooks do not kill an active 2-party room at 20s connect deadline and settle hangup as completed")
    func missingWebhookPromotesLiveRoomInsteadOfKillingAtConnectTimeout() async throws {
        let clock = MutableTestClock(now: Date(timeIntervalSince1970: 1_700_000_000))
        let env = CallTestHarness(clock: { clock.now })
        let caller = (user: UserID(uuid: UUID()), device: DeviceID(uuid: UUID()))
        let callee = (user: UserID(uuid: UUID()), device: DeviceID(uuid: UUID()))
        let roomID = RoomID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: caller.user, userB: callee.user)

        let created = try await env.service.createCall(
            roomID: roomID, callerUserID: caller.user, callerDeviceID: caller.device,
            clientCallID: ClientCallID(uuid: UUID()), kind: .video
        )
        _ = try await env.service.acceptCall(callID: created.callID, actorUserID: callee.user, actorDeviceID: callee.device)
        let roomName = "call_\(created.callID.rawValue.lowercased())"
        await env.media.setActiveParticipantCount(2, for: roomName)

        // Advance past the 20s connect deadline WITHOUT delivering any LiveKit webhooks.
        clock.advance(by: 25)
        let reaped = try await env.service.reapExpiredCalls()
        #expect(reaped == 0)
        #expect(await env.media.deletedRooms().isEmpty)

        let synced = try await env.service.syncActiveCall(actorUserID: caller.user, actorDeviceID: caller.device)
        #expect(synced.activeCall?.state == .active)
        #expect(synced.activeCall?.connectedAtUnixMilliseconds != nil)

        clock.advance(by: 15)
        try await env.service.hangupCall(callID: created.callID, actorUserID: caller.user, actorDeviceID: caller.device)
        let records = await env.records.allRecords()
        #expect(records.count == 1)
        #expect(records.first?.record.endReason == .completed)
        #expect(records.first?.record.durationMilliseconds == 40_000)
    }

    @Test("LiveKit participant_joined promotes to active, room_finished settles duration, and concurrent hangup writes CallRecord once")
    func webhookAndCallRecordIdempotency() async throws {
        let clock = MutableTestClock(now: Date(timeIntervalSince1970: 1_700_000_000))
        let env = CallTestHarness(clock: { clock.now })
        let alice = UserID(uuid: UUID())
        let bob = UserID(uuid: UUID())
        let aliceDev = DeviceID(uuid: UUID())
        let bobDev = DeviceID(uuid: UUID())
        let roomID = RoomID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: alice, userB: bob)

        let created = try await env.service.createCall(
            roomID: roomID,
            callerUserID: alice,
            callerDeviceID: aliceDev,
            clientCallID: ClientCallID(uuid: UUID()),
            kind: .audio
        )
        _ = try await env.service.acceptCall(callID: created.callID, actorUserID: bob, actorDeviceID: bobDev)

        let lkRoom = "call_\(created.callID.rawValue.lowercased())"
        clock.advance(by: 2)
        try await env.deliverWebhook(event: "participant_joined", roomName: lkRoom, identity: "\(alice.rawValue):\(aliceDev.rawValue)")
        try await env.deliverWebhook(event: "participant_joined", roomName: lkRoom, identity: "\(bob.rawValue):\(bobDev.rawValue)")

        // Upgrade audio -> video and accept
        try await env.service.requestMediaUpgrade(callID: created.callID, actorUserID: alice, targetKind: .video)
        try await env.service.respondMediaUpgrade(callID: created.callID, actorUserID: bob, accepted: true)

        // Advance 30s then hangup + duplicate webhook room_finished
        clock.advance(by: 30)
        try await env.service.hangupCall(callID: created.callID, actorUserID: alice, actorDeviceID: aliceDev)
        try await env.deliverWebhook(event: "room_finished", roomName: lkRoom, identity: nil)

        let records = await env.records.allRecords()
        #expect(records.count == 1)
        #expect(records[0].record.initialKind == .audio)
        #expect(records[0].record.finalKind == .video)
        #expect(records[0].record.endReason == .completed)
        #expect(records[0].record.durationMilliseconds == 30_000)
        #expect(await env.media.deletedRooms().contains(lkRoom))
    }

    // MARK: - 5. Strict Friend Permission & Busy Rejection

    @Test("Non-friends are rejected with permissionDenied and busy users receive busy")
    func permissionAndBusyGuards() async throws {
        let env = CallTestHarness()
        let alice = UserID(uuid: UUID())
        let bob = UserID(uuid: UUID())
        let charlie = UserID(uuid: UUID())
        let strangerRoom = RoomID(uuid: UUID())

        await #expect(throws: CallControlError.permissionDenied) {
            _ = try await env.service.createCall(
                roomID: strangerRoom,
                callerUserID: alice,
                callerDeviceID: DeviceID(uuid: UUID()),
                clientCallID: ClientCallID(uuid: UUID()),
                kind: .audio
            )
        }

        let roomAB = RoomID(uuid: UUID())
        let roomAC = RoomID(uuid: UUID())
        await env.store.configureFriends(roomID: roomAB, userA: alice, userB: bob)
        await env.store.configureFriends(roomID: roomAC, userA: alice, userB: charlie)

        _ = try await env.service.createCall(
            roomID: roomAB,
            callerUserID: alice,
            callerDeviceID: DeviceID(uuid: UUID()),
            clientCallID: ClientCallID(uuid: UUID()),
            kind: .audio
        )
        await #expect(throws: CallControlError.busy) {
            _ = try await env.service.createCall(
                roomID: roomAC,
                callerUserID: charlie,
                callerDeviceID: DeviceID(uuid: UUID()),
                clientCallID: ClientCallID(uuid: UUID()),
                kind: .audio
            )
        }
    }

    // MARK: - 6. LiveKit HS256 JWT & Webhook SHA-256 Verification

    @Test("LiveKitMediaProvider signs valid 180s JWT and verifies/rejects webhook signatures")
    func livekitJWTAndWebhookSecurity() throws {
        let config = LiveKitMediaProviderConfiguration(
            publicSignalingURL: "ws://203.0.113.10:7880",
            internalAPIURL: "http://127.0.0.1:7880",
            apiKey: "im_dev_key",
            apiSecret: "super-secret-livekit-signing-key-32bytes"
        )
        let provider = LiveKitMediaProvider(configuration: config)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let grant = try provider.issueGrant(
            callID: CallID(uuid: UUID()),
            roomName: "call_test",
            userID: UserID(uuid: UUID()),
            deviceID: DeviceID(uuid: UUID()),
            ttlSeconds: 180,
            now: now
        )
        #expect(grant.signalingURL == "ws://203.0.113.10:7880")
        #expect(grant.expiresAtUnixMilliseconds == 1_700_000_180_000)
        #expect(grant.accessToken.split(separator: ".").count == 3)

        let body = Data(#"{"event":"room_finished","room":{"name":"call_test"},"createdAt":1700000010}"#.utf8)
        let validToken = try provider.signWebhookToken(body: body, now: now)
        let decoded = try provider.verifyAndDecodeWebhook(authorizationHeader: "Bearer \(validToken)", body: body, now: now)
        #expect(decoded.kind == .roomFinished)
        #expect(decoded.roomName == "call_test")
        #expect(decoded.createdAtUnixSeconds == 1_700_000_010)

        let protoJSON = Data(#"{"event":"participant_joined","room":{"name":"call_test"},"participant":{"identity":"alice"},"createdAt":"1700000010"}"#.utf8)
        let protoToken = try provider.signWebhookToken(body: protoJSON, now: now)
        let joined = try provider.verifyAndDecodeWebhook(authorizationHeader: protoToken, body: protoJSON, now: now)
        #expect(joined.kind == .participantJoined)
        #expect(joined.participantIdentity == "alice")
        #expect(joined.createdAtUnixSeconds == 1_700_000_010)

        let invalid = Data(#"{"event":"room_finished","room":{"name":"call_test"},"createdAt":"oops"}"#.utf8)
        let invalidToken = try provider.signWebhookToken(body: invalid, now: now)
        #expect(throws: LiveKitMediaProviderError.invalidWebhookPayload) {
            _ = try provider.verifyAndDecodeWebhook(authorizationHeader: invalidToken, body: invalid, now: now)
        }

        let tamperedBody = Data(#"{"event":"room_finished","room":{"name":"call_evil"}}"#.utf8)
        #expect(throws: LiveKitMediaProviderError.webhookDigestMismatch) {
            _ = try provider.verifyAndDecodeWebhook(authorizationHeader: "Bearer \(validToken)", body: tamperedBody, now: now)
        }
    }

    // MARK: - 7. Dual-Mode iOS Push Routing (VoIP vs China Time-Sensitive Fallback)

    @Test("APNSVoIPCallPushNotifier routes VoIP devices to apns-push-type=voip and non-VoIP devices to time-sensitive alert")
    func dualModeAPNSRouting() async throws {
        let userID = UserID(uuid: UUID())
        let voipDev = DeviceID(uuid: UUID())
        let fallbackDev = DeviceID(uuid: UUID())
        let endpoints = StubPushEndpointListing(endpoints: [
            PushDeviceEndpoint(deviceID: voipDev, provider: .apnsVoip, environment: .development, token: String(repeating: "a", count: 64), generation: UUID()),
            PushDeviceEndpoint(deviceID: voipDev, provider: .apns, environment: .development, token: String(repeating: "b", count: 64), generation: UUID()),
            PushDeviceEndpoint(deviceID: fallbackDev, provider: .apns, environment: .production, token: String(repeating: "c", count: 64), generation: UUID()),
        ])
        let http = RecordingPushHTTPClient()
        let notifier = APNSVoIPCallPushNotifier(
            endpoints: endpoints,
            authorizer: StubAPNSAuthorizer(),
            httpClient: http,
            alertTopic: "com.stskcxfz.imapp"
        )
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        await notifier.notifyIncomingCall(
            callID: CallID(uuid: UUID()),
            roomID: RoomID(uuid: UUID()),
            callerUserID: UserID(uuid: UUID()),
            calleeUserID: userID,
            kind: .video,
            ringDeadlineAt: now.addingTimeInterval(45),
            now: now
        )
        let sent = await http.requests()
        // voipDev receives ONLY voip push (not duplicate alert), fallbackDev receives time-sensitive alert
        #expect(sent.count == 2)
        let voipReq = sent.first { $0.headers["apns-push-type"] == "voip" }
        let alertReq = sent.first { $0.headers["apns-push-type"] == "alert" }
        #expect(voipReq?.headers["apns-topic"] == "com.stskcxfz.imapp.voip")
        #expect(alertReq?.headers["apns-topic"] == "com.stskcxfz.imapp")
        let alertBodyText = String(data: alertReq?.body ?? Data(), encoding: .utf8) ?? ""
        #expect(alertBodyText.contains("time-sensitive"))
    }

    @Test("Stale active call reconciliation finalizes missing LiveKit room and ignores transient errors")
    func reconcileStaleActiveCallsFinalizesMissingLiveKitRoom() async throws {
        let clock = MutableTestClock(now: Date(timeIntervalSince1970: 1_700_000_000))
        let env = CallTestHarness(clock: { clock.now })
        let roomID = RoomID(uuid: UUID())
        let alice = UserID(uuid: UUID())
        let bob = UserID(uuid: UUID())
        let aliceDev = DeviceID(uuid: UUID())
        let bobDev = DeviceID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: alice, userB: bob)

        let created = try await env.service.createCall(
            roomID: roomID, callerUserID: alice, callerDeviceID: aliceDev,
            clientCallID: ClientCallID(uuid: UUID()), kind: .audio
        )
        _ = try await env.service.acceptCall(callID: created.callID, actorUserID: bob, actorDeviceID: bobDev)
        let lkRoom = "call_\(created.callID.rawValue.lowercased())"
        try await env.deliverWebhook(event: "participant_joined", roomName: lkRoom, identity: "\(alice.rawValue):\(aliceDev.rawValue)")
        try await env.deliverWebhook(event: "participant_joined", roomName: lkRoom, identity: "\(bob.rawValue):\(bobDev.rawValue)")

        // Active for 60s, LiveKit transient lookup failure must NOT kill the call.
        clock.advance(by: 60)
        await env.media.setRoomExistsError(URLError(.timedOut))
        #expect(try await env.service.reconcileStaleActiveCalls(minAgeSeconds: 45, limit: 16) == 0)
        #expect(try await env.service.syncActiveCall(actorUserID: alice, actorDeviceID: aliceDev).activeCall?.state == .active)

        // Room actually vanished in LiveKit (e.g., missed webhook or SFU restart) -> finalized.
        await env.media.setRoomExistsError(nil)
        await env.media.simulateRoomMissing(lkRoom)
        #expect(try await env.service.reconcileStaleActiveCalls(minAgeSeconds: 45, limit: 16) == 1)
        #expect(try await env.service.syncActiveCall(actorUserID: alice, actorDeviceID: aliceDev).activeCall == nil)
        let records = await env.records.allRecords()
        #expect(records.count == 1)
        #expect(records.first?.record.endReason == .completed)
    }

    @Test("Mid-call block revokes grant renewal and terminates call with LiveKit deleteRoom")
    func midCallBlockTerminatesActiveCallAndRevokesRenewal() async throws {
        let clock = MutableTestClock(now: Date(timeIntervalSince1970: 1_700_000_000))
        let env = CallTestHarness(clock: { clock.now })
        let roomID = RoomID(uuid: UUID())
        let alice = UserID(uuid: UUID())
        let bob = UserID(uuid: UUID())
        let aliceDev = DeviceID(uuid: UUID())
        let bobDev = DeviceID(uuid: UUID())
        await env.store.configureFriends(roomID: roomID, userA: alice, userB: bob)

        let created = try await env.service.createCall(
            roomID: roomID, callerUserID: alice, callerDeviceID: aliceDev,
            clientCallID: ClientCallID(uuid: UUID()), kind: .video
        )
        _ = try await env.service.acceptCall(callID: created.callID, actorUserID: bob, actorDeviceID: bobDev)
        let lkRoom = "call_\(created.callID.rawValue.lowercased())"
        try await env.deliverWebhook(event: "participant_joined", roomName: lkRoom, identity: "\(alice.rawValue):\(aliceDev.rawValue)")
        try await env.deliverWebhook(event: "participant_joined", roomName: lkRoom, identity: "\(bob.rawValue):\(bobDev.rawValue)")

        // Alice blocks Bob mid-call.
        await env.store.setBlocked(roomID: roomID)

        // Renewing media grant immediately fails.
        await #expect(throws: CallControlError.permissionDenied) {
            _ = try await env.service.renewMediaGrant(callID: created.callID, actorUserID: bob, actorDeviceID: bobDev)
        }

        // Next 5s reaper tick terminates the call, kicks via deleteRoom, and notifies both users.
        #expect(try await env.service.reapExpiredCalls(limit: 16) == 1)
        #expect(await env.media.deletedRooms().contains(lkRoom))
        #expect(try await env.service.syncActiveCall(actorUserID: bob, actorDeviceID: bobDev).activeCall == nil)
        let directives = await env.dispatcher.allDirectives()
        let endedTargets = Set(directives.compactMap { directive -> UserID? in
            if case .ended(let callID, _, _, _, _, _) = directive.body, callID == created.callID {
                return directive.targetUserID
            }
            return nil
        })
        #expect(endedTargets == Set([alice, bob]))
    }
}

// MARK: - Test Doubles

private final class MutableTestClock: @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
    func advance(by seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

private struct CallTestHarness {
    let store = InMemoryCallSessionStore()
    let media = StubCallMediaProvider()
    let dispatcher = RecordingCallSignalDispatcher()
    let records = RecordingCallRecordWriter()
    let service: CallControlService

    init(clock: @escaping @Sendable () -> Date = { Date() }) {
        self.service = CallControlService(
            store: store,
            mediaProvider: media,
            signalDispatcher: dispatcher,
            recordWriter: records,
            clock: clock
        )
    }

    func deliverWebhook(event: String, roomName: String, identity: String?) async throws {
        await media.enqueueWebhookEvent(LiveKitWebhookEvent(
            kind: LiveKitWebhookEvent.EventKind(rawValue: event) ?? .other,
            roomName: roomName,
            participantIdentity: identity,
            createdAtUnixSeconds: 1_700_000_000
        ))
        try await service.handleLiveKitWebhook(authorizationHeader: "Bearer test", body: Data("{}".utf8))
    }
}

private actor InMemoryCallSessionStore: CallSessionStore {
    private var friendRooms: [RoomID: (UserID, UserID)] = [:]
    private var blockedRooms: Set<RoomID> = []
    private var sessions: [CallID: StoredCallSession] = [:]

    func configureFriends(roomID: RoomID, userA: UserID, userB: UserID) {
        friendRooms[roomID] = (userA, userB)
        blockedRooms.remove(roomID)
    }

    func setBlocked(roomID: RoomID) {
        blockedRooms.insert(roomID)
    }

    func validateDirectCallEligibility(roomID: RoomID, callerUserID: UserID, callerDeviceID: DeviceID, now: Date) async throws -> UserID {
        guard !blockedRooms.contains(roomID), let (a, b) = friendRooms[roomID] else {
            throw CallControlError.permissionDenied
        }
        if a == callerUserID { return b }
        if b == callerUserID { return a }
        throw CallControlError.permissionDenied
    }

    func createOrMergeDirectCall(
        callID: CallID, clientCallID: ClientCallID, roomID: RoomID,
        callerUserID: UserID, callerDeviceID: DeviceID, calleeUserID: UserID,
        kind: CallKind, ringDeadlineAt: Date, now: Date
    ) async throws -> CallCreateStoreResult {
        if let existing = sessions.values.first(where: { $0.callerUserID == callerUserID && $0.clientCallID == clientCallID }) {
            return .created(session: existing, peerUserID: calleeUserID, isReplay: true)
        }
        if let active = sessions.values.first(where: { $0.roomID == roomID && $0.state != .ended }) {
            if active.state == .ringing && active.callerUserID == calleeUserID {
                let mergedKind: CallKind = (active.currentKind == .video || kind == .video) ? .video : .audio
                let updatedParticipants = active.participants.map { p -> CallParticipantSnapshot in
                    if p.userID == callerUserID {
                        return CallParticipantSnapshot(userID: p.userID, role: p.role, state: .accepted, activeDeviceID: callerDeviceID)
                    }
                    return p
                }
                let updated = StoredCallSession(
                    callID: active.callID, clientCallID: active.clientCallID, roomID: active.roomID,
                    topology: active.topology, callerUserID: active.callerUserID, callerDeviceID: active.callerDeviceID,
                    initialKind: active.initialKind, currentKind: mergedKind, state: .connecting, endReason: nil,
                    livekitRoomName: active.livekitRoomName,
                    ringDeadlineAt: now.addingTimeInterval(TimeInterval(CallTimingPolicy.connectTimeoutMilliseconds) / 1_000),
                    answeredAt: now, connectedAt: nil, endedAt: nil, recordMessageID: active.recordMessageID,
                    createdAt: active.createdAt, participants: updatedParticipants
                )
                sessions[updated.callID] = updated
                return .mergedFromGlare(
                    winningSession: updated,
                    originalCallerUserID: active.callerUserID,
                    originalCallerDeviceID: active.callerDeviceID,
                    joiningUserID: callerUserID,
                    joiningDeviceID: callerDeviceID
                )
            }
            throw CallControlError.busy
        }
        let busyUsers = Set(sessions.values.filter { $0.state != .ended }.flatMap { $0.participants.map(\.userID) })
        if busyUsers.contains(callerUserID) || busyUsers.contains(calleeUserID) {
            throw CallControlError.busy
        }
        let session = StoredCallSession(
            callID: callID, clientCallID: clientCallID, roomID: roomID, topology: .direct,
            callerUserID: callerUserID, callerDeviceID: callerDeviceID,
            initialKind: kind, currentKind: kind, state: .ringing, endReason: nil,
            livekitRoomName: "call_\(callID.rawValue.lowercased())",
            ringDeadlineAt: ringDeadlineAt, answeredAt: nil, connectedAt: nil, endedAt: nil,
            recordMessageID: nil, createdAt: now,
            participants: [
                CallParticipantSnapshot(userID: callerUserID, role: .caller, state: .accepted, activeDeviceID: callerDeviceID),
                CallParticipantSnapshot(userID: calleeUserID, role: .callee, state: .invited, activeDeviceID: nil),
            ]
        )
        sessions[callID] = session
        return .created(session: session, peerUserID: calleeUserID, isReplay: false)
    }

    func acceptCall(callID: CallID, calleeUserID: UserID, calleeDeviceID: DeviceID, connectDeadlineAt: Date, now: Date) async throws -> CallAcceptStoreResult {
        guard let session = sessions[callID] else { throw CallControlError.callNotFound }
        guard let callee = session.participants.first(where: { $0.userID == calleeUserID && $0.role == .callee }) else {
            throw CallControlError.notParticipant
        }
        if session.state == .connecting || session.state == .active {
            if let winner = callee.activeDeviceID, winner != calleeDeviceID {
                return .alreadyAnsweredElsewhere(callID: callID, roomID: session.roomID, handledByDeviceID: winner)
            }
            return .accepted(session: session, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID)
        }
        guard session.state == .ringing else { throw CallControlError.invalidState }
        let updatedParticipants = session.participants.map { p in
            p.userID == calleeUserID
                ? CallParticipantSnapshot(userID: p.userID, role: p.role, state: .accepted, activeDeviceID: calleeDeviceID)
                : p
        }
        let updated = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: session.currentKind, state: .connecting, endReason: nil,
            livekitRoomName: session.livekitRoomName, ringDeadlineAt: connectDeadlineAt,
            answeredAt: now, connectedAt: nil, endedAt: nil, recordMessageID: session.recordMessageID,
            createdAt: session.createdAt, participants: updatedParticipants
        )
        sessions[callID] = updated
        return .accepted(session: updated, callerUserID: updated.callerUserID, callerDeviceID: updated.callerDeviceID)
    }

    func rejectCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult {
        try finalize(callID: callID, reason: .rejected, now: now)
    }

    func cancelCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult {
        try finalize(callID: callID, reason: .cancelled, now: now)
    }

    func hangupCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult {
        guard let session = sessions[callID] else { throw CallControlError.callNotFound }
        guard session.participants.contains(where: { $0.userID == actorUserID }) else { throw CallControlError.notParticipant }
        let reason: CallEndReason = switch session.state {
        case .ringing: session.callerUserID == actorUserID ? .cancelled : .rejected
        case .connecting: session.connectedAt == nil ? .failed : .completed
        case .active: .completed
        case .ended: session.endReason ?? .completed
        }
        return try finalize(callID: callID, reason: reason, now: now)
    }

    func markParticipantJoined(livekitRoomName: String, userID: UserID, deviceID: DeviceID?, now: Date) async throws -> StoredCallSession? {
        guard let session = sessions.values.first(where: { $0.livekitRoomName == livekitRoomName }), session.state != .ended else {
            return nil
        }
        let updatedParticipants = session.participants.map { p in
            p.userID == userID
                ? CallParticipantSnapshot(userID: p.userID, role: p.role, state: .joined, activeDeviceID: deviceID ?? p.activeDeviceID)
                : p
        }
        let joinedCount = updatedParticipants.filter { $0.state == .joined }.count
        let nextState: CallState = joinedCount >= 2 ? .active : session.state
        let nextConnectedAt = (nextState == .active) ? (session.connectedAt ?? now) : session.connectedAt
        let updated = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: session.currentKind, state: nextState, endReason: nil,
            livekitRoomName: session.livekitRoomName, ringDeadlineAt: session.ringDeadlineAt,
            answeredAt: session.answeredAt, connectedAt: nextConnectedAt, endedAt: nil,
            recordMessageID: session.recordMessageID, createdAt: session.createdAt, participants: updatedParticipants
        )
        sessions[updated.callID] = updated
        return updated
    }

    func markParticipantLeft(livekitRoomName: String, userID: UserID, now: Date) async throws -> CallFinalizeStoreResult? {
        guard let session = sessions.values.first(where: { $0.livekitRoomName == livekitRoomName }) else { return nil }
        return try finalize(callID: session.callID, reason: session.connectedAt != nil ? .completed : .failed, now: now)
    }

    func finalizeRoomFinished(livekitRoomName: String, now: Date) async throws -> CallFinalizeStoreResult? {
        guard let session = sessions.values.first(where: { $0.livekitRoomName == livekitRoomName }) else { return nil }
        return try finalize(callID: session.callID, reason: session.connectedAt != nil ? .completed : .failed, now: now)
    }

    func requestMediaUpgrade(callID: CallID, requesterUserID: UserID, targetKind: CallKind, expiresAt: Date, now: Date) async throws -> StoredCallSession {
        guard let session = sessions[callID] else { throw CallControlError.callNotFound }
        let updated = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: session.currentKind, state: session.state, endReason: nil,
            livekitRoomName: session.livekitRoomName, ringDeadlineAt: session.ringDeadlineAt,
            answeredAt: session.answeredAt, connectedAt: session.connectedAt, endedAt: nil,
            pendingUpgradeRequesterUserID: requesterUserID, pendingUpgradeTargetKind: targetKind,
            pendingUpgradeExpiresAt: expiresAt, recordMessageID: session.recordMessageID,
            createdAt: session.createdAt, participants: session.participants
        )
        sessions[callID] = updated
        return updated
    }

    func respondMediaUpgrade(callID: CallID, responderUserID: UserID, accepted: Bool, now: Date) async throws -> (session: StoredCallSession, accepted: Bool) {
        guard let session = sessions[callID],
              let targetKind = session.pendingUpgradeTargetKind,
              let expiresAt = session.pendingUpgradeExpiresAt
        else { throw CallControlError.upgradeNotPending }
        let effective = accepted && now <= expiresAt
        let nextKind = effective ? targetKind : session.currentKind
        let updated = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: nextKind, state: session.state, endReason: nil,
            livekitRoomName: session.livekitRoomName, ringDeadlineAt: session.ringDeadlineAt,
            answeredAt: session.answeredAt, connectedAt: session.connectedAt, endedAt: nil,
            recordMessageID: session.recordMessageID, createdAt: session.createdAt, participants: session.participants
        )
        sessions[callID] = updated
        return (updated, effective)
    }

    func downgradeMedia(callID: CallID, actorUserID: UserID, targetKind: CallKind, now: Date) async throws -> StoredCallSession {
        guard let session = sessions[callID] else { throw CallControlError.callNotFound }
        let updated = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: targetKind, state: session.state, endReason: nil,
            livekitRoomName: session.livekitRoomName, ringDeadlineAt: session.ringDeadlineAt,
            answeredAt: session.answeredAt, connectedAt: session.connectedAt, endedAt: nil,
            recordMessageID: session.recordMessageID, createdAt: session.createdAt, participants: session.participants
        )
        sessions[callID] = updated
        return updated
    }

    func loadCallForGrantRenew(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID, now: Date) async throws -> StoredCallSession {
        guard let session = sessions[callID] else { throw CallControlError.callNotFound }
        if blockedRooms.contains(session.roomID) || friendRooms[session.roomID] == nil {
            throw CallControlError.permissionDenied
        }
        return session
    }

    func loadActiveCall(for userID: UserID, now: Date) async throws -> StoredCallSession? {
        sessions.values.first { $0.state != .ended && $0.participants.contains(where: { $0.userID == userID }) }
    }

    func loadExpiredConnectingCalls(now: Date, limit: Int) async throws -> [StoredCallSession] {
        Array(sessions.values.filter { $0.state == .connecting && $0.ringDeadlineAt <= now }.prefix(limit))
    }

    func promoteConnectingCallToActive(callID: CallID, now: Date) async throws -> StoredCallSession? {
        guard let session = sessions[callID] else { return nil }
        guard session.state == .connecting else { return session.state == .active ? session : nil }
        let connectedAt = session.connectedAt ?? session.answeredAt ?? now
        let updatedParticipants = session.participants.map { p in
            p.state == .accepted
                ? CallParticipantSnapshot(userID: p.userID, role: p.role, state: .joined, activeDeviceID: p.activeDeviceID)
                : p
        }
        let updated = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: session.currentKind, state: .active, endReason: nil,
            livekitRoomName: session.livekitRoomName, ringDeadlineAt: session.ringDeadlineAt,
            answeredAt: session.answeredAt, connectedAt: connectedAt, endedAt: nil,
            pendingUpgradeRequesterUserID: session.pendingUpgradeRequesterUserID,
            pendingUpgradeTargetKind: session.pendingUpgradeTargetKind,
            pendingUpgradeExpiresAt: session.pendingUpgradeExpiresAt,
            recordMessageID: session.recordMessageID, createdAt: session.createdAt, participants: updatedParticipants
        )
        sessions[callID] = updated
        return updated
    }

    func reapExpiredCalls(now: Date, limit: Int) async throws -> [CallFinalizeStoreResult] {
        let expired = sessions.values.filter { ($0.state == .ringing || $0.state == .connecting) && $0.ringDeadlineAt <= now }.prefix(limit)
        var results: [CallFinalizeStoreResult] = []
        for session in expired {
            let reason: CallEndReason = session.state == .ringing ? .missed : .failed
            results.append(try finalize(callID: session.callID, reason: reason, now: now))
        }
        return results
    }

    func reapIneligibleActiveCalls(now: Date, limit: Int) async throws -> [CallFinalizeStoreResult] {
        let ineligible = sessions.values.filter {
            $0.state != .ended && (blockedRooms.contains($0.roomID) || friendRooms[$0.roomID] == nil)
        }.prefix(limit)
        var results: [CallFinalizeStoreResult] = []
        for session in ineligible {
            let reason: CallEndReason = session.state == .active ? .completed : .cancelled
            results.append(try finalize(callID: session.callID, reason: reason, now: now))
        }
        return results
    }

    func loadActiveCallsForMediaReconciliation(olderThan: Date, limit: Int) async throws -> [StoredCallSession] {
        Array(sessions.values.filter {
            $0.state == .active && ($0.connectedAt ?? $0.createdAt) <= olderThan
        }.prefix(limit))
    }

    func claimAndRecordMessageID(callID: CallID, messageID: MessageID) async throws -> Bool {
        guard let session = sessions[callID], session.recordMessageID == nil else { return false }
        sessions[callID] = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: session.currentKind, state: session.state,
            endReason: session.endReason, livekitRoomName: session.livekitRoomName,
            ringDeadlineAt: session.ringDeadlineAt, answeredAt: session.answeredAt,
            connectedAt: session.connectedAt, endedAt: session.endedAt,
            recordMessageID: messageID, createdAt: session.createdAt, participants: session.participants
        )
        return true
    }

    private func finalize(callID: CallID, reason: CallEndReason, now: Date) throws -> CallFinalizeStoreResult {
        guard let session = sessions[callID] else { throw CallControlError.callNotFound }
        if session.state == .ended {
            return CallFinalizeStoreResult(session: session, transitionedToEnded: false, shouldPersistCallRecord: false, endReason: session.endReason ?? reason)
        }
        let ended = StoredCallSession(
            callID: session.callID, clientCallID: session.clientCallID, roomID: session.roomID,
            topology: session.topology, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID,
            initialKind: session.initialKind, currentKind: session.currentKind, state: .ended, endReason: reason,
            livekitRoomName: session.livekitRoomName, ringDeadlineAt: session.ringDeadlineAt,
            answeredAt: session.answeredAt, connectedAt: session.connectedAt, endedAt: now,
            recordMessageID: session.recordMessageID, createdAt: session.createdAt,
            participants: session.participants.map {
                CallParticipantSnapshot(userID: $0.userID, role: $0.role, state: reason == .rejected ? .rejected : .left, activeDeviceID: $0.activeDeviceID)
            }
        )
        sessions[callID] = ended
        return CallFinalizeStoreResult(session: ended, transitionedToEnded: true, shouldPersistCallRecord: ended.recordMessageID == nil, endReason: reason)
    }
}

private final class StubCallMediaProvider: CallMediaProvider, Sendable {
    private struct State: Sendable {
        var created: [String] = []
        var deleted: [String] = []
        var missingRooms: Set<String> = []
        var participantCounts: [String: Int] = [:]
        var roomExistsError: (any Error)?
        var queuedEvents: [LiveKitWebhookEvent] = []
    }
    private let state = Mutex(State())

    func createdRooms() async -> [String] { state.withLock { $0.created } }
    func deletedRooms() async -> [String] { state.withLock { $0.deleted } }
    func setActiveParticipantCount(_ count: Int, for roomName: String) async {
        state.withLock { $0.participantCounts[roomName] = count }
    }
    func simulateRoomMissing(_ roomName: String) async {
        state.withLock { _ = $0.missingRooms.insert(roomName) }
    }
    func setRoomExistsError(_ error: (any Error)?) async {
        state.withLock { $0.roomExistsError = error }
    }
    func enqueueWebhookEvent(_ event: LiveKitWebhookEvent) async {
        state.withLock { $0.queuedEvents.append(event) }
    }

    func issueGrant(callID: CallID, roomName: String, userID: UserID, deviceID: DeviceID, ttlSeconds: Int64, now: Date) throws -> CallMediaGrant {
        CallMediaGrant(
            signalingURL: "ws://203.0.113.10:7880",
            accessToken: "jwt_\(roomName)_\(userID.rawValue)_\(deviceID.rawValue)",
            expiresAtUnixMilliseconds: Int64((now.addingTimeInterval(TimeInterval(ttlSeconds)).timeIntervalSince1970 * 1_000).rounded())
        )
    }

    func ensureRoomExists(roomName: String, emptyTimeoutSeconds: Int, departureTimeoutSeconds: Int) async throws {
        state.withLock { $0.created.append(roomName) }
    }

    func deleteRoom(roomName: String) async throws {
        state.withLock { $0.deleted.append(roomName) }
    }

    func removeParticipant(roomName: String, identity: String) async throws {}
    func roomExists(roomName: String) async throws -> Bool {
        try state.withLock { s in
            if let error = s.roomExistsError { throw error }
            return s.created.contains(roomName) && !s.deleted.contains(roomName) && !s.missingRooms.contains(roomName)
        }
    }

    func activeParticipantCount(roomName: String) async throws -> Int {
        state.withLock { s in
            guard !s.deleted.contains(roomName), !s.missingRooms.contains(roomName) else { return 0 }
            return s.participantCounts[roomName] ?? 0
        }
    }

    func verifyAndDecodeWebhook(authorizationHeader: String, body: Data, now: Date) throws -> LiveKitWebhookEvent {
        try state.withLock { s in
            guard !s.queuedEvents.isEmpty else { throw LiveKitMediaProviderError.invalidWebhookPayload }
            return s.queuedEvents.removeFirst()
        }
    }
}

private actor RecordingCallSignalDispatcher: CallSignalDispatcher {
    private var items: [CallSignalPushDirective] = []
    private var observer: (@Sendable () async -> Void)?
    func observeDispatch(_ observer: @escaping @Sendable () async -> Void) { self.observer = observer }
    func dispatch(_ directives: [CallSignalPushDirective]) async {
        items.append(contentsOf: directives)
        await observer?()
    }
    func allDirectives() -> [CallSignalPushDirective] { items }
}

private actor RecordingCallRecordWriter: CallRecordMessageWriter {
    struct Entry: Sendable { let roomID: RoomID; let record: CallRecord }
    private var entries: [Entry] = []
    func persistCallRecord(roomID: RoomID, record: CallRecord, now: Date) async throws -> MessageID {
        entries.append(Entry(roomID: roomID, record: record))
        return MessageID(uuid: UUID())
    }
    func allRecords() -> [Entry] { entries }
}

private final class StubPushEndpointListing: CallPushEndpointProviderListing, Sendable {
    private let endpoints: [PushDeviceEndpoint]
    init(endpoints: [PushDeviceEndpoint]) { self.endpoints = endpoints }
    func activeEndpoints(for userID: UserID, provider: PushEndpointProvider, now: Date) async throws -> [PushDeviceEndpoint] {
        endpoints.filter { $0.provider == provider }
    }
    func disable(_ endpoint: PushDeviceEndpoint, now: Date) async throws {}
}

private actor RecordingPushHTTPClient: PushHTTPClient {
    private var sent: [PushHTTPRequest] = []
    func execute(_ request: PushHTTPRequest) async throws -> PushHTTPResponse {
        sent.append(request)
        return PushHTTPResponse(statusCode: 200)
    }
    func requests() -> [PushHTTPRequest] { sent }
}

private struct StubAPNSAuthorizer: APNSAuthorizer {
    func authorizationValue(now: Date) throws -> String { "bearer stub-apns-jwt" }
}
