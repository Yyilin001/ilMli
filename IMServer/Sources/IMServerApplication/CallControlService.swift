import Foundation
import IMCore
import IMServerContracts

/// 通话控制面核心编排服务（纯应用层，零 SQL / HTTP / LiveKit SDK 直接依赖）。
///
/// 职责：
/// - 校验好友/拉黑/占线并仲裁同秒互拨（Glare）自动合并；
/// - 管理 1v1 振铃、接听、多端停振、语音↔视频升级确认与降级、续票与断线重连恢复；
/// - 仅在接听/Glare 合并后预创建 LiveKit 房间并签发 180s 短期 JWT；
/// - 处理 LiveKit Webhook 回调与 5s 巡检超时，并在终态原子幂等写入 `CallRecord` 聊天记录。
public final class CallControlService: CallControlHandling, Sendable {
    private let store: any CallSessionStore
    private let mediaProvider: any CallMediaProvider
    private let signalDispatcher: any CallSignalDispatcher
    private let recordWriter: any CallRecordMessageWriter
    private let offlinePushNotifier: any CallOfflinePushNotifier
    private let clock: @Sendable () -> Date

    public init(
        store: any CallSessionStore,
        mediaProvider: any CallMediaProvider,
        signalDispatcher: any CallSignalDispatcher,
        recordWriter: any CallRecordMessageWriter,
        offlinePushNotifier: any CallOfflinePushNotifier = NoopCallOfflinePushNotifier(),
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.mediaProvider = mediaProvider
        self.signalDispatcher = signalDispatcher
        self.recordWriter = recordWriter
        self.offlinePushNotifier = offlinePushNotifier
        self.clock = clock
    }

    public func createCall(
        roomID: RoomID,
        callerUserID: UserID,
        callerDeviceID: DeviceID,
        clientCallID: ClientCallID,
        kind: CallKind
    ) async throws -> CallCreateOutcome {
        let now = clock()
        let calleeUserID = try await store.validateDirectCallEligibility(
            roomID: roomID,
            callerUserID: callerUserID,
            callerDeviceID: callerDeviceID,
            now: now
        )
        let callID = CallID(uuid: UUID())
        let ringDeadlineAt = now.addingTimeInterval(TimeInterval(CallTimingPolicy.ringTimeoutMilliseconds) / 1_000)

        let result = try await store.createOrMergeDirectCall(
            callID: callID,
            clientCallID: clientCallID,
            roomID: roomID,
            callerUserID: callerUserID,
            callerDeviceID: callerDeviceID,
            calleeUserID: calleeUserID,
            kind: kind,
            ringDeadlineAt: ringDeadlineAt,
            now: now
        )

        switch result {
        case .created(let session, let peerUserID, let isReplay):
            let deadlineMs = unixMilliseconds(session.ringDeadlineAt)
            if !isReplay {
                let incoming = CallSignalPushDirective(
                    targetUserID: peerUserID,
                    body: .incoming(
                        callID: session.callID,
                        roomID: session.roomID,
                        topology: session.topology,
                        callerUserID: callerUserID,
                        kind: session.currentKind,
                        ringDeadlineUnixMilliseconds: deadlineMs,
                        serverCreatedAtUnixMilliseconds: unixMilliseconds(session.createdAt)
                    )
                )
                await signalDispatcher.dispatch([incoming])
                await offlinePushNotifier.notifyIncomingCall(
                    callID: session.callID,
                    roomID: session.roomID,
                    callerUserID: callerUserID,
                    calleeUserID: peerUserID,
                    kind: session.currentKind,
                    ringDeadlineAt: session.ringDeadlineAt,
                    now: now
                )
            }
            return CallCreateOutcome(
                callID: session.callID,
                roomID: session.roomID,
                topology: session.topology,
                kind: session.currentKind,
                state: session.state,
                ringDeadlineUnixMilliseconds: deadlineMs,
                mergedFromGlare: false,
                mediaGrant: nil,
                peerUserID: peerUserID
            )

        case .mergedFromGlare(
            let winningSession,
            let originalCallerUserID,
            let originalCallerDeviceID,
            let joiningUserID,
            let joiningDeviceID
        ):
            try await mediaProvider.ensureRoomExists(
                roomName: winningSession.livekitRoomName,
                emptyTimeoutSeconds: 30,
                departureTimeoutSeconds: 25
            )
            let originalGrant = try mediaProvider.issueGrant(
                callID: winningSession.callID,
                roomName: winningSession.livekitRoomName,
                userID: originalCallerUserID,
                deviceID: originalCallerDeviceID,
                ttlSeconds: CallTimingPolicy.mediaGrantTTLSeconds,
                now: now
            )
            let joiningGrant = try mediaProvider.issueGrant(
                callID: winningSession.callID,
                roomName: winningSession.livekitRoomName,
                userID: joiningUserID,
                deviceID: joiningDeviceID,
                ttlSeconds: CallTimingPolicy.mediaGrantTTLSeconds,
                now: now
            )
            let directives: [CallSignalPushDirective] = [
                CallSignalPushDirective(
                    targetUserID: originalCallerUserID,
                    targetDeviceID: originalCallerDeviceID,
                    body: .accepted(
                        callID: winningSession.callID,
                        roomID: winningSession.roomID,
                        kind: winningSession.currentKind,
                        acceptedByUserID: joiningUserID,
                        acceptedDeviceID: joiningDeviceID,
                        mediaGrant: originalGrant
                    )
                ),
                CallSignalPushDirective(
                    targetUserID: joiningUserID,
                    excludedDeviceID: joiningDeviceID,
                    body: .dismissed(
                        callID: winningSession.callID,
                        roomID: winningSession.roomID,
                        reason: .answeredElsewhere,
                        handledByDeviceID: joiningDeviceID
                    )
                ),
            ]
            await signalDispatcher.dispatch(directives)
            return CallCreateOutcome(
                callID: winningSession.callID,
                roomID: winningSession.roomID,
                topology: winningSession.topology,
                kind: winningSession.currentKind,
                state: winningSession.state,
                ringDeadlineUnixMilliseconds: unixMilliseconds(winningSession.ringDeadlineAt),
                mergedFromGlare: true,
                mediaGrant: joiningGrant,
                peerUserID: originalCallerUserID
            )
        }
    }

