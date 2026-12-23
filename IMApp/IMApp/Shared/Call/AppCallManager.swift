import Foundation
import IMClientKit
import IMCore
import LiveKit
import Observation
#if os(iOS)
import AVFoundation
import UIKit
#endif

/// 应用级音视频通话状态与交互管理器（挂载在 `AppStore` 生命周期内，驱动全局 `CallOverlayHost`）。
@MainActor
@Observable
final class AppCallManager {
    private(set) var uiState: CallSessionUIState = .idle
    private(set) var isMinimized: Bool = false
    private(set) var peerDisplayName: String = "好友"
    private(set) var elapsedSeconds: Int = 0
    private(set) var videoQualityLabel: String?
    private(set) var toast: String?

    let rtcTransport: LiveKitRTCTransport
    let systemPresenter: any CallSystemPresenting

    private var coordinator: CallSessionCoordinator?
    private var stateObserverTask: Task<Void, Never>?
    private var signalObserverTask: Task<Void, Never>?
    private var durationTimerTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?
    #if os(iOS)
    private var backgroundObserverTask: Task<Void, Never>?
    private var foregroundObserverTask: Task<Void, Never>?
    #endif
    private var peerNameResolver: (@MainActor (UserID) -> String?)?
    private var onVoIPTokenReceived: (@MainActor (String) -> Void)?
    private var onCallDidEnd: (@MainActor () -> Void)?

    var localVideoTrack: VideoTrack? { rtcTransport.localVideoTrack }
    var remoteVideoTrack: VideoTrack? { rtcTransport.remoteVideoTrack }
    var isFullScreenPresented: Bool { uiState.isInCallOrRinging && !isMinimized }

    var formattedDuration: String {
        Self.formatDuration(elapsedSeconds)
    }

