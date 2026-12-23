import AVFoundation
import Foundation
import IMClientKit
import Observation
import UniformTypeIdentifiers

/// Owns the file lease and AVPlayer lifecycle for the local media player sheet.
/// The View only reacts to scene phase and renders `player`/`isPlaying`/controls.
@MainActor
@Observable
final class LocalMediaPlayerModel {
    enum PrepareOutcome: Equatable {
        case ready
        case unavailable
        case cancelled
        case failed
    }

    static let supportedPlaybackRates: [Float] = [1.0, 1.25, 1.5, 2.0]

    private(set) var player: AVPlayer?
    private(set) var isPlaying = false
    private(set) var buffering = false
    private(set) var failed = false
    private(set) var didFinishPlaying = false
    private(set) var playbackRate: Float = 1.0
    private(set) var isMuted = false

    @ObservationIgnored private var loader: MediaAssetLoader?
    @ObservationIgnored private var accessTask: Task<Void, Never>?
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private var endObserverTask: Task<Void, Never>?
    @ObservationIgnored private var resumePlaying = false
    @ObservationIgnored private var suspended = false
    @ObservationIgnored private var activatedAudioSession = false

    @ObservationIgnored
    private var lease: ConversationMediaFileLease?

    var formattedPlaybackRate: String {
        switch playbackRate {
        case 1.0: "1×"
        case 1.25: "1.25×"
        case 1.5: "1.5×"
        case 2.0: "2×"
        default: String(format: "%.2g×", playbackRate)
        }
    }

    func prepare(_ downloaded: DownloadedConversationMedia, contentType: String? = nil) async -> PrepareOutcome {
        do {
            let original = try await downloaded.borrowFile()
            let lease: ConversationMediaFileLease
            if let contentType,
               let ext = UTType(mimeType: contentType)?.preferredFilenameExtension?.lowercased(),
               !ext.isEmpty,
               let presented = try? await original.forPresentation(fileExtension: ext) {
                await original.release()
                lease = presented
            } else {
                lease = original
            }
            guard !Task.isCancelled else {
                await lease.release()
                return .cancelled
            }
            stop()
            self.lease = lease
            install(AVPlayer(url: lease.fileURL))
            return .ready
        } catch is CancellationError {
            return .cancelled
        } catch MediaFileAccessError.unavailable {
            return .unavailable
        } catch {
            return .failed
        }
    }

    func prepareStream(_ session: ResourcePlaybackSession, contentType: String) async -> PrepareOutcome {
        do {
            try Task.checkCancellation()
            let source = try MediaAssetLoader(session: session, contentType: contentType)
            stop()
            loader = source
            let item = AVPlayerItem(asset: source.asset)
            item.preferredForwardBufferDuration = 6
            install(AVPlayer(playerItem: item))
            accessTask = Task { [weak self] in
                for await _ in session.invalidated {
                    guard !Task.isCancelled else { return }
                    self?.stop()
                    self?.failed = true
                }
            }
            return .ready
        } catch {
            await session.close()
            return Task.isCancelled ? .cancelled : .failed
        }
    }

    private func install(_ player: AVPlayer) {
        self.player = player
        player.automaticallyWaitsToMinimizeStalling = true
        player.defaultRate = playbackRate
        player.isMuted = isMuted
        failed = false
        didFinishPlaying = false

        if let item = player.currentItem {
            endObserverTask = Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: .AVPlayerItemDidPlayToEndTime, object: item) {
                    guard !Task.isCancelled else { return }
                    self?.isPlaying = false
                    self?.buffering = false
                    self?.didFinishPlaying = true
                }
            }
        }

        statusTask = Task { [weak self, weak player] in
            while !Task.isCancelled {
                guard let player, let item = player.currentItem else { return }
                let playing = player.timeControlStatus == .playing
                self?.isPlaying = playing
                if playing {
                    self?.didFinishPlaying = false
                }
                self?.buffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
                if item.status == .failed || player.status == .failed {
                    self?.stop()
                    self?.failed = true
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func suspend() {
        guard !suspended else { return }
        suspended = true
        resumePlaying = player?.timeControlStatus == .playing || player?.timeControlStatus == .waitingToPlayAtSpecifiedRate
        player?.pause()
        isPlaying = false
    }

    func resume() {
        guard suspended else { return }
        suspended = false
        if resumePlaying { play() }
    }

    func play() {
        guard let player else { return }
        VoiceMessagePlaybackController.shared.stop()
        configurePlaybackAudioSessionIfNeeded()
        if didFinishPlaying {
            didFinishPlaying = false
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        } else if let item = player.currentItem, item.duration.isNumeric, item.currentTime() >= item.duration {
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.defaultRate = playbackRate
        player.play()
        isPlaying = true
    }

    func replay() {
        guard let player else { return }
        didFinishPlaying = false
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        play()
    }

    func togglePlayback() {
        guard let player else { return }
        if player.timeControlStatus != .paused {
            player.pause()
            isPlaying = false
        } else {
            play()
        }
    }

    func setPlaybackRate(_ rate: Float) {
        let clamped = Self.supportedPlaybackRates.contains(rate) ? rate : 1.0
        playbackRate = clamped
        guard let player else { return }
        player.defaultRate = clamped
        if player.timeControlStatus == .playing {
            player.rate = clamped
        }
    }

    func cyclePlaybackRate() {
        let rates = Self.supportedPlaybackRates
        let currentIndex = rates.firstIndex(of: playbackRate) ?? 0
        let next = rates[(currentIndex + 1) % rates.count]
        setPlaybackRate(next)
    }

    func toggleMute() {
        isMuted.toggle()
        player?.isMuted = isMuted
    }

    func seek(by deltaSeconds: Double) {
        guard let player else { return }
        let current = CMTimeGetSeconds(player.currentTime())
        guard current.isFinite else { return }
        let targetSeconds = max(0, current + deltaSeconds)
        let target = CMTime(seconds: targetSeconds, preferredTimescale: 600)
        didFinishPlaying = false
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stop() {
        statusTask?.cancel()
        statusTask = nil
        endObserverTask?.cancel()
        endObserverTask = nil
        accessTask?.cancel()
        accessTask = nil
        loader?.stop()
        loader = nil
        suspended = false
        resumePlaying = false
        buffering = false
        didFinishPlaying = false
        player?.pause()
        player?.currentItem?.asset.cancelLoading()
        player?.replaceCurrentItem(with: nil)
        isPlaying = false
        player = nil
        let released = lease
        lease = nil
        Task { await released?.release() }
        deactivatePlaybackAudioSessionIfNeeded()
    }

    private func configurePlaybackAudioSessionIfNeeded() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        // 不干扰正在进行的音视频通话（playAndRecord）
        guard session.category != .playAndRecord else { return }
        do {
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
            activatedAudioSession = true
        } catch {
            // 保持播放流程可用
        }
        #endif
    }

    private func deactivatePlaybackAudioSessionIfNeeded() {
        #if os(iOS)
        guard activatedAudioSession else { return }
        activatedAudioSession = false
        let session = AVAudioSession.sharedInstance()
        guard session.category == .playback else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}
