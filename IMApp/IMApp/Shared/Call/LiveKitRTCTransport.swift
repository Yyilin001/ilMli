import AVFoundation
import Foundation
import IMClientKit
import IMCore
import LiveKit
import Observation

/// `IMClientKit.RTCClientTransport` 的 LiveKit 2.21.x 原生实现。
///
/// 隔离全部 `import LiveKit` 细节，并通过 `@MainActor @Observable` 暴露本地/远端 `VideoTrack` 供 SwiftUI 渲染。
@MainActor
@Observable
final class LiveKitRTCTransport: NSObject, RTCClientTransport, @unchecked Sendable {
    private(set) var localVideoTrack: VideoTrack?
    private(set) var remoteVideoTrack: VideoTrack?

    private var room: Room?
    private let eventStreamPair = AsyncStream<RTCTransportEvent>.makeStream()
    private var isCallKitManagedAudio: Bool = false
    private var isCallKitAudioActivated: Bool = false
    private var callKitActivationWaiters: [UUID: CheckedContinuation<Void, Never>] = [:]
    private var pendingSpeakerOverride: Bool?

    nonisolated var events: AsyncStream<RTCTransportEvent> {
        eventStreamPair.stream
    }

    /// 启用 CallKit 模式时禁用 LiveKit 自动配置 `AVAudioSession`，由 `CXProviderDelegate` 统一托管音频会话生命周期。
    func configureCallKitAudioManagement(enabled: Bool) {
        isCallKitManagedAudio = enabled
        #if os(iOS)
        AudioManager.shared.audioSession.isAutomaticConfigurationEnabled = !enabled
        if enabled {
            isCallKitAudioActivated = false
            try? AudioManager.shared.setEngineAvailability(.none)
        } else {
            isCallKitAudioActivated = true
            resumeCallKitAudioWaiters()
            try? AudioManager.shared.setEngineAvailability(.default)
        }
        #endif
    }

    /// CallKit `provider(_:didActivate:)` 回调时激活 LiveKit 音频引擎，并放行等待中的开麦与外放切换。
    func handleCallKitAudioSessionActivated() {
        isCallKitAudioActivated = true
        #if os(iOS)
        try? AudioManager.shared.setEngineAvailability(.default)
        if let speaker = pendingSpeakerOverride {
            pendingSpeakerOverride = nil
            try? AVAudioSession.sharedInstance().overrideOutputAudioPort(speaker ? .speaker : .none)
        }
        #endif
        resumeCallKitAudioWaiters()
    }

    /// CallKit `provider(_:didDeactivate:)` 回调时关闭 LiveKit 音频引擎。
    func handleCallKitAudioSessionDeactivated() {
        isCallKitAudioActivated = false
        pendingSpeakerOverride = nil
        resumeCallKitAudioWaiters()
        #if os(iOS)
        try? AudioManager.shared.setEngineAvailability(.none)
        #endif
    }

    private func resumeCallKitAudioWaiters() {
        let waiters = callKitActivationWaiters.values
        callKitActivationWaiters.removeAll()
        for continuation in waiters {
            continuation.resume()
        }
    }