    public func acceptCall(
        callID: CallID,
        actorUserID: UserID,
        actorDeviceID: DeviceID
    ) async throws -> CallAcceptOutcome? {
        let now = clock()
        let connectDeadlineAt = now.addingTimeInterval(TimeInterval(CallTimingPolicy.connectTimeoutMilliseconds) / 1_000)
        let result = try await store.acceptCall(
            callID: callID,
            calleeUserID: actorUserID,
            calleeDeviceID: actorDeviceID,
            connectDeadlineAt: connectDeadlineAt,
            now: now
        )

        switch result {
        case .alreadyAnsweredElsewhere(let existingCallID, let roomID, let handledByDeviceID):
            await signalDispatcher.dispatch([
                CallSignalPushDirective(
                    targetUserID: actorUserID,
                    targetDeviceID: actorDeviceID,
                    body: .dismissed(
                        callID: existingCallID,
                        roomID: roomID,
                        reason: .answeredElsewhere,
                        handledByDeviceID: handledByDeviceID
                    )
                )
            ])
            return nil

        case .accepted(let session, let callerUserID, let callerDeviceID):
            try await mediaProvider.ensureRoomExists(
                roomName: session.livekitRoomName,
                emptyTimeoutSeconds: 30,
                departureTimeoutSeconds: 25
            )
            let calleeGrant = try mediaProvider.issueGrant(
                callID: session.callID,
                roomName: session.livekitRoomName,
                userID: actorUserID,
                deviceID: actorDeviceID,
                ttlSeconds: CallTimingPolicy.mediaGrantTTLSeconds,
                now: now
            )
            let callerGrant = try mediaProvider.issueGrant(
                callID: session.callID,
                roomName: session.livekitRoomName,
                userID: callerUserID,
                deviceID: callerDeviceID,
                ttlSeconds: CallTimingPolicy.mediaGrantTTLSeconds,
                now: now
            )
            let directives: [CallSignalPushDirective] = [
                CallSignalPushDirective(
                    targetUserID: callerUserID,
                    targetDeviceID: callerDeviceID,
                    body: .accepted(
                        callID: session.callID,
                        roomID: session.roomID,
                        kind: session.currentKind,
                        acceptedByUserID: actorUserID,
                        acceptedDeviceID: actorDeviceID,
                        mediaGrant: callerGrant
                    )
                ),
                CallSignalPushDirective(
                    targetUserID: actorUserID,
                    excludedDeviceID: actorDeviceID,
                    body: .dismissed(
                        callID: session.callID,
                        roomID: session.roomID,
                        reason: .answeredElsewhere,
                        handledByDeviceID: actorDeviceID
                    )
                ),
            ]
            await signalDispatcher.dispatch(directives)
            return CallAcceptOutcome(
                callID: session.callID,
                roomID: session.roomID,
                kind: session.currentKind,
                acceptedByUserID: actorUserID,
                acceptedDeviceID: actorDeviceID,
                mediaGrant: calleeGrant
            )
        }
    }

