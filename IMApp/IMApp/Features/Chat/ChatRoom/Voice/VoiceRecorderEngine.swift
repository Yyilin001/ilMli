import AVFoundation
import Foundation
import Observation

/// 一次已完成但尚未交给发送队列的本地录音片段。
struct RecordedVoiceClip: Equatable, Sendable {
    let fileURL: URL
    let durationMilliseconds: Int64
    let waveform: [UInt8]
}

/// 跨平台（iOS / macOS）语音录制引擎。
///
/// 使用 AAC-LC M4A（`audio/mp4`, 24kHz, mono, 32kbps）录制，兼容 `AVURLAsset`、`ffprobe`
/// 与服务端 `ResourceCapabilities`，并提供 20Hz 实时电平采样、最小时长校验、60 秒自动封口及试听能力。
@MainActor
@Observable
final class VoiceRecorderEngine: NSObject {
    enum State: Equatable {
        case idle
        case recording(locked: Bool)
        case previewing(RecordedVoiceClip)
    }

    static let minimumDurationSeconds: TimeInterval = 1.0
    static let maximumDurationSeconds: TimeInterval = 60.0
    static let countdownThresholdSeconds: TimeInterval = 10.0

    private(set) var state: State = .idle
    private(set) var elapsedSeconds: TimeInterval = 0
    private(set) var liveMeterLevels: [Float] = []
    private(set) var isPreviewPlaying = false
    private(set) var previewProgress: Double = 0
    private(set) var feedbackMessage: String?

    var onAutoComplete: (@MainActor (RecordedVoiceClip) -> Void)?

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var previewPlayer: AVAudioPlayer?
    @ObservationIgnored private var activeFileURL: URL?
    @ObservationIgnored private var meteringTask: Task<Void, Never>?
    @ObservationIgnored private var previewTimerTask: Task<Void, Never>?
    @ObservationIgnored private var allSamples: [Float] = []
    @ObservationIgnored private var startUptime: ContinuousClock.Instant?
    @ObservationIgnored private var sessionGeneration: UInt64 = 0
    @ObservationIgnored private var callAudioTask: Task<Void, Never>?

