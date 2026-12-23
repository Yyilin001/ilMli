import Foundation
import IMCore

/// 客户端本地呈现阶段。
public enum CallSessionPhase: Equatable, Sendable {
    case idle
    case outgoingRinging
    case incomingRinging
    case connecting
    case active
    case reconnecting
    case ended(CallEndReason)
}

/// 待确认的语音 → 视频升级邀请。
public struct PendingMediaUpgradePrompt: Equatable, Sendable {
    public let requesterUserID: UserID
    public let targetKind: CallKind
    public let expiresAt: Date

    public init(requesterUserID: UserID, targetKind: CallKind, expiresAt: Date) {
        self.requesterUserID = requesterUserID
        self.targetKind = targetKind
        self.expiresAt = expiresAt
    }
}

/// 驱动 UI 与系统通话呈现器（CallKit / 悬浮窗）的不可变状态快照。
public struct CallSessionUIState: Equatable, Sendable {
    public let callID: CallID?
    public let roomID: RoomID?
    public let peerUserID: UserID?
    public let isOutgoing: Bool
    public let initialKind: CallKind
    public let currentKind: CallKind
    public let phase: CallSessionPhase
    public let connectedAt: Date?
    public let isMuted: Bool
    public let isSpeakerEnabled: Bool
    public let isCameraEnabled: Bool
    public let isRemoteVideoAvailable: Bool
    public let isRemoteAudioMuted: Bool
    public let isNetworkPoor: Bool
    public let pendingUpgradePrompt: PendingMediaUpgradePrompt?
    public let isAwaitingUpgradeResponse: Bool
    public let statusBannerText: String?

    public static let idle = CallSessionUIState(
        callID: nil,
        roomID: nil,
        peerUserID: nil,
        isOutgoing: false,
        initialKind: .audio,
        currentKind: .audio,
        phase: .idle,
        connectedAt: nil,
        isMuted: false,
        isSpeakerEnabled: false,
        isCameraEnabled: false,
        isRemoteVideoAvailable: false,
        isRemoteAudioMuted: false,
        isNetworkPoor: false,
        pendingUpgradePrompt: nil,
        isAwaitingUpgradeResponse: false,
        statusBannerText: nil
    )

    public var isInCallOrRinging: Bool {
        switch phase {
        case .idle, .ended: false
        case .outgoingRinging, .incomingRinging, .connecting, .active, .reconnecting: true
        }
    }
}

