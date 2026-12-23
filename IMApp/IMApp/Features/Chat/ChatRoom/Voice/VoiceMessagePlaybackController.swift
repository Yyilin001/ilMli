import AVFoundation
import Foundation
import IMClientKit
import IMCore
import Observation
import UniformTypeIdentifiers

/// 全局单实例语音消息播放协调器。
///
/// 负责：
/// - 保证全 App 同一时刻仅有一条语音在播放；
/// - 统一管理 `ConversationMediaFileLease` 与临时扩展名硬链的生命周期，停播或切条立即释放；
/// - 联动 `VoiceAudioSessionCoordinator` 实现听筒/扬声器切换、贴耳自动切听筒、来电中断暂停；
/// - 维护未听标记（持久化）、本地波形缓存及接收语音自动连播下一条未听语音。
@MainActor
@Observable
final class VoiceMessagePlaybackController: NSObject {
    static let shared = VoiceMessagePlaybackController()

    private(set) var activeMessageID: String?
    private(set) var activeMediaID: MediaID?
    private(set) var isLoading = false
    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var useEarpiece = false
    private(set) var errorMessage: String?
    private(set) var playedRevision: UInt64 = 0
    private(set) var waveformRevision: UInt64 = 0

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var activeLease: ConversationMediaFileLease?
    @ObservationIgnored private var activePresentedLease: ConversationMediaFileLease?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var activeRoomID: String?
    @ObservationIgnored private var activeOnAutoAdvance: (@MainActor (String) -> Void)?
    @ObservationIgnored private var waveformTasks: [MediaID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingOutgoingWaveforms: [[UInt8]] = []

    private override init() {
        super.init()
        let coordinator = VoiceAudioSessionCoordinator.shared
        coordinator.onInterruptionBegan = { [weak self] in
            self?.pause()
        }
        coordinator.onRouteUnavailable = { [weak self] in
            self?.pause()
        }
        coordinator.onProximityChanged = { [weak self] isNear in
            self?.handleProximityChanged(isNear: isNear)
        }
    }

    var progress: Double {
        guard duration > 0.01 else { return 0 }
        return min(1, max(0, currentTime / duration))
    }

    func isPlayed(messageID: String) -> Bool {
        _ = playedRevision
        return VoiceLocalMetadataStore.shared.isPlayed(messageID: messageID)
    }

    func waveform(for mediaID: MediaID) -> [UInt8] {
        _ = waveformRevision
        return VoiceLocalMetadataStore.shared.waveform(for: mediaID)
            ?? VoiceWaveformSampler.placeholder(for: mediaID.rawValue)
    }

    /// 刚刚录制发送的语音暂存波形，待首条已提交音频消息落地后关联缓存。
    func enqueueRecentOutgoingWaveform(_ bars: [UInt8]) {
        pendingOutgoingWaveforms.append(bars)
        if pendingOutgoingWaveforms.count > 8 {
            pendingOutgoingWaveforms.removeFirst()
        }
    }

    func adoptRecentOutgoingWaveformIfNeeded(for mediaID: MediaID) {
        guard VoiceLocalMetadataStore.shared.waveform(for: mediaID) == nil,
              !pendingOutgoingWaveforms.isEmpty else { return }
        let bars = pendingOutgoingWaveforms.removeFirst()
        VoiceLocalMetadataStore.shared.saveWaveform(bars, for: mediaID)
        waveformRevision &+= 1
    }

    func cacheWaveformIfMissing(for mediaID: MediaID, from downloaded: DownloadedConversationMedia, contentType: String) {
        guard VoiceLocalMetadataStore.shared.waveform(for: mediaID) == nil,
              waveformTasks[mediaID] == nil else { return }
        let ext = Self.fileExtension(for: contentType)
        waveformTasks[mediaID] = Task { @MainActor [weak self] in
            defer { self?.waveformTasks.removeValue(forKey: mediaID) }
            do {
                let raw = try await downloaded.borrowFile()
                let presented = try? await raw.forPresentation(fileExtension: ext)
                let targetURL = presented?.fileURL ?? raw.fileURL
                let bars = await VoiceWaveformSampler.extractWaveform(from: targetURL)
                await presented?.release()
                await raw.release()
                guard !Task.isCancelled, let bars, let self else { return }
                VoiceLocalMetadataStore.shared.saveWaveform(bars, for: mediaID)
                self.waveformRevision &+= 1
            } catch {
                // 保持占位波形，不干扰正常浏览。
            }
        }
    }

    func togglePlay(
        message: ConversationMessageItem,
        media: MediaReference,
        presentation: MediaPresentation,
        store: ConversationDetailStore,
        onAutoAdvance: (@MainActor (String) -> Void)? = nil
    ) {
        errorMessage = nil
        if activeMessageID == message.id && activeMediaID == media.mediaID {
            if isLoading {
                stop()
            } else if isPlaying {
                pause()
            } else if let player {
                resume(player: player)
            } else {
                startPlayback(message: message, media: media, presentation: presentation, store: store, onAutoAdvance: onAutoAdvance)
            }
            return
        }
        startPlayback(message: message, media: media, presentation: presentation, store: store, onAutoAdvance: onAutoAdvance)
    }

    func seek(toFraction fraction: Double, for messageID: String) {
        guard activeMessageID == messageID, let player, duration > 0.01 else { return }
        let clamped = min(1, max(0, fraction))
        let target = clamped * duration
        player.currentTime = target
        currentTime = target
    }

    func setUseEarpiece(_ earpiece: Bool) {
        useEarpiece = earpiece
        guard isPlaying else { return }
        try? VoiceAudioSessionCoordinator.shared.activatePlayback(earpiece: earpiece)
    }

    func stopIfInRoom(_ roomID: String) {
        if activeRoomID == roomID {
            stop()
        }
    }

    func stopIfMatches(messageID: String) {
        if activeMessageID == messageID {
            stop()
        }
    }

    func pause() {
        progressTask?.cancel()
        progressTask = nil
        player?.pause()
        isPlaying = false
        VoiceAudioSessionCoordinator.shared.deactivate()
    }

    func stop() {
        loadTask?.cancel()
        loadTask = nil
        progressTask?.cancel()
        progressTask = nil
        player?.stop()
        player = nil
        releaseActiveLeases()
        activeMessageID = nil
        activeMediaID = nil
        activeRoomID = nil
        activeOnAutoAdvance = nil
        isLoading = false
        isPlaying = false
        currentTime = 0
        duration = 0
        VoiceAudioSessionCoordinator.shared.deactivate()
    }

    private func startPlayback(
        message: ConversationMessageItem,
        media: MediaReference,
        presentation: MediaPresentation,
        store: ConversationDetailStore,
        onAutoAdvance: (@MainActor (String) -> Void)?
    ) {
        stop()
        activeMessageID = message.id
        activeMediaID = media.mediaID
        activeRoomID = store.roomID
        activeOnAutoAdvance = onAutoAdvance
        isLoading = true
        if let ms = presentation.resourceDescriptor?.durationMilliseconds, ms > 0 {
            duration = Double(ms) / 1000.0
        }

        if !message.isOutgoing {
            VoiceLocalMetadataStore.shared.markPlayed(messageID: message.id)
            playedRevision &+= 1
        }

        let ext = Self.fileExtension(for: presentation.contentType)
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let downloaded: DownloadedConversationMedia
                if case .downloaded(let existing) = store.mediaDownloadState(for: media) {
                    downloaded = existing
                } else {
                    await store.downloadMedia(media, from: message)
                    guard !Task.isCancelled else { return }
                    guard case .downloaded(let fetched) = store.mediaDownloadState(for: media) else {
                        self.failCurrent("语音下载失败，轻点重试")
                        return
                    }
                    downloaded = fetched
                }

                try Task.checkCancellation()
                let rawLease = try await downloaded.borrowFile()
                let presentedLease = try? await rawLease.forPresentation(fileExtension: ext)
                if Task.isCancelled {
                    await presentedLease?.release()
                    await rawLease.release()
                    return
                }

                let playbackURL = presentedLease?.fileURL ?? rawLease.fileURL
                try VoiceAudioSessionCoordinator.shared.activatePlayback(earpiece: self.useEarpiece)
                let audioPlayer = try AVAudioPlayer(contentsOf: playbackURL)
                audioPlayer.delegate = self
                guard audioPlayer.prepareToPlay(), audioPlayer.play() else {
                    await presentedLease?.release()
                    await rawLease.release()
                    self.failCurrent("无法播放该语音")
                    return
                }

                self.activeLease = rawLease
                self.activePresentedLease = presentedLease
                self.player = audioPlayer
                self.duration = max(audioPlayer.duration, self.duration)
                self.currentTime = 0
                self.isLoading = false
                self.isPlaying = true
                self.startProgressLoop()

                if VoiceLocalMetadataStore.shared.waveform(for: media.mediaID) == nil {
                    self.cacheWaveformIfMissing(for: media.mediaID, from: downloaded, contentType: presentation.contentType)
                }
            } catch is CancellationError {
                return
            } catch MediaFileAccessError.unavailable {
                if case .downloaded(let existing) = store.mediaDownloadState(for: media) {
                    store.mediaFileUnavailable(existing)
                }
                self.failCurrent("语音文件已清理，请重试")
            } catch {
                self.failCurrent("无法播放语音")
            }
        }
    }

    private func resume(player: AVAudioPlayer) {
        do {
            try VoiceAudioSessionCoordinator.shared.activatePlayback(earpiece: useEarpiece)
            guard player.play() else { return }
            isPlaying = true
            startProgressLoop()
        } catch {
            errorMessage = "无法恢复播放"
        }
    }

    private func handleProximityChanged(isNear: Bool) {
        guard isPlaying, let player else { return }
        if isNear {
            try? VoiceAudioSessionCoordinator.shared.activatePlayback(earpiece: true)
            let rewind = max(0, player.currentTime - 0.8)
            player.currentTime = rewind
            currentTime = rewind
        } else if !useEarpiece {
            pause()
        }
    }

    private func startProgressLoop() {
        progressTask?.cancel()
        progressTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let player = self.player, self.isPlaying else { break }
                self.currentTime = player.currentTime
                if player.duration > 0 {
                    self.duration = player.duration
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func failCurrent(_ message: String) {
        errorMessage = message
        stop()
    }

    private func releaseActiveLeases() {
        let presented = activePresentedLease
        let raw = activeLease
        activePresentedLease = nil
        activeLease = nil
        if presented != nil || raw != nil {
            Task {
                await presented?.release()
                await raw?.release()
            }
        }
    }

    private static func fileExtension(for contentType: String) -> String {
        if let ext = UTType(mimeType: contentType)?.preferredFilenameExtension?.lowercased(), !ext.isEmpty {
            return ext
        }
        let lower = contentType.lowercased()
        if lower.contains("mp4") || lower.contains("m4a") { return "m4a" }
        if lower.contains("aac") { return "aac" }
        if lower.contains("mpeg") || lower.contains("mp3") { return "mp3" }
        if lower.contains("wav") { return "wav" }
        return "m4a"
    }
}

extension VoiceMessagePlaybackController: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let finishedID = self.activeMessageID
            let autoAdvance = self.activeOnAutoAdvance
            self.stop()
            if flag, let finishedID {
                autoAdvance?(finishedID)
            }
        }
    }
}