    override init() {
        super.init()
        callAudioTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .imCallDidAcquireAudio) {
                guard let self, !Task.isCancelled else { break }
                self.cancel()
            }
        }
    }

    deinit {
        callAudioTask?.cancel()
    }

    var isRecording: Bool {
        if case .recording = state { return true }
        return false
    }

    var isLockedRecording: Bool {
        if case .recording(locked: true) = state { return true }
        return false
    }

    var remainingCountdownSeconds: Int? {
        guard isRecording else { return nil }
        let remaining = Self.maximumDurationSeconds - elapsedSeconds
        guard remaining <= Self.countdownThresholdSeconds, remaining > 0 else { return nil }
        return max(1, Int(ceil(remaining)))
    }

    func startRecording(locked: Bool) async -> Bool {
        if VoiceAudioSessionCoordinator.shared.isCallActive {
            feedbackMessage = "正在通话中，暂无法录制语音消息。"
            return false
        }
        feedbackMessage = nil
        VoiceMessagePlaybackController.shared.stop()

        let granted = await VoiceAudioSessionCoordinator.requestMicrophonePermission()
        guard granted else {
            feedbackMessage = "未开启麦克风权限，请在系统设置中允许访问麦克风。"
            return false
        }

        // 若此前残留预览文件，先清理
        cleanupCurrentSession(deleteFile: true)
        sessionGeneration &+= 1
        let generation = sessionGeneration

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-voice-\(UUID().uuidString).m4a")

        // 立即切入录制态，让悬浮声波与按钮缩放动画零阻塞启动；底层 AVAudioSession 与 AVAudioRecorder 在后台线程初始化。
        self.activeFileURL = tempURL
        self.allSamples = []
        self.liveMeterLevels = Array(repeating: 0.12, count: 24)
        self.elapsedSeconds = 0
        self.startUptime = .now
        self.state = .recording(locked: locked)
        VoiceAudioSessionCoordinator.shared.onInterruptionBegan = { [weak self] in
            guard let self, self.isRecording else { return }
            if let clip = self.finishForPreviewOrSend() {
                self.state = .previewing(clip)
            }
        }

        let createdRecorder: AVAudioRecorder? = await Task.detached(priority: .userInitiated) {
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(
                    .playAndRecord,
                    mode: .default,
                    options: [.defaultToSpeaker, .allowBluetoothHFP]
                )
                try session.setActive(true, options: [])
            } catch {
                return nil
            }
            #endif

            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 24_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            guard let recorder = try? AVAudioRecorder(url: tempURL, settings: settings) else {
                return nil
            }
            recorder.isMeteringEnabled = true
            guard recorder.prepareToRecord(), recorder.record() else {
                try? FileManager.default.removeItem(at: tempURL)
                return nil
            }
            return recorder
        }.value

        // 若在后台初始化期间用户已松开/取消，则立刻停止并清理，防止录音泄漏。
        guard generation == sessionGeneration, isRecording else {
            createdRecorder?.stop()
            try? FileManager.default.removeItem(at: tempURL)
            if !isRecording {
                VoiceAudioSessionCoordinator.shared.deactivate()
            }
            return false
        }

        guard let createdRecorder else {
            cleanupCurrentSession(deleteFile: true)
            state = .idle
            elapsedSeconds = 0
            liveMeterLevels = []
            feedbackMessage = "无法启动录音，请检查麦克风设备。"
            return false
        }

        VoiceAudioSessionCoordinator.shared.markRecordingActive()
        self.recorder = createdRecorder
        self.startUptime = .now
        startMeteringLoop()
        return true
    }

    func lockRecording() {
        guard case .recording(locked: false) = state else { return }
        state = .recording(locked: true)
    }

    /// 结束当前录音并进入试听态（用于锁定录音 / macOS 暂停试听）。
    func stopToPreview() {
        guard isRecording else { return }
        if let clip = finishForPreviewOrSend() {
            state = .previewing(clip)
        }
    }

    /// 结束录音并返回可立即发送的音频片段；若时长不足 1 秒则返回 `nil` 并清理文件。
    func finishAndTakeClip() -> RecordedVoiceClip? {
        switch state {
        case .idle:
            return nil
        case .recording:
            guard let clip = finishForPreviewOrSend() else { return nil }
            state = .idle
            activeFileURL = nil
            elapsedSeconds = 0
            liveMeterLevels = []
            return clip
        case .previewing(let clip):
            stopPreviewPlayback()
            state = .idle
            activeFileURL = nil
            elapsedSeconds = 0
            liveMeterLevels = []
            return clip
        }
    }

    func cancel() {
        sessionGeneration &+= 1
        cleanupCurrentSession(deleteFile: true)
        state = .idle
        elapsedSeconds = 0
        liveMeterLevels = []
    }

    func clearFeedback() {
        feedbackMessage = nil
    }

    func reportFeedback(_ message: String) {
        feedbackMessage = message
    }

    func togglePreviewPlayback() {
        guard case .previewing(let clip) = state else { return }
        if isPreviewPlaying {
            stopPreviewPlayback()
            return
        }
        VoiceMessagePlaybackController.shared.stop()
        do {
            try VoiceAudioSessionCoordinator.shared.activatePlayback(earpiece: false)
            let player = try AVAudioPlayer(contentsOf: clip.fileURL)
            player.delegate = self
            guard player.prepareToPlay(), player.play() else {
                VoiceAudioSessionCoordinator.shared.deactivate()
                return
            }
            previewPlayer = player
            isPreviewPlaying = true
            previewProgress = 0
            previewTimerTask?.cancel()
            previewTimerTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    guard let self, let player = self.previewPlayer, player.isPlaying else { break }
                    let dur = max(0.01, player.duration)
                    self.previewProgress = min(1, max(0, player.currentTime / dur))
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
        } catch {
            VoiceAudioSessionCoordinator.shared.deactivate()
            feedbackMessage = "无法试听录音。"
        }
    }

    private func stopPreviewPlayback() {
        previewTimerTask?.cancel()
        previewTimerTask = nil
        previewPlayer?.stop()
        previewPlayer = nil
        isPreviewPlaying = false
        previewProgress = 0
        if !isRecording {
            VoiceAudioSessionCoordinator.shared.deactivate()
        }
    }

    private func finishForPreviewOrSend() -> RecordedVoiceClip? {
        sessionGeneration &+= 1
        meteringTask?.cancel()
        meteringTask = nil

        let measuredDuration: TimeInterval
        if let recorder {
            let recorderTime = recorder.currentTime
            recorder.stop()
            let wallTime = startUptime.map { elapsed(since: $0) } ?? 0
            measuredDuration = max(recorderTime, wallTime)
        } else {
            measuredDuration = 0
        }
        recorder = nil
        startUptime = nil
        VoiceAudioSessionCoordinator.shared.deactivate()

        guard let url = activeFileURL else {
            state = .idle
            return nil
        }

        guard measuredDuration >= Self.minimumDurationSeconds else {
            try? FileManager.default.removeItem(at: url)
            activeFileURL = nil
            state = .idle
            elapsedSeconds = 0
            liveMeterLevels = []
            feedbackMessage = "说话时间太短"
            return nil
        }

        let clampedDuration = min(Self.maximumDurationSeconds, measuredDuration)
        let durationMS = max(1_000, Int64((clampedDuration * 1_000).rounded()))
        let waveform = VoiceWaveformSampler.downsample(allSamples)
        return RecordedVoiceClip(
            fileURL: url,
            durationMilliseconds: durationMS,
            waveform: waveform
        )
    }

    private func startMeteringLoop() {
        meteringTask?.cancel()
        meteringTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let recorder = self.recorder, self.isRecording else { break }
                recorder.updateMeters()
                let level = VoiceWaveformSampler.normalizedLevel(fromDecibels: recorder.averagePower(forChannel: 0))
                self.allSamples.append(level)
                if self.liveMeterLevels.count >= 24 {
                    self.liveMeterLevels.removeFirst()
                }
                self.liveMeterLevels.append(level)
                let wallTime = self.startUptime.map { self.elapsed(since: $0) } ?? recorder.currentTime
                self.elapsedSeconds = max(recorder.currentTime, wallTime)

                if self.elapsedSeconds >= Self.maximumDurationSeconds {
                    if let clip = self.finishForPreviewOrSend() {
                        self.state = .idle
                        self.activeFileURL = nil
                        self.elapsedSeconds = 0
                        self.liveMeterLevels = []
                        self.onAutoComplete?(clip)
                    }
                    break
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func elapsed(since start: ContinuousClock.Instant) -> TimeInterval {
        let duration = start.duration(to: .now)
        return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    private func cleanupCurrentSession(deleteFile: Bool) {
        meteringTask?.cancel()
        meteringTask = nil
        stopPreviewPlayback()
        recorder?.stop()
        recorder = nil
        startUptime = nil
        if deleteFile, let url = activeFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        activeFileURL = nil
        allSamples = []
        VoiceAudioSessionCoordinator.shared.deactivate()
    }
}

extension VoiceRecorderEngine: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.stopPreviewPlayback()
        }
    }
}