/// 纯 Swift 1v1 音视频通话会话状态机（位于 `IMClientKit`，不依赖 `LiveKit` 或 UIKit/AppKit）。
public actor CallSessionCoordinator {
    private let currentUserID: UserID
    private let signaling: any CallSignalingTransport
    private let rtcTransport: any RTCClientTransport
    private let audioArbitrator: any CallAudioArbitrating
    private let clock: @Sendable () -> Date

    private var state: CallSessionUIState = .idle
    private var outgoingAttempt: ClientCallID?
    private var cancelledAccepts: Set<CallID> = []
    private var currentGrant: CallMediaGrant?
    private var mediaConnectTask: Task<Void, Error>?
    private var hasRemoteParticipant = false
    private var cameraPausedForBackground = false
    private var cleanupTask: Task<Void, Never>?
    private var stateContinuations: [UUID: AsyncStream<CallSessionUIState>.Continuation] = [:]
    private var rtcEventTask: Task<Void, Never>?
    private var watchdogTask: Task<Void, Never>?
    private var upgradePromptTimeoutTask: Task<Void, Never>?

    public init(
        currentUserID: UserID,
        signaling: any CallSignalingTransport,
        rtcTransport: any RTCClientTransport,
        audioArbitrator: any CallAudioArbitrating = NoopCallAudioArbitrator(),
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.currentUserID = currentUserID
        self.signaling = signaling
        self.rtcTransport = rtcTransport
        self.audioArbitrator = audioArbitrator
        self.clock = clock
    }

    deinit {
        mediaConnectTask?.cancel()
        rtcEventTask?.cancel()
        watchdogTask?.cancel()
        upgradePromptTimeoutTask?.cancel()
    }

    public func currentState() -> CallSessionUIState {
        state
    }

    public func stateStream() -> AsyncStream<CallSessionUIState> {
        let id = UUID()
        let initial = state
        return AsyncStream { continuation in
            continuation.yield(initial)
            stateContinuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    public func startObservingRTCEvents() {
        guard rtcEventTask == nil else { return }
        let stream = rtcTransport.events
        rtcEventTask = Task { [weak self] in
            for await event in stream {
                await self?.handleRTCEvent(event)
            }
        }
    }

    // MARK: - User Actions

    public func startOutgoingCall(roomID: RoomID, peerUserID: UserID, kind: CallKind) async throws {
        guard !state.isInCallOrRinging, outgoingAttempt == nil else { return }
        let clientCallID = ClientCallID(uuid: UUID())
        outgoingAttempt = clientCallID
        defer {
            if outgoingAttempt == clientCallID { outgoingAttempt = nil }
        }
        // 本机无法通话时不发邀请，避免对方收到一通无人能接通的来电。
        try await rtcTransport.prepareMedia(for: kind)
        try Task.checkCancellation()
        await cleanupTask?.value
        guard outgoingAttempt == clientCallID, !state.isInCallOrRinging else { return }
        startObservingRTCEvents()
        updateState(CallSessionUIState(
            callID: nil,
            roomID: roomID,
            peerUserID: peerUserID,
            isOutgoing: true,
            initialKind: kind,
            currentKind: kind,
            phase: .outgoingRinging,
            connectedAt: nil,
            isMuted: false,
            isSpeakerEnabled: kind.isVideo,
            isCameraEnabled: kind.isVideo,
            isRemoteVideoAvailable: false,
            isRemoteAudioMuted: false,
            isNetworkPoor: false,
            pendingUpgradePrompt: nil,
            isAwaitingUpgradeResponse: false,
            statusBannerText: "正在呼叫..."
        ))
        await audioArbitrator.acquireAudioForCall(isVideo: kind.isVideo)
        guard outgoingAttempt == clientCallID else { return }

        do {
            let created = try await createCallWithReconnectGrace(
                roomID: roomID,
                clientCallID: clientCallID,
                kind: kind
            )
            guard outgoingAttempt == clientCallID else {
                if created.mergedFromGlare {
                    try? await signaling.hangupCall(callID: created.callID)
                } else {
                    try? await signaling.cancelCall(callID: created.callID)
                }
                return
            }
            if created.mergedFromGlare, let grant = created.mediaGrant {
                // 同秒互拨自动合并：直接进入 connecting 并建连媒体面
                updateState(CallSessionUIState(
                    callID: created.callID,
                    roomID: created.roomID,
                    peerUserID: created.peerUserID,
                    isOutgoing: true,
                    initialKind: created.kind,
                    currentKind: created.kind,
                    phase: .connecting,
                    connectedAt: nil,
                    isMuted: false,
                    isSpeakerEnabled: created.kind.isVideo,
                    isCameraEnabled: created.kind.isVideo,
                    isRemoteVideoAvailable: false,
                    isRemoteAudioMuted: false,
                    isNetworkPoor: false,
                    pendingUpgradePrompt: nil,
                    isAwaitingUpgradeResponse: false,
                    statusBannerText: "正在连接..."
                ))
                let task = beginMediaConnection(callID: created.callID, grant: grant, kind: created.kind)
                _ = await task.result
            } else {
                updateState(CallSessionUIState(
                    callID: created.callID,
                    roomID: created.roomID,
                    peerUserID: created.peerUserID,
                    isOutgoing: true,
                    initialKind: created.kind,
                    currentKind: created.kind,
                    phase: .outgoingRinging,
                    connectedAt: nil,
                    isMuted: false,
                    isSpeakerEnabled: created.kind.isVideo,
                    isCameraEnabled: created.kind.isVideo,
                    isRemoteVideoAvailable: false,
                    isRemoteAudioMuted: false,
                    isNetworkPoor: false,
                    pendingUpgradePrompt: nil,
                    isAwaitingUpgradeResponse: false,
                    statusBannerText: "等待对方接听..."
                ))
                scheduleRingWatchdog(callID: created.callID, deadlineMs: created.ringDeadlineUnixMilliseconds)
            }
        } catch {
            guard outgoingAttempt == clientCallID else { return }
            var reason = CallEndReason.failed
            var banner: String?
            if case RealtimeTransportError.server(let code, _, _, _) = error {
                switch code {
                case "CALL_BUSY": reason = .busy
                case "CALL_PERMISSION_DENIED": banner = "仅互为好友且未拉黑的联系人可发起通话"
                case "CALL_UNAVAILABLE": banner = "服务端尚未启用音视频通话"
                default: break
                }
            } else if error is TLSFrameConnectionError {
                banner = "实时连接重连中，请稍后重试"
            }
            await finishLocally(reason: reason, banner: banner ?? bannerText(for: reason, isOutgoing: true))
            throw error
        }
    }

    /// 供 PushKit VoIP 或本地通知在 Socket 来电帧尚未抵达前预登记来电态。
    public func stageIncomingCall(
        callID: CallID,
        roomID: RoomID,
        callerUserID: UserID,
        kind: CallKind,
        ringDeadlineUnixMilliseconds: Int64
    ) async {
        await cleanupTask?.value
        guard state.callID != callID, !state.isInCallOrRinging else { return }
        outgoingAttempt = nil
        startObservingRTCEvents()
        updateState(CallSessionUIState(
            callID: callID,
            roomID: roomID,
            peerUserID: callerUserID,
            isOutgoing: false,
            initialKind: kind,
            currentKind: kind,
            phase: .incomingRinging,
            connectedAt: nil,
            isMuted: false,
            isSpeakerEnabled: kind.isVideo,
            isCameraEnabled: kind.isVideo,
            isRemoteVideoAvailable: false,
            isRemoteAudioMuted: false,
            isNetworkPoor: false,
            pendingUpgradePrompt: nil,
            isAwaitingUpgradeResponse: false,
            statusBannerText: kind.isVideo ? "邀请你视频通话" : "邀请你语音通话"
        ))
        scheduleRingWatchdog(callID: callID, deadlineMs: ringDeadlineUnixMilliseconds)
        await audioArbitrator.acquireAudioForCall(isVideo: kind.isVideo)
    }

    public func acceptIncomingCall() async throws {
        guard state.phase == .incomingRinging, let callID = state.callID else { return }
        updatePhase(.connecting, banner: "正在接通...")
        defer { cancelledAccepts.remove(callID) }

        let result: ClientCallAcceptResult?
        do {
            result = try await signaling.acceptCall(callID: callID)
        } catch {
            guard state.callID == callID, state.phase == .connecting else { return }
            await finishLocally(reason: .failed, banner: "接听失败")
            throw error
        }
        if cancelledAccepts.contains(callID) {
            if result != nil { try? await signaling.hangupCall(callID: callID) }
            return
        }
        guard state.callID == callID, state.phase == .connecting else { return }
        guard let accepted = result else {
            await finishLocally(reason: .answeredElsewhere, banner: "已在其他设备接听")
            return
        }
        // 只有抢到接听权的设备才能在权限被拒时结束整通通话。
        try await beginMediaConnection(callID: callID, grant: accepted.mediaGrant, kind: accepted.kind).value
    }

    public func rejectIncomingCall() async {
        guard state.phase == .incomingRinging else { return }
        await finishLocally(reason: .rejected, banner: "已拒绝", signal: .reject)
    }

    public func cancelOrHangupCall() async {
        switch state.phase {
        case .outgoingRinging:
            await finishLocally(reason: .cancelled, banner: "已取消", signal: .cancel)
        case .incomingRinging:
            await rejectIncomingCall()
        case .connecting where currentGrant == nil:
            // 接听请求还未返回。先关闭本机界面，等确认本机获得接听权才发送挂断。
            if let callID = state.callID { cancelledAccepts.insert(callID) }
            await finishLocally(reason: .cancelled, banner: "已取消")
        case .connecting, .active, .reconnecting:
            await finishLocally(reason: .completed, banner: "通话已结束", signal: .hangup)
        case .idle, .ended:
            outgoingAttempt = nil
        }
    }

    public func toggleMute() async {
        let next = !state.isMuted
        try? await rtcTransport.setMicrophoneMuted(next)
        updateState(withMuted: next)
    }

    public func setMuted(_ muted: Bool) async {
        guard state.isMuted != muted else { return }
        try? await rtcTransport.setMicrophoneMuted(muted)
        updateState(withMuted: muted)
    }

    public func toggleSpeaker() async {
        let next = !state.isSpeakerEnabled
        try? await rtcTransport.setSpeakerEnabled(next)
        updateState(withSpeaker: next)
    }

    public func toggleCamera() async {
        guard state.currentKind == .video else { return }
        cameraPausedForBackground = false
        let next = !state.isCameraEnabled
        try? await rtcTransport.setCameraEnabled(next)
        updateState(withCamera: next)
    }

    /// iOS 退后台自动暂停本地摄像头采集（保持语音保活并避免画面冻结），回前台后自动恢复。
    public func setCameraSuspendedForBackground(_ suspended: Bool) async {
        if suspended {
            guard state.isInCallOrRinging,
                  state.phase == .connecting || state.phase == .active || state.phase == .reconnecting,
                  state.currentKind == .video,
                  state.isCameraEnabled
            else { return }
            cameraPausedForBackground = true
            try? await rtcTransport.setCameraEnabled(false)
            updateState(withCamera: false, banner: "应用在后台，摄像头已暂停")
        } else {
            guard cameraPausedForBackground else { return }
            cameraPausedForBackground = false
            guard state.isInCallOrRinging,
                  state.phase == .connecting || state.phase == .active || state.phase == .reconnecting,
                  state.currentKind == .video,
                  !state.isCameraEnabled
            else { return }
            try? await rtcTransport.setCameraEnabled(true)
            let restoredBanner = state.statusBannerText == "应用在后台，摄像头已暂停" ? nil : state.statusBannerText
            updateState(withCamera: true, banner: restoredBanner)
        }
    }

    public func switchCamera() async {
        guard state.currentKind == .video, state.isCameraEnabled else { return }
        try? await rtcTransport.switchCamera()
    }

    public func requestUpgradeToVideo() async throws {
        guard let callID = state.callID,
              state.phase == .active,
              state.currentKind == .audio
        else { return }
        try await signaling.requestCallMediaUpgrade(callID: callID, targetKind: .video)
        updateState(withAwaitingUpgrade: true, banner: "已邀请对方开启视频...")
    }

    public func respondToVideoUpgrade(accept: Bool) async {
        upgradePromptTimeoutTask?.cancel()
        upgradePromptTimeoutTask = nil
        guard let callID = state.callID else { return }
        updateState(withUpgradePrompt: nil)
        try? await signaling.respondCallMediaUpgrade(callID: callID, accepted: accept)
        if accept {
            try? await rtcTransport.setCameraEnabled(true)
            try? await rtcTransport.setSpeakerEnabled(true)
            updateState(withCurrentKind: .video, camera: true, speaker: true, awaitingUpgrade: false, banner: nil)
        }
    }

    public func downgradeToAudio() async {
        guard let callID = state.callID, state.currentKind == .video else { return }
        cameraPausedForBackground = false
        try? await signaling.downgradeCallMedia(callID: callID, targetKind: .audio)
        try? await rtcTransport.setCameraEnabled(false)
        updateState(withCurrentKind: .audio, camera: false, speaker: state.isSpeakerEnabled, awaitingUpgrade: false, banner: "已切换为语音通话")
    }

    // MARK: - Inbound Signaling Push Handling

    public func handleIncomingSignal(_ push: ClientCallSignalPush) async {
        switch push {
        case .incoming(let callID, let roomID, _, let callerUserID, let kind, let ringDeadlineMs, _):
            await stageIncomingCall(
                callID: callID,
                roomID: roomID,
                callerUserID: callerUserID,
                kind: kind,
                ringDeadlineUnixMilliseconds: ringDeadlineMs
            )

        case .accepted(let callID, _, let kind, _, _, let mediaGrant):
            guard state.callID == callID, state.phase == .outgoingRinging else { return }
            updateState(withCurrentKind: kind, camera: kind.isVideo, speaker: kind.isVideo, awaitingUpgrade: false, banner: "正在连接...")
            updatePhase(.connecting, banner: "正在连接...")
            // 串行消费信令，不能让入房或系统授权弹窗阻塞后续 CallEnded。
            beginMediaConnection(callID: callID, grant: mediaGrant, kind: kind)

        case .ended(let callID, _, let reason, _, _, _):
            guard state.callID == callID, state.isInCallOrRinging else { return }
            let effectiveReason: CallEndReason =
                (reason == .failed && (state.phase == .active || state.connectedAt != nil))
                ? .completed
                : reason
            await finishLocally(
                reason: effectiveReason,
                banner: bannerText(for: effectiveReason, isOutgoing: state.isOutgoing)
            )

        case .dismissed(let callID, _, let reason, _):
            guard state.callID == callID, state.isInCallOrRinging else { return }
            await finishLocally(reason: reason, banner: reason == .answeredElsewhere ? "已在其他设备接听" : nil)

        case .mediaUpgradeRequested(let callID, let requesterUserID, let targetKind, let expiresAtMs):
            guard state.callID == callID, requesterUserID != currentUserID else { return }
            let expiresAt = Date(timeIntervalSince1970: TimeInterval(expiresAtMs) / 1_000)
            let prompt = PendingMediaUpgradePrompt(
                requesterUserID: requesterUserID,
                targetKind: targetKind,
                expiresAt: expiresAt
            )
            updateState(withUpgradePrompt: prompt)
            upgradePromptTimeoutTask?.cancel()
            upgradePromptTimeoutTask = Task { [weak self] in
                let remaining = max(1, expiresAt.timeIntervalSinceNow)
                try? await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
                await self?.clearExpiredUpgradePrompt(callID: callID)
            }

        case .mediaUpgradeResponded(let callID, _, let accepted, let currentKind):
            guard state.callID == callID else { return }
            upgradePromptTimeoutTask?.cancel()
            upgradePromptTimeoutTask = nil
            if accepted && currentKind == .video {
                try? await rtcTransport.setCameraEnabled(true)
                try? await rtcTransport.setSpeakerEnabled(true)
                updateState(withCurrentKind: .video, camera: true, speaker: true, awaitingUpgrade: false, banner: nil)
            } else {
                updateState(withAwaitingUpgrade: false, banner: accepted ? nil : "对方拒绝开启视频")
            }

        case .mediaDowngraded(let callID, _, let currentKind):
            guard state.callID == callID else { return }
            if currentKind == .audio {
                try? await rtcTransport.setCameraEnabled(false)
                updateState(withCurrentKind: .audio, camera: false, speaker: state.isSpeakerEnabled, awaitingUpgrade: false, banner: "对方已切换为语音通话")
            }
        }
    }

    /// 断线重连或 VoIP Push 唤醒后的权威对账。
    public func reconcileActiveCallOnReconnect() async {
        let previous = state
        guard let synced = try? await signaling.syncActiveCall(),
              state.callID == previous.callID, state.phase == previous.phase else { return }
        guard let active = synced.activeCall else {
            // 若本地仍以为在通话/振铃，服务端已结束 -> 立刻收起
            if state.isInCallOrRinging, state.callID != nil {
                let reason: CallEndReason =
                    (state.phase == .connecting && state.connectedAt == nil) ? .failed : .completed
                await finishLocally(reason: reason, banner: bannerText(for: reason, isOutgoing: state.isOutgoing))
            }
            return
        }
        let peerID = active.peerUserID(for: currentUserID)
        let isOutgoing = active.callerUserID == currentUserID
        switch active.state {
        case .ringing:
            if !isOutgoing && !state.isInCallOrRinging {
                let deadlineSeconds = TimeInterval(active.ringDeadlineUnixMilliseconds) / 1_000
                guard deadlineSeconds > clock().timeIntervalSince1970 else { return }
                await stageIncomingCall(
                    callID: active.callID,
                    roomID: active.roomID,
                    callerUserID: active.callerUserID,
                    kind: active.currentKind,
                    ringDeadlineUnixMilliseconds: active.ringDeadlineUnixMilliseconds
                )
            }
        case .connecting, .active:
            if let grant = synced.mediaGrant {
                if state.callID != active.callID || state.phase == .reconnecting || state.phase == .idle {
                    await cleanupTask?.value
                    guard state.callID == previous.callID, state.phase == previous.phase else { return }
                    startObservingRTCEvents()
                    currentGrant = grant
                    updateState(CallSessionUIState(
                        callID: active.callID,
                        roomID: active.roomID,
                        peerUserID: peerID,
                        isOutgoing: isOutgoing,
                        initialKind: active.initialKind,
                        currentKind: active.currentKind,
                        phase: active.state == .active ? .active : .connecting,
                        connectedAt: active.connectedAtUnixMilliseconds.map { Date(timeIntervalSince1970: TimeInterval($0) / 1_000) },
                        isMuted: state.isMuted,
                        isSpeakerEnabled: active.currentKind.isVideo,
                        isCameraEnabled: active.currentKind.isVideo,
                        isRemoteVideoAvailable: state.isRemoteVideoAvailable,
                        isRemoteAudioMuted: state.isRemoteAudioMuted,
                        isNetworkPoor: false,
                        pendingUpgradePrompt: nil,
                        isAwaitingUpgradeResponse: false,
                        statusBannerText: nil
                    ))
                    await audioArbitrator.acquireAudioForCall(isVideo: active.currentKind.isVideo)
                    guard state.callID == active.callID, state.isInCallOrRinging else { return }
                    beginMediaConnection(callID: active.callID, grant: grant, kind: active.currentKind)
                }
            }
        case .ended:
            if state.isInCallOrRinging {
                await finishLocally(reason: .completed, banner: "通话已结束")
            }
        }
    }

    public func resetToIdle() async {
        guard case .ended = state.phase else { return }
        updateState(.idle)
    }

    // MARK: - Private Media & Watchdog Helpers

    private func createCallWithReconnectGrace(
        roomID: RoomID,
        clientCallID: ClientCallID,
        kind: CallKind
    ) async throws -> ClientCallCreateResult {
        var lastError: (any Error)?
        for attempt in 0..<10 {
            do {
                return try await signaling.createCall(roomID: roomID, clientCallID: clientCallID, kind: kind)
            } catch let error as TLSFrameConnectionError {
                switch error {
                case .notConnected, .connectionClosed:
                    lastError = error
                    guard attempt < 9, outgoingAttempt == clientCallID, !Task.isCancelled else {
                        throw error
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                default:
                    throw error
                }
            }
        }
        throw lastError ?? TLSFrameConnectionError.notConnected
    }

    @discardableResult
    private func beginMediaConnection(callID: CallID, grant: CallMediaGrant, kind: CallKind) -> Task<Void, Error> {
        mediaConnectTask?.cancel()
        currentGrant = grant
        hasRemoteParticipant = false
        if state.phase == .connecting { scheduleConnectWatchdog(callID: callID) }
        let task = Task { [weak self] in
            guard let self else { return }
            try await self.connectMedia(callID: callID, grant: grant, kind: kind)
        }
        mediaConnectTask = task
        return task
    }

    private func connectMedia(callID: CallID, grant: CallMediaGrant, kind: CallKind) async throws {
        do {
            try Task.checkCancellation()
            try await rtcTransport.prepareMedia(for: kind)
            try Task.checkCancellation()
            try await rtcTransport.connect(grant: grant, initialKind: kind)
            try Task.checkCancellation()
            try? await rtcTransport.setSpeakerEnabled(kind.isVideo)
        } catch {
            guard !Task.isCancelled, state.callID == callID, state.isInCallOrRinging else { return }
            mediaConnectTask = nil
            await failMediaConnection(permission: error as? CallMediaPermissionError)
            throw error
        }
        guard !Task.isCancelled, state.callID == callID, state.isInCallOrRinging else { return }
        mediaConnectTask = nil
        markConnectedIfReady()
    }

    private func failMediaConnection(permission: CallMediaPermissionError? = nil) async {
        guard currentGrant != nil, state.isInCallOrRinging else { return }
        let banner = permission?.message ?? bannerText(for: .failed, isOutgoing: state.isOutgoing)
        await finishLocally(reason: .failed, banner: banner, signal: .hangup)
    }

    private func markConnectedIfReady() {
        // 本机连上 SFU 不代表另一端已经就绪。等待本地发布完成和对方入房，期间保留建连超时保护。
        guard mediaConnectTask == nil, hasRemoteParticipant,
              state.phase == .connecting || state.phase == .reconnecting else { return }
        watchdogTask?.cancel()
        watchdogTask = nil
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: .active, connectedAt: state.connectedAt ?? clock(), isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: false, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: nil
        ))
        let signaling = self.signaling
        Task {
            _ = try? await signaling.syncActiveCall()
        }
    }

    private func handleRTCEvent(_ event: RTCTransportEvent) async {
        guard state.isInCallOrRinging, currentGrant != nil else { return }
        switch event {
        case .connectionStateChanged(let connState):
            switch connState {
            case .connected:
                markConnectedIfReady()
            case .reconnecting:
                if state.phase == .active {
                    updatePhase(.reconnecting, banner: "网络波动，正在重连...")
                    await renewGrantIfNeeded()
                }
            case .connecting, .disconnected:
                break
            }
        case .remoteParticipantJoined:
            hasRemoteParticipant = true
            markConnectedIfReady()
        case .remoteParticipantLeft:
            hasRemoteParticipant = false
            if state.phase == .active || state.phase == .reconnecting {
                Task { [weak self] in
                    await self?.reconcileActiveCallOnReconnect()
                }
            }
        case .remoteVideoAvailabilityChanged(let available):
            updateState(withRemoteVideo: available)
        case .remoteAudioMutedChanged(let muted):
            updateState(withRemoteAudioMuted: muted)
        case .localVideoAvailabilityChanged(let available):
            updateState(withCamera: available)
        case .networkQualityChanged(let isPoor):
            updateState(withNetworkPoor: isPoor)
        case .disconnected(_, let roomDeleted):
            if roomDeleted {
                await finishLocally(
                    reason: .completed,
                    banner: bannerText(for: .completed, isOutgoing: state.isOutgoing)
                )
            } else if state.phase == .active || state.phase == .reconnecting || state.connectedAt != nil {
                // 已接通通话收到非 roomDeleted 断连时，先对账服务端状态，避免对端正常挂断误报连接失败。
                await reconcileActiveCallOnReconnect()
                if state.isInCallOrRinging, currentGrant != nil {
                    await failMediaConnection()
                }
            } else {
                await failMediaConnection()
            }
        }
    }

    private func renewGrantIfNeeded() async {
        guard let callID = state.callID, let grant = currentGrant else { return }
        if grant.expiresAt.timeIntervalSince(clock()) < 45 {
            if let renewed = try? await signaling.renewCallMediaGrant(callID: callID),
               state.callID == callID, state.phase == .reconnecting {
                currentGrant = renewed
                try? await rtcTransport.reconnect(grant: renewed)
            }
        }
    }

    private func scheduleRingWatchdog(callID: CallID, deadlineMs: Int64) {
        watchdogTask?.cancel()
        watchdogTask = Task { [weak self] in
            let remaining = max(1, TimeInterval(deadlineMs) / 1_000 - Date().timeIntervalSince1970 + 1)
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            await self?.handleRingTimeout(callID: callID)
        }
    }

    private func scheduleConnectWatchdog(callID: CallID) {
        watchdogTask?.cancel()
        watchdogTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(CallTimingPolicy.connectTimeoutMilliseconds + 1_000))
            guard !Task.isCancelled else { return }
            await self?.handleConnectTimeout(callID: callID)
        }
    }

    private func handleRingTimeout(callID: CallID) async {
        guard state.callID == callID,
              state.phase == .outgoingRinging || state.phase == .incomingRinging
        else { return }
        await finishLocally(reason: .missed, banner: state.isOutgoing ? "对方无应答" : "未接来电")
    }

    private func handleConnectTimeout(callID: CallID) async {
        guard state.callID == callID, state.phase == .connecting else { return }
        watchdogTask = nil
        await failMediaConnection()
    }

    private func clearExpiredUpgradePrompt(callID: CallID) async {
        guard state.callID == callID, state.pendingUpgradePrompt != nil else { return }
        updateState(withUpgradePrompt: nil)
    }

    private enum EndSignal {
        case cancel, reject, hangup
    }

    private func finishLocally(reason: CallEndReason, banner: String?, signal: EndSignal? = nil) async {
        guard state.isInCallOrRinging else { return }
        let callID = state.callID
        outgoingAttempt = nil
        mediaConnectTask?.cancel()
        mediaConnectTask = nil
        watchdogTask?.cancel()
        watchdogTask = nil
        upgradePromptTimeoutTask?.cancel()
        upgradePromptTimeoutTask = nil
        currentGrant = nil
        hasRemoteParticipant = false
        cameraPausedForBackground = false
        // 先发布终态。挂断回推、RTC 断开回调和迟到的授权结果都不能覆盖本机提示。
        updateState(CallSessionUIState(
            callID: state.callID,
            roomID: state.roomID,
            peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing,
            initialKind: state.initialKind,
            currentKind: state.currentKind,
            phase: .ended(reason),
            connectedAt: state.connectedAt,
            isMuted: false,
            isSpeakerEnabled: false,
            isCameraEnabled: false,
            isRemoteVideoAvailable: false,
            isRemoteAudioMuted: false,
            isNetworkPoor: false,
            pendingUpgradePrompt: nil,
            isAwaitingUpgradeResponse: false,
            statusBannerText: banner
        ))

        // 发出结束信令和释放本地资源互不等待。快速重拨只需等待上次的资源释放。
        let cleanup = Task { [rtcTransport, audioArbitrator] in
            await rtcTransport.disconnect()
            await audioArbitrator.releaseAudioAfterCall()
        }
        cleanupTask = cleanup
        if let callID, let signal {
            switch signal {
            case .cancel: try? await signaling.cancelCall(callID: callID)
            case .reject: try? await signaling.rejectCall(callID: callID)
            case .hangup: try? await signaling.hangupCall(callID: callID)
            }
        }
        await cleanup.value
    }

    private func bannerText(for reason: CallEndReason, isOutgoing: Bool) -> String {
        switch reason {
        case .completed: "通话已结束"
        case .cancelled: isOutgoing ? "已取消" : "对方已取消"
        case .rejected: isOutgoing ? "对方已拒绝" : "已拒绝"
        case .missed: isOutgoing ? "对方无应答" : "未接来电"
        case .busy: "对方正在通话中"
        case .failed: "通话连接失败，请稍后重试"
        case .answeredElsewhere: "已在其他设备接听"
        }
    }

    // MARK: - Immutable State Builders

    private func updateState(_ next: CallSessionUIState) {
        state = next
        for continuation in stateContinuations.values {
            continuation.yield(next)
        }
    }

    private func updatePhase(_ phase: CallSessionPhase, banner: String?) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: banner
        ))
    }

    private func updateState(withMuted muted: Bool) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: muted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: state.statusBannerText
        ))
    }

    private func updateState(withSpeaker speaker: Bool) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: speaker, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: state.statusBannerText
        ))
    }

    private func updateState(withCamera camera: Bool) {
        updateState(withCamera: camera, banner: state.statusBannerText)
    }

    private func updateState(withCamera camera: Bool, banner: String?) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: camera,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: banner
        ))
    }

    private func updateState(withRemoteVideo available: Bool) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: available, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: state.statusBannerText
        ))
    }

    private func updateState(withRemoteAudioMuted muted: Bool) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: muted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: state.statusBannerText
        ))
    }

    private func updateState(withNetworkPoor isPoor: Bool) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: isPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: isPoor ? "当前网络较差" : nil
        ))
    }

    private func updateState(withUpgradePrompt prompt: PendingMediaUpgradePrompt?) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: prompt,
            isAwaitingUpgradeResponse: state.isAwaitingUpgradeResponse, statusBannerText: state.statusBannerText
        ))
    }

    private func updateState(withAwaitingUpgrade awaiting: Bool, banner: String?) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: state.currentKind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: state.isSpeakerEnabled, isCameraEnabled: state.isCameraEnabled,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: state.pendingUpgradePrompt,
            isAwaitingUpgradeResponse: awaiting, statusBannerText: banner
        ))
    }

    private func updateState(withCurrentKind kind: CallKind, camera: Bool, speaker: Bool, awaitingUpgrade: Bool, banner: String?) {
        updateState(CallSessionUIState(
            callID: state.callID, roomID: state.roomID, peerUserID: state.peerUserID,
            isOutgoing: state.isOutgoing, initialKind: state.initialKind, currentKind: kind,
            phase: state.phase, connectedAt: state.connectedAt, isMuted: state.isMuted,
            isSpeakerEnabled: speaker, isCameraEnabled: camera,
            isRemoteVideoAvailable: state.isRemoteVideoAvailable, isRemoteAudioMuted: state.isRemoteAudioMuted,
            isNetworkPoor: state.isNetworkPoor, pendingUpgradePrompt: nil,
            isAwaitingUpgradeResponse: awaitingUpgrade, statusBannerText: banner
        ))
    }

    private func removeContinuation(_ id: UUID) {
        stateContinuations.removeValue(forKey: id)
    }
}