    /// CallKit 模式下等待 `provider(_:didActivate:)` 后再采集音频，避免与系统音频会话抢占。
    private func waitForCallKitAudioActivationIfNeeded() async throws {
        #if os(iOS)
        guard isCallKitManagedAudio, !isCallKitAudioActivated else { return }
        let waiterID = UUID()
        let timeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, let continuation = self.callKitActivationWaiters.removeValue(forKey: waiterID) else { return }
            try? AudioManager.shared.setEngineAvailability(.default)
            continuation.resume()
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                if self.isCallKitAudioActivated || !self.isCallKitManagedAudio || Task.isCancelled {
                    continuation.resume()
                } else {
                    self.callKitActivationWaiters[waiterID] = continuation
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                if let continuation = self?.callKitActivationWaiters.removeValue(forKey: waiterID) {
                    continuation.resume()
                }
            }
        }
        timeoutTask.cancel()
        try Task.checkCancellation()
        #endif
    }

    // MARK: - RTCClientTransport

    func prepareMedia(for kind: CallKind) async throws {
        guard await VoiceAudioSessionCoordinator.requestMicrophonePermission() else {
            throw CallMediaPermissionError.microphoneDenied
        }
        try Task.checkCancellation()
        guard kind.isVideo else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                throw CallMediaPermissionError.cameraDenied
            }
        default:
            throw CallMediaPermissionError.cameraDenied
        }
    }

    func connect(grant: CallMediaGrant, initialKind: CallKind) async throws {
        #if os(iOS)
        if !isCallKitManagedAudio {
            AudioManager.shared.audioSession.isAutomaticConfigurationEnabled = true
            AudioManager.shared.audioSession.isSpeakerOutputPreferred = initialKind.isVideo
        }
        #endif

        let iceServers = grant.iceServers.map { server in
            IceServer(
                urls: server.urls,
                username: server.username.isEmpty ? nil : server.username,
                credential: server.credential.isEmpty ? nil : server.credential
            )
        }
        let connectOptions = ConnectOptions(
            autoSubscribe: true,
            iceServers: iceServers
        )
        let endpoint = grant.signalingURL
        let roomOptions = RoomOptions(
            defaultCameraCaptureOptions: CameraCaptureOptions(
                position: .front,
                dimensions: .h1080_169,
                fps: 30
            ),
            defaultAudioCaptureOptions: AudioCaptureOptions(
                echoCancellation: true,
                autoGainControl: true,
                noiseSuppression: true
            ),
            defaultVideoPublishOptions: VideoPublishOptions(
                encoding: VideoParameters.presetH1080_169.encoding,
                simulcast: true
            ),
            adaptiveStream: true,
            dynacast: true
        )

        try Task.checkCancellation()
        if room != nil {
            await disconnect()
            try Task.checkCancellation()
        }
        let room = Room()
        self.room = room
        room.add(delegate: self)
        try await room.connect(
            url: endpoint,
            token: grant.accessToken,
            connectOptions: connectOptions,
            roomOptions: roomOptions
        )
        try Task.checkCancellation()
        try await waitForCallKitAudioActivationIfNeeded()
        guard self.room === room, room.connectionState != .disconnected else { return }
        do {
            try await room.localParticipant.setMicrophone(enabled: true)
            try Task.checkCancellation()
            if initialKind.isVideo {
                guard self.room === room, room.connectionState != .disconnected else { return }
                try await room.localParticipant.setCamera(enabled: true)
                try Task.checkCancellation()
            }
        } catch {
            // 若建连后发布本地轨期间对端已挂断删房，断连结果统一交由 room(_:didDisconnectWithError:) 事件处理。
            guard self.room === room, room.connectionState != .disconnected else { return }
            throw error
        }
        // 后加入的一端也要感知入房时已经在线的对方。
        for participant in room.remoteParticipants.values {
            let identity = participant.identity?.stringValue ?? ""
            eventStreamPair.continuation.yield(.remoteParticipantJoined(identity: identity))
        }
        refreshTracks()
    }

    func reconnect(grant: CallMediaGrant) async throws {
        guard let room else { return }
        try await room.connect(url: grant.signalingURL, token: grant.accessToken)
        guard self.room === room else { return }
        refreshTracks()
    }

    func disconnect() async {
        pendingSpeakerOverride = nil
        resumeCallKitAudioWaiters()
        guard let room else { return }
        self.room = nil
        room.remove(delegate: self)
        localVideoTrack = nil
        remoteVideoTrack = nil
        await room.disconnect()
    }

    func setMicrophoneMuted(_ muted: Bool) async throws {
        try await room?.localParticipant.setMicrophone(enabled: !muted)
    }

    func setCameraEnabled(_ enabled: Bool) async throws {
        try await room?.localParticipant.setCamera(enabled: enabled)
        refreshTracks()
    }

    func switchCamera() async throws {
        #if os(iOS)
        if let localTrack = room?.localParticipant.localVideoTracks.first?.track as? LocalVideoTrack,
           let capturer = localTrack.capturer as? CameraCapturer {
            _ = try await capturer.switchCameraPosition()
        }
        #endif
    }

    func setSpeakerEnabled(_ enabled: Bool) async throws {
        #if os(iOS)
        if isCallKitManagedAudio {
            guard isCallKitAudioActivated else {
                pendingSpeakerOverride = enabled
                return
            }
            try? AVAudioSession.sharedInstance().overrideOutputAudioPort(enabled ? .speaker : .none)
        } else {
            AudioManager.shared.audioSession.isSpeakerOutputPreferred = enabled
            try? AVAudioSession.sharedInstance().overrideOutputAudioPort(enabled ? .speaker : .none)
        }
        #endif
    }

    private func refreshTracks() {
        guard let room else { return }
        let localTrack = room.localParticipant.localVideoTracks.first(where: { !$0.isMuted })?.track as? VideoTrack
        self.localVideoTrack = localTrack
        let remoteTrack = room.remoteParticipants.values
            .flatMap(\.videoTracks)
            .first(where: { !$0.isMuted && $0.isSubscribed })?.track as? VideoTrack
        self.remoteVideoTrack = remoteTrack
        eventStreamPair.continuation.yield(.localVideoAvailabilityChanged(available: localTrack != nil))
        eventStreamPair.continuation.yield(.remoteVideoAvailabilityChanged(available: remoteTrack != nil))
    }
}