    private static func formatDuration(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let seconds = clamped % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func formatVideoQuality(width: Int32, height: Int32) -> String? {
        let shortEdge = Int(min(width, height))
        guard shortEdge > 0 else { return nil }
        if shortEdge >= 2160 { return "4K" }
        if shortEdge >= 1440 { return "2K" }
        if shortEdge >= 1000 { return "1080p" }
        if shortEdge >= 700 { return "720p" }
        if shortEdge >= 500 { return "540p" }
        if shortEdge >= 340 { return "360p" }
        return "\(shortEdge)p"
    }

    private func refreshVideoQualityLabel() {
        guard uiState.isInCallOrRinging, uiState.currentKind.isVideo else {
            if videoQualityLabel != nil { videoQualityLabel = nil }
            return
        }
        let dims = remoteVideoTrack?.dimensions ?? localVideoTrack?.dimensions
        let nextLabel = dims.flatMap { Self.formatVideoQuality(width: $0.width, height: $0.height) }
        if videoQualityLabel != nextLabel {
            videoQualityLabel = nextLabel
        }
    }

    init() {
        let transport = LiveKitRTCTransport()
        self.rtcTransport = transport
        let mode = CallSystemPresentationMode.resolve()
        #if os(iOS)
        if mode == .callKit {
            self.systemPresenter = CallKitSystemPresenter()
            transport.configureCallKitAudioManagement(enabled: true)
        } else {
            self.systemPresenter = FallbackCallSystemPresenter()
            transport.configureCallKitAudioManagement(enabled: false)
        }
        #else
        self.systemPresenter = FallbackCallSystemPresenter()
        #endif
        self.systemPresenter.delegate = self
        #if os(iOS)
        startAppLifecycleObservers()
        #endif
    }

    #if os(iOS)
    private func startAppLifecycleObservers() {
        backgroundObserverTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didEnterBackgroundNotification) {
                guard !Task.isCancelled, let self, let coord = self.coordinator else { continue }
                await coord.setCameraSuspendedForBackground(true)
            }
        }
        foregroundObserverTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.willEnterForegroundNotification) {
                guard !Task.isCancelled, let self, let coord = self.coordinator else { continue }
                await coord.setCameraSuspendedForBackground(false)
            }
        }
    }
    #endif

    func configureHooks(
        peerNameResolver: @escaping @MainActor (UserID) -> String?,
        onVoIPTokenReceived: @escaping @MainActor (String) -> Void,
        onCallDidEnd: (@MainActor () -> Void)? = nil
    ) {
        self.peerNameResolver = peerNameResolver
        self.onVoIPTokenReceived = onVoIPTokenReceived
        self.onCallDidEnd = onCallDidEnd
        systemPresenter.start()
    }

    /// 绑定当前已登录账号的实时传输连接与信令通道。
    func attachSession(
        userID: UserID,
        signaling: any CallSignalingTransport,
        connection: TLSFrameConnection
    ) {
        detachSession()
        let coord = CallSessionCoordinator(
            currentUserID: userID,
            signaling: signaling,
            rtcTransport: rtcTransport,
            audioArbitrator: AppCallAudioArbitrator()
        )
        self.coordinator = coord

        stateObserverTask = Task { [weak self] in
            let stream = await coord.stateStream()
            for await snapshot in stream {
                guard !Task.isCancelled else { break }
                self?.applyUIState(snapshot)
            }
        }

        signalObserverTask = Task { [weak self] in
            let stream = await connection.callSignalStream()
            for await push in stream {
                guard !Task.isCancelled else { break }
                await self?.handleInboundSignal(push)
            }
        }
    }

    func detachSession() {
        stateObserverTask?.cancel()
        stateObserverTask = nil
        signalObserverTask?.cancel()
        signalObserverTask = nil
        durationTimerTask?.cancel()
        durationTimerTask = nil
        clearToast()
        if uiState.isInCallOrRinging, let callID = uiState.callID {
            systemPresenter.reportCallEnded(callID: callID, reason: .cancelled)
        }
        if let coord = coordinator {
            Task { await coord.cancelOrHangupCall() }
        }
        coordinator = nil
        uiState = .idle
        isMinimized = false
        elapsedSeconds = 0
        videoQualityLabel = nil
    }

    /// 实时连接重建或 App 回到前台时向服务端对账活跃通话。
    func reconcileActiveCallOnReconnect() {
        guard let coordinator else { return }
        Task {
            await coordinator.reconcileActiveCallOnReconnect()
        }
    }

    // MARK: - User Actions

    func startCall(roomID: RoomID, peerUserID: UserID, peerName: String, kind: CallKind) {
        guard !uiState.isInCallOrRinging else { return }
        guard let coordinator else {
            showToast("当前未连接到通话服务")
            return
        }
        clearToast()
        peerDisplayName = peerName
        isMinimized = false
        Task {
            do {
                try await coordinator.startOutgoingCall(roomID: roomID, peerUserID: peerUserID, kind: kind)
            } catch {
                // 只有拨号前的权限检查失败不会产生结束状态。其余失败由状态流统一提示。
                guard self.coordinator === coordinator, !uiState.isInCallOrRinging,
                      let permission = error as? CallMediaPermissionError else { return }
                showToast(permission.message)
            }
        }
    }

    func acceptIncomingCall() {
        guard let coordinator else { return }
        isMinimized = false
        if systemPresenter.mode == .callKit,
           let callID = uiState.callID,
           systemPresenter.requestAnswerCall(callID: callID) {
            return
        }
        performAcceptIncomingCall(using: coordinator)
    }

    private func performAcceptIncomingCall(using coordinator: CallSessionCoordinator) {
        isMinimized = false
        // 接听失败也会产生带提示的结束状态。
        Task { try? await coordinator.acceptIncomingCall() }
    }

    func rejectIncomingCall() {
        guard let coordinator else { return }
        Task { await coordinator.rejectIncomingCall() }
    }

    func hangupOrCancel() {
        guard let coordinator else { return }
        Task { await coordinator.cancelOrHangupCall() }
    }

    func toggleMute() {
        guard let coordinator else { return }
        Task { await coordinator.toggleMute() }
    }

    func toggleSpeaker() {
        guard let coordinator else { return }
        Task { await coordinator.toggleSpeaker() }
    }

    func toggleCamera() {
        guard let coordinator else { return }
        Task { await coordinator.toggleCamera() }
    }

    func switchCamera() {
        guard let coordinator else { return }
        Task { await coordinator.switchCamera() }
    }

    func requestUpgradeToVideo() {
        guard let coordinator else { return }
        Task {
            do {
                try await coordinator.requestUpgradeToVideo()
            } catch {
                showToast("切换视频请求失败")
            }
        }
    }

    func respondToVideoUpgrade(accept: Bool) {
        guard let coordinator else { return }
        Task { await coordinator.respondToVideoUpgrade(accept: accept) }
    }

    func downgradeToAudio() {
        guard let coordinator else { return }
        Task { await coordinator.downgradeToAudio() }
    }

    func setMinimized(_ minimized: Bool) {
        isMinimized = minimized
    }

    // MARK: - Private State & Signaling Sync

    private func handleInboundSignal(_ push: ClientCallSignalPush) async {
        guard let coordinator else { return }
        if case .incoming(let callID, let roomID, _, let callerUserID, let kind, let deadlineMs, _) = push {
            let resolvedName = peerNameResolver?(callerUserID) ?? "好友来电"
            peerDisplayName = resolvedName
            systemPresenter.reportIncomingCall(
                SystemIncomingCallPayload(
                    callID: callID,
                    roomID: roomID,
                    callerUserID: callerUserID,
                    callerDisplayName: resolvedName,
                    kind: kind,
                    ringDeadlineUnixMilliseconds: deadlineMs
                ),
                completion: nil
            )
        }
        await coordinator.handleIncomingSignal(push)
    }

    private func applyUIState(_ next: CallSessionUIState) {
        let previous = uiState
        uiState = next

        if let peerID = next.peerUserID, let resolved = peerNameResolver?(peerID), !resolved.isEmpty {
            peerDisplayName = resolved
        }

        if next.isInCallOrRinging, !previous.isInCallOrRinging {
            clearToast()
            isMinimized = false
            elapsedSeconds = 0
            #if os(iOS)
            dismissBlockingModalPresentationIfNeeded()
            #endif
        }
        if next.isInCallOrRinging, next.isOutgoing, let callID = next.callID, previous.callID != callID {
            systemPresenter.reportOutgoingCallStarted(
                callID: callID, peerName: peerDisplayName, hasVideo: next.currentKind.isVideo
            )
        }
        if next.phase == .incomingRinging,
           previous.callID != next.callID,
           let callID = next.callID,
           let roomID = next.roomID,
           let peerID = next.peerUserID {
            // 断线重连对账恢复出来的来电补齐系统级呈现（CallKit 幂等注册或 macOS 唤起窗口）
            systemPresenter.reportIncomingCall(
                SystemIncomingCallPayload(
                    callID: callID,
                    roomID: roomID,
                    callerUserID: peerID,
                    callerDisplayName: peerDisplayName,
                    kind: next.currentKind,
                    ringDeadlineUnixMilliseconds: Int64(Date().addingTimeInterval(45).timeIntervalSince1970 * 1_000)
                ),
                completion: nil
            )
        }

        refreshVideoQualityLabel()

        if next.phase == .active && previous.phase != .active {
            if let callID = next.callID, next.isOutgoing {
                systemPresenter.reportOutgoingCallConnected(callID: callID)
            }
            startDurationTimer(connectedAt: next.connectedAt ?? Date())
        }

        if !next.isInCallOrRinging {
            durationTimerTask?.cancel()
            durationTimerTask = nil
            isMinimized = false
            videoQualityLabel = nil
        }

        if case .ended(let reason) = next.phase {
            if let callID = next.callID {
                systemPresenter.reportCallEnded(callID: callID, reason: reason)
            }
            if reason == .completed, let connectedAt = next.connectedAt {
                let exactSeconds = max(elapsedSeconds, max(0, Int(Date().timeIntervalSince(connectedAt))))
                showToast("通话时长 \(Self.formatDuration(exactSeconds))")
            } else if let banner = next.statusBannerText, !banner.isEmpty {
                showToast(banner)
            } else if reason == .failed {
                showToast("通话连接失败，请稍后重试")
            }
            if previous.isInCallOrRinging {
                onCallDidEnd?()
            }
        }

        if next.phase == .idle {
            elapsedSeconds = 0
        }
    }

    private func startDurationTimer(connectedAt: Date) {
        durationTimerTask?.cancel()
        durationTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.elapsedSeconds = max(0, Int(Date().timeIntervalSince(connectedAt)))
                self.refreshVideoQualityLabel()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    #if os(iOS)
    private func dismissBlockingModalPresentationIfNeeded() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows where window.isKeyWindow || window.windowLevel == .normal {
                if window.rootViewController?.presentedViewController != nil {
                    window.rootViewController?.dismiss(animated: false)
                }
            }
        }
    }
    #endif

    private func showToast(_ text: String) {
        toastDismissTask?.cancel()
        toast = text
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    private func clearToast() {
        toastDismissTask?.cancel()
        toastDismissTask = nil
        toast = nil
    }
}

