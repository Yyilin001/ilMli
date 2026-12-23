import AVKit
import Combine
import Foundation
import IMClientKit
import IMCore
import Observation
import SwiftUI

private struct IdentifiableShareLease: Identifiable {
    let id = UUID()
    let lease: ConversationMediaFileLease
}

@MainActor
struct LocalMediaPlayerSheet: View {
    @State private var playerPath = NavigationPath()

    let downloaded: DownloadedConversationMedia?
    let kind: MediaPresentation.Kind
    var contentType: String? = nil
    let accessibilityIdentifier: String
    let onUnavailable: @MainActor (DownloadedConversationMedia) -> Void
    var localFile: (@MainActor () async throws -> DownloadedConversationMedia?)? = nil
    var stream: (@MainActor () async throws -> ResourcePlaybackSession?)? = nil
    var downloadAndReturnFile: (@MainActor () async -> DownloadedConversationMedia?)? = nil
    var onDownload: (@MainActor () -> Void)? = nil
    var prepareShare: (@MainActor () async throws -> ConversationMediaFileLease?)? = nil
    var poster: PlatformImage? = nil
    var onClose: (@MainActor () -> Void)? = nil

    @State private var playbackStarted = false
    @State private var problem: String?
    @State private var attempt = 0
    @State private var isPreparingShare = false
    @State private var shareFeedback: String?
    @State private var shareLease: IdentifiableShareLease?
    @State private var didTriggerDownload = false
    @State private var hasLocalFile = false
    @State private var isAutoDownloading = false
    @State private var didTryAutoDownloadFallback = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = LocalMediaPlayerModel()