// MARK: - RoomDelegate

extension LiveKitRTCTransport: RoomDelegate {
    // 每次通话独立持有 Room，避免上一通排队中的回调在快速重拨时结束新通话。
    private nonisolated func receive(_ event: RTCTransportEvent? = nil, from room: Room) {
        Task { @MainActor [weak self] in
            guard let self, self.room === room else { return }
            if let event {
                self.eventStreamPair.continuation.yield(event)
                if case .networkQualityChanged = event { return }
            }
            self.refreshTracks()
        }
    }

    nonisolated func room(_ room: Room, didUpdateConnectionState connectionState: ConnectionState, from oldConnectionState: ConnectionState) {
        let mapped: RTCConnectionState
        switch connectionState {
        case .disconnected: mapped = .disconnected
        case .connecting: mapped = .connecting
        case .reconnecting: mapped = .reconnecting
        case .connected: mapped = .connected
        case .disconnecting: mapped = .disconnected
        }
        receive(.connectionStateChanged(mapped), from: room)
    }

    nonisolated func room(_ room: Room, participantDidConnect participant: RemoteParticipant) {
        let identity = participant.identity?.stringValue ?? ""
        receive(.remoteParticipantJoined(identity: identity), from: room)
    }

    nonisolated func room(_ room: Room, participantDidDisconnect participant: RemoteParticipant) {
        let identity = participant.identity?.stringValue ?? ""
        receive(.remoteParticipantLeft(identity: identity), from: room)
    }

    nonisolated func room(_ room: Room, participant: RemoteParticipant, didSubscribeTrack publication: RemoteTrackPublication) {
        receive(from: room)
    }

    nonisolated func room(_ room: Room, participant: RemoteParticipant, didUnsubscribeTrack publication: RemoteTrackPublication) {
        receive(from: room)
    }

    nonisolated func room(_ room: Room, participant: LocalParticipant, didPublishTrack publication: LocalTrackPublication) {
        receive(from: room)
    }

    nonisolated func room(_ room: Room, participant: LocalParticipant, didUnpublishTrack publication: LocalTrackPublication) {
        receive(from: room)
    }

    nonisolated func room(_ room: Room, participant: Participant, trackPublication: TrackPublication, didUpdateIsMuted isMuted: Bool) {
        if participant is RemoteParticipant, trackPublication.kind == .audio {
            receive(.remoteAudioMutedChanged(muted: isMuted), from: room)
        } else {
            receive(from: room)
        }
    }

    nonisolated func room(_ room: Room, participant: Participant, didUpdateConnectionQuality quality: ConnectionQuality) {
        if participant is LocalParticipant {
            let isPoor = (quality == .poor || quality == .lost)
            receive(.networkQualityChanged(isPoor: isPoor), from: room)
        }
    }

    nonisolated func room(_ room: Room, didDisconnectWithError error: LiveKitError?) {
        let roomDeleted = error?.type == .roomDeleted || error?.type == .participantRemoved
        receive(.disconnected(reason: error?.localizedDescription, roomDeleted: roomDeleted), from: room)
    }
}