    public func rejectCall(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws {
        let now = clock()
        let finalized = try await store.rejectCall(callID: callID, actorUserID: actorUserID, now: now)
        await completeFinalization(finalized, endedByUserID: actorUserID, actingDeviceID: actorDeviceID, now: now)
    }

    public func cancelCall(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws {
        let now = clock()
        let finalized = try await store.cancelCall(callID: callID, actorUserID: actorUserID, now: now)
        await completeFinalization(finalized, endedByUserID: actorUserID, actingDeviceID: actorDeviceID, now: now)
    }

    public func hangupCall(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws {
        let now = clock()
        if let active = try? await store.loadActiveCall(for: actorUserID, now: now),
           active.callID == callID {
            _ = await promoteIfMediaRoomActive(active, now: now)
        }
        let finalized = try await store.hangupCall(callID: callID, actorUserID: actorUserID, now: now)
        await completeFinalization(finalized, endedByUserID: actorUserID, actingDeviceID: actorDeviceID, now: now)
    }

    public func requestMediaUpgrade(callID: CallID, actorUserID: UserID, targetKind: CallKind) async throws {
        guard targetKind == .video else { throw CallControlError.invalidRequest }
        let now = clock()
        let expiresAt = now.addingTimeInterval(TimeInterval(CallTimingPolicy.mediaUpgradeTimeoutMilliseconds) / 1_000)
        let session = try await store.requestMediaUpgrade(
            callID: callID,
            requesterUserID: actorUserID,
            targetKind: targetKind,
            expiresAt: expiresAt,
            now: now
        )
        if let peer = session.participants.first(where: { $0.userID != actorUserID }) {
            await signalDispatcher.dispatch([
                CallSignalPushDirective(
                    targetUserID: peer.userID,
                    targetDeviceID: peer.activeDeviceID,
                    body: .mediaUpgradeRequested(
                        callID: session.callID,
                        requesterUserID: actorUserID,
                        targetKind: targetKind,
                        expiresAtUnixMilliseconds: unixMilliseconds(expiresAt)
                    )
                )
            ])
        }
    }

    public func respondMediaUpgrade(callID: CallID, actorUserID: UserID, accepted: Bool) async throws {
        let now = clock()
        let (session, effectiveAccepted) = try await store.respondMediaUpgrade(
            callID: callID,
            responderUserID: actorUserID,
            accepted: accepted,
            now: now
        )
        let directives = session.participants.map { participant in
            CallSignalPushDirective(
                targetUserID: participant.userID,
                targetDeviceID: participant.activeDeviceID,
                body: .mediaUpgradeResponded(
                    callID: session.callID,
                    responderUserID: actorUserID,
                    accepted: effectiveAccepted,
                    currentKind: session.currentKind
                )
            )
        }
        await signalDispatcher.dispatch(directives)
    }

    public func downgradeMedia(callID: CallID, actorUserID: UserID, targetKind: CallKind) async throws {
        guard targetKind == .audio else { throw CallControlError.invalidRequest }
        let now = clock()
        let session = try await store.downgradeMedia(
            callID: callID,
            actorUserID: actorUserID,
            targetKind: targetKind,
            now: now
        )
        let directives = session.participants.map { participant in
            CallSignalPushDirective(
                targetUserID: participant.userID,
                targetDeviceID: participant.activeDeviceID,
                body: .mediaDowngraded(
                    callID: session.callID,
                    actorUserID: actorUserID,
                    currentKind: session.currentKind
                )
            )
        }
        await signalDispatcher.dispatch(directives)
    }

    public func renewMediaGrant(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID) async throws -> CallMediaGrant {
        let now = clock()
        let loaded = try await store.loadCallForGrantRenew(
            callID: callID,
            actorUserID: actorUserID,
            actorDeviceID: actorDeviceID,
            now: now
        )
        let session = await promoteIfMediaRoomActive(loaded, now: now)
        return try mediaProvider.issueGrant(
            callID: session.callID,
            roomName: session.livekitRoomName,
            userID: actorUserID,
            deviceID: actorDeviceID,
            ttlSeconds: CallTimingPolicy.mediaGrantTTLSeconds,
            now: now
        )
    }

    public func syncActiveCall(actorUserID: UserID, actorDeviceID: DeviceID) async throws -> CallActiveStateOutcome {
        let now = clock()
        guard let loaded = try await store.loadActiveCall(for: actorUserID, now: now) else {
            return CallActiveStateOutcome(activeCall: nil, mediaGrant: nil)
        }
        let session = await promoteIfMediaRoomActive(loaded, now: now)
        var grant: CallMediaGrant? = nil
        if (session.state == .connecting || session.state == .active),
           let me = session.participants.first(where: { $0.userID == actorUserID }),
           me.activeDeviceID == actorDeviceID {
            grant = try? mediaProvider.issueGrant(
                callID: session.callID,
                roomName: session.livekitRoomName,
                userID: actorUserID,
                deviceID: actorDeviceID,
                ttlSeconds: CallTimingPolicy.mediaGrantTTLSeconds,
                now: now
            )
        }
        return CallActiveStateOutcome(activeCall: session.toSnapshot(), mediaGrant: grant)
    }

    public func handleLiveKitWebhook(authorizationHeader: String, body: Data) async throws {
        let now = clock()
        let event = try mediaProvider.verifyAndDecodeWebhook(
            authorizationHeader: authorizationHeader,
            body: body,
            now: now
        )
        switch event.kind {
        case .participantJoined:
            guard let identity = event.participantIdentity,
                  let parsed = parseParticipantIdentity(identity)
            else { return }
            _ = try await store.markParticipantJoined(
                livekitRoomName: event.roomName,
                userID: parsed.userID,
                deviceID: parsed.deviceID,
                now: now
            )

        case .participantLeft:
            guard let identity = event.participantIdentity,
                  let parsed = parseParticipantIdentity(identity)
            else { return }
            if let finalized = try await store.markParticipantLeft(
                livekitRoomName: event.roomName,
                userID: parsed.userID,
                now: now
            ) {
                await completeFinalization(finalized, endedByUserID: parsed.userID, actingDeviceID: nil, now: now)
            }

        case .roomFinished:
            if let finalized = try await store.finalizeRoomFinished(
                livekitRoomName: event.roomName,
                now: now
            ) {
                await completeFinalization(finalized, endedByUserID: nil, actingDeviceID: nil, now: now)
            }

        case .other:
            break
        }
    }

    public func reapExpiredCalls(limit: Int = 64) async throws -> Int {
        let now = clock()
        // Webhook 未配置或延迟时，先向 LiveKit 核对已达建连时限的 connecting 房间，若双方已入房则自动推进为 active，绝不误杀正常通话。
        if let candidates = try? await store.loadExpiredConnectingCalls(now: now, limit: limit) {
            for candidate in candidates {
                _ = await promoteIfMediaRoomActive(candidate, now: now)
            }
        }
        let expired = try await store.reapExpiredCalls(now: now, limit: limit)
        for item in expired {
            await completeFinalization(item, endedByUserID: nil, actingDeviceID: nil, now: now)
        }
        let ineligible = try await store.reapIneligibleActiveCalls(now: now, limit: limit)
        for item in ineligible {
            await completeFinalization(item, endedByUserID: nil, actingDeviceID: nil, now: now)
        }
        return expired.count + ineligible.count
    }

    /// 兜底核对长期处于 `active` 的通话：若 LiveKit 侧房间已消失（如 Webhook 丢失或重启），强制结算并释放占线。
    public func reconcileStaleActiveCalls(minAgeSeconds: Int64 = 45, limit: Int = 32) async throws -> Int {
        let now = clock()
        let cutoff = now.addingTimeInterval(-TimeInterval(max(0, minAgeSeconds)))
        let candidates = try await store.loadActiveCallsForMediaReconciliation(olderThan: cutoff, limit: limit)
        var reconciled = 0
        for session in candidates {
            let exists: Bool
            do {
                exists = try await mediaProvider.roomExists(roomName: session.livekitRoomName)
            } catch {
                // LiveKit 瞬时查询失败时跳过，绝不误杀正常通话。
                continue
            }
            if !exists {
                if let finalized = try await store.finalizeRoomFinished(
                    livekitRoomName: session.livekitRoomName,
                    now: now
                ) {
                    await completeFinalization(finalized, endedByUserID: nil, actingDeviceID: nil, now: now)
                    reconciled += 1
                }
            }
        }
        return reconciled
    }

    // MARK: - Helpers

    private func promoteIfMediaRoomActive(_ session: StoredCallSession, now: Date) async -> StoredCallSession {
        guard session.state == .connecting, session.connectedAt == nil else {
            return session
        }
        guard let count = try? await mediaProvider.activeParticipantCount(roomName: session.livekitRoomName),
              count >= 2
        else {
            return session
        }
        return (try? await store.promoteConnectingCallToActive(callID: session.callID, now: now)) ?? session
    }

    private func completeFinalization(
        _ finalized: CallFinalizeStoreResult,
        endedByUserID: UserID?,
        actingDeviceID: DeviceID?,
        now: Date
    ) async {
        let session = finalized.session
        if finalized.transitionedToEnded {
            let endedAtMs = unixMilliseconds(session.endedAt ?? now)
            var directives: [CallSignalPushDirective] = []
            for participant in session.participants {
                directives.append(
                    CallSignalPushDirective(
                        targetUserID: participant.userID,
                        body: .ended(
                            callID: session.callID,
                            roomID: session.roomID,
                            reason: finalized.endReason,
                            durationMilliseconds: session.durationMilliseconds,
                            endedByUserID: endedByUserID,
                            endedAtUnixMilliseconds: endedAtMs
                        )
                    )
                )
            }
            if let actor = endedByUserID, let actingDeviceID, finalized.endReason == .rejected {
                directives.append(
                    CallSignalPushDirective(
                        targetUserID: actor,
                        excludedDeviceID: actingDeviceID,
                        body: .dismissed(
                            callID: session.callID,
                            roomID: session.roomID,
                            reason: .rejected,
                            handledByDeviceID: actingDeviceID
                        )
                    )
                )
            }
            // 先让双方收到结束原因，避免删房请求阻塞通知或触发客户端先按断线处理。
            await signalDispatcher.dispatch(directives)
            try? await mediaProvider.deleteRoom(roomName: session.livekitRoomName)

            for participant in session.participants where participant.role == .callee {
                await offlinePushNotifier.notifyCallEnded(
                    callID: session.callID,
                    roomID: session.roomID,
                    calleeUserID: participant.userID,
                    reason: finalized.endReason,
                    now: now
                )
            }
        }

        if finalized.shouldPersistCallRecord {
            let record = session.makeCallRecord(reason: finalized.endReason)
            if let messageID = try? await recordWriter.persistCallRecord(
                roomID: session.roomID,
                record: record,
                now: now
            ) {
                _ = try? await store.claimAndRecordMessageID(callID: session.callID, messageID: messageID)
            }
        }
    }

    private func parseParticipantIdentity(_ raw: String) -> (userID: UserID, deviceID: DeviceID?)? {
        let parts = raw.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard let userPart = parts.first, let userID = try? UserID(String(userPart)) else {
            return nil
        }
        let deviceID = parts.count > 1 ? (try? DeviceID(String(parts[1]))) : nil
        return (userID, deviceID)
    }

    private func unixMilliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1_000).rounded())
    }
}