    var body: some View {
        Group {
            if kind == .video {
                immersiveVideoBody
            } else {
                audioBody
            }
        }
        .accessibilityIdentifier(accessibilityIdentifier)
        .sheet(item: $shareLease) { item in
            LocalMediaShareSheet(lease: item.lease)
        }
        .task(id: attempt) {
            problem = nil
            playbackStarted = false
            shareFeedback = nil
            isAutoDownloading = false
            didTryAutoDownloadFallback = false
            var outcome: LocalMediaPlayerModel.PrepareOutcome = .failed
            var file = downloaded
            do {
                // A tap can beat the row's asynchronous restoration of the
                // download state. Consult the local file before opening a stream.
                if file == nil { file = try await localFile?() }
                try Task.checkCancellation()
                hasLocalFile = file != nil
                if let file {
                    outcome = await model.prepare(file, contentType: contentType)
                } else {
                    if let contentType, let session = try? await stream?() {
                        try Task.checkCancellation()
                        outcome = await model.prepareStream(session, contentType: contentType)
                    } else {
                        outcome = .failed
                    }
                    // 流式会话不可用或不支持分块时，自动在播放器内下载后直接起播，无需手动退出重下。
                    if outcome == .failed, let downloadAndReturnFile {
                        didTryAutoDownloadFallback = true
                        isAutoDownloading = true
                        let fetched = await downloadAndReturnFile()
                        isAutoDownloading = false
                        try Task.checkCancellation()
                        if let fetched {
                            file = fetched
                            hasLocalFile = true
                            outcome = await model.prepare(fetched, contentType: contentType)
                        }
                    }
                    if outcome == .failed && file == nil {
                        problem = "暂时无法在线加载视频，请检查网络后重试。"
                        return
                    }
                }
            } catch is CancellationError { return }
            catch { problem = "请检查网络连接及文件访问权限。"; return }
            guard !Task.isCancelled else { model.stop(); return }
            switch outcome {
            case .unavailable:
                if let file { onUnavailable(file) }
                close()
            case .ready:
                if scenePhase == .active { model.play() }
            case .failed: problem = "当前格式无法播放。"
            case .cancelled: break
            }
        }
        .onChange(of: model.failed) { _, failed in
            guard failed,
                  !hasLocalFile,
                  !didTryAutoDownloadFallback,
                  !playbackStarted,
                  let downloadAndReturnFile else { return }
            didTryAutoDownloadFallback = true
            isAutoDownloading = true
            Task { @MainActor in
                let fetched = await downloadAndReturnFile()
                isAutoDownloading = false
                guard let fetched else {
                    problem = "暂时无法在线加载视频，请检查网络后重试。"
                    return
                }
                hasLocalFile = true
                let outcome = await model.prepare(fetched, contentType: contentType)
                if outcome == .ready && scenePhase == .active {
                    model.play()
                } else if outcome == .failed {
                    problem = "当前格式无法播放。"
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.resume() } else { model.suspend() }
        }
        .onDisappear { model.stop() }
    }

    // MARK: - Immersive Video Player

    private var immersiveVideoBody: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if (model.failed && !isAutoDownloading) || problem != nil {
                ContentUnavailableView {
                    Label("暂时无法播放", systemImage: "play.slash")
                } description: {
                    Text(problem ?? "请重试，或下载完整文件后打开。")
                } actions: {
                    Button("重试") { attempt += 1 }
                        .buttonStyle(.borderedProminent)
                    if let onDownload {
                        Button("下载完整文件") {
                            close()
                            onDownload()
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .foregroundStyle(.white)
            } else if model.player == nil {
                ZStack {
                    if let poster { videoPoster(poster) }
                    VStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.regular)
                            .tint(.white)
                        Text(isAutoDownloading ? "正在加载视频…" : "正在准备播放…")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            } else if let player = model.player {
                DuoTabletopMediaContainer {
                    VideoPlayer(player: player)
                        .accessibilityLabel("视频播放器")
                        .overlay {
                            if let poster, !playbackStarted {
                                videoPoster(poster)
                                    .onReceive(player.publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main)) { status in
                                        if status == .playing { playbackStarted = true }
                                    }
                            }
                        }
                        .overlay {
                            if model.didFinishPlaying {
                                Button {
                                    model.replay()
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "arrow.counterclockwise")
                                            .font(.subheadline.weight(.semibold))
                                        Text("重新播放")
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .frame(minHeight: 44)
                                    .background(.ultraThinMaterial, in: Capsule())
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(.white.opacity(0.24), lineWidth: 0.75)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier(accessibilityIdentifier + ".replay")
                                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                            }
                        }
                } secondary: {
                    videoTabletopControls
                }
            }
        }
        .overlay(alignment: .top) {
            immersiveTopBar
        }
        .overlay(alignment: .bottom) {
            if let shareFeedback {
                Text(shareFeedback)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 74)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.snappy(duration: 0.22), value: model.didFinishPlaying)
        .animation(.snappy(duration: 0.22), value: shareFeedback)
        .environment(\.colorScheme, .dark)
        .duoDisableVerticalBar()
    }

    private var immersiveTopBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay {
                            Circle()
                                .strokeBorder(.white.opacity(0.20), lineWidth: 0.75)
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("完成")
                .accessibilityIdentifier(accessibilityIdentifier + ".close")

                Spacer(minLength: 8)

                if model.player != nil {
                    HStack(spacing: 6) {
                        Button {
                            model.cyclePlaybackRate()
                        } label: {
                            Text(model.formattedPlaybackRate)
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .frame(minWidth: 44, minHeight: 36)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay {
                                    Capsule()
                                        .strokeBorder(.white.opacity(0.20), lineWidth: 0.75)
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("切换倍速，当前 \(model.formattedPlaybackRate)")
                        .accessibilityIdentifier(accessibilityIdentifier + ".rate")

                        Button {
                            model.toggleMute()
                        } label: {
                            Image(systemName: model.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(model.isMuted ? .orange : .white)
                                .frame(width: 38, height: 38)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay {
                                    Circle()
                                        .strokeBorder(.white.opacity(0.20), lineWidth: 0.75)
                                }
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(model.isMuted ? "取消静音" : "静音")
                        .accessibilityIdentifier(accessibilityIdentifier + ".mute")
                    }
                }

                if !hasLocalFile, let onDownload {
                    Button {
                        didTriggerDownload = true
                        onDownload()
                        showTransientFeedback("已开始下载到本机缓存")
                    } label: {
                        Image(systemName: didTriggerDownload ? "checkmark" : "arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(didTriggerDownload ? .green : .white)
                            .frame(width: 38, height: 38)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay {
                                Circle()
                                    .strokeBorder(.white.opacity(0.20), lineWidth: 0.75)
                            }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(didTriggerDownload)
                    .accessibilityLabel(didTriggerDownload ? "已开始下载" : "下载完整视频")
                    .accessibilityIdentifier(accessibilityIdentifier + ".download")
                }

                if let prepareShare {
                    Button {
                        triggerShare(prepareShare)
                    } label: {
                        Group {
                            if isPreparingShare {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                            } else {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay {
                            Circle()
                                .strokeBorder(.white.opacity(0.20), lineWidth: 0.75)
                        }
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isPreparingShare)
                    .accessibilityLabel("保存或分享视频")
                    .accessibilityIdentifier(accessibilityIdentifier + ".share")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if model.buffering {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                    Text("缓冲中…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
            }
        }
    }

    // MARK: - Audio Player

    private var audioBody: some View {
        NavigationStack(path: $playerPath) {
            Group {
                if (model.failed && !isAutoDownloading) || problem != nil {
                    ContentUnavailableView {
                        Label("暂时无法播放", systemImage: "play.slash")
                    } description: {
                        Text(problem ?? "请重试，或下载完整文件后打开。")
                    } actions: {
                        Button("重试") { attempt += 1 }
                        if let onDownload {
                            Button("下载完整文件") {
                                close()
                                onDownload()
                            }
                        }
                    }
                } else if model.player == nil {
                    ProgressView("正在准备播放")
                } else {
                    VStack(spacing: 20) {
                        Image(systemName: "waveform")
                            .font(.system(size: 44))
                            .accessibilityHidden(true)
                        Button(model.isPlaying ? "暂停音频" : "播放音频", systemImage: model.isPlaying ? "pause.circle.fill" : "play.circle.fill") {
                            model.togglePlayback()
                        }
                        .font(.title2)
                        .disabled(model.player == nil)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityValue(model.isPlaying ? "正在播放" : "已暂停")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .overlay(alignment: .top) {
                if model.buffering { ProgressView("缓冲中").padding().background(.regularMaterial, in: Capsule()) }
            }
            .duoDisableVerticalBar()
            .platformSheetHeader("音频", surface: .plain) {
                EmptyView()
            } trailing: {
                Button("完成") { close() }
            }
        }
    }

    // MARK: - Helpers

    private func triggerShare(_ prepare: @escaping @MainActor () async throws -> ConversationMediaFileLease?) {
        guard !isPreparingShare else { return }
        isPreparingShare = true
        shareFeedback = nil
        Task { @MainActor in
            defer { isPreparingShare = false }
            do {
                guard let lease = try await prepare() else {
                    showTransientFeedback("请先等待视频下载完成后再保存或分享。")
                    return
                }
                shareLease = IdentifiableShareLease(lease: lease)
            } catch is CancellationError {
                return
            } catch {
                showTransientFeedback("无法导出视频，请稍后重试。")
            }
        }
    }

    private func showTransientFeedback(_ message: String) {
        shareFeedback = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard shareFeedback == message else { return }
            shareFeedback = nil
        }
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func videoPoster(_ image: PlatformImage) -> some View {
        Image(platformImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var videoTabletopControls: some View {
        VStack(spacing: 16) {
            Text("悬停播放控制")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            HStack(spacing: 28) {
                Button {
                    model.seek(by: -10)
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.title2)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel("快退 10 秒")

                Button {
                    model.togglePlayback()
                } label: {
                    Image(systemName: model.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 44))
                        .frame(width: 56, height: 56)
                }
                .accessibilityLabel(model.isPlaying ? "暂停视频" : "播放视频")

                Button {
                    model.seek(by: 10)
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.title2)
                        .frame(width: 48, height: 48)
                }
                .accessibilityLabel("快进 10 秒")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }
}