// MARK: - CallSystemPresenterDelegate

extension AppCallManager: CallSystemPresenterDelegate {
    func systemPresenterDidReceiveVoIPToken(_ hexToken: String) {
        onVoIPTokenReceived?(hexToken)
    }

    func systemPresenterDidReceiveIncomingPush(_ payload: SystemIncomingCallPayload) {
        peerDisplayName = peerNameResolver?(payload.callerUserID) ?? payload.callerDisplayName
        guard let coordinator else { return }
        Task {
            await coordinator.stageIncomingCall(
                callID: payload.callID,
                roomID: payload.roomID,
                callerUserID: payload.callerUserID,
                kind: payload.kind,
                ringDeadlineUnixMilliseconds: payload.ringDeadlineUnixMilliseconds
            )
            // 收到 VoIP Push 后立即找服务端对账，若主叫已取消则立刻结束 CallKit
            await coordinator.reconcileActiveCallOnReconnect()
        }
    }

    func systemPresenterDidAnswerCall(_ callID: CallID) {
        guard let coordinator, uiState.callID == nil || uiState.callID == callID else { return }
        performAcceptIncomingCall(using: coordinator)
    }

    func systemPresenterDidEndCall(_ callID: CallID) {
        guard uiState.callID == nil || uiState.callID == callID else { return }
        hangupOrCancel()
    }

    func systemPresenterDidSetMuted(_ muted: Bool, for callID: CallID) {
        guard let coordinator else { return }
        Task { await coordinator.setMuted(muted) }
    }

    func systemPresenterDidActivateAudioSession() {
        rtcTransport.handleCallKitAudioSessionActivated()
    }

    func systemPresenterDidDeactivateAudioSession() {
        rtcTransport.handleCallKitAudioSessionDeactivated()
    }
}
