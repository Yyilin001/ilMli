import Foundation
import IMClientKit
import IMCore
import SwiftUI

/// 内联语音消息气泡：按时长伸缩宽度，集成播放/暂停、交互式波形进度条、时长与未听红点。
struct VoiceMessageBubble: View {
    @Bindable var store: ConversationDetailStore
    let mediaNode: MediaStateNode
    let message: ConversationMessageItem
    let media: MediaReference
    let presentation: MediaPresentation
    let identifier: String
    var playback: VoiceMessagePlaybackController = .shared

    private var isActive: Bool {
        playback.activeMessageID == message.id && playback.activeMediaID == media.mediaID
    }

    private var isPlaying: Bool {
        isActive && playback.isPlaying
    }

    private var isLoadingAudio: Bool {
        (isActive && playback.isLoading) || mediaNode.downloadState == .downloading
    }

    private var isFailed: Bool {
        mediaNode.downloadState == .failed && !isActive
    }

    private var totalSeconds: TimeInterval {
        if isActive, playback.duration > 0.1 {
            return playback.duration
        }
        if let ms = presentation.resourceDescriptor?.durationMilliseconds, ms > 0 {
            return Double(ms) / 1000.0
        }
        return 0
    }

    private var displayedDurationText: String {
        if isActive && (isPlaying || playback.currentTime > 0.05) {
            return Self.formatSeconds(playback.currentTime)
        }
        guard totalSeconds > 0 else { return "语音" }
        return Self.formatSeconds(totalSeconds)
    }

    private var isUnplayedIncoming: Bool {
        !message.isOutgoing && !message.isWithdrawn && !playback.isPlayed(messageID: message.id)
    }

    private var bubbleWidth: CGFloat {
        let clamped = min(60.0, max(1.0, totalSeconds > 0 ? totalSeconds : 4.0))
        let ratio = (clamped - 1.0) / 59.0
        return 136 + CGFloat(sqrt(ratio)) * 100
    }

    private var waveformBars: [UInt8] {
        playback.waveform(for: media.mediaID)
    }

    private var foregroundPrimary: Color {
        message.isOutgoing ? .white : .primary
    }

    private var foregroundMuted: Color {
        message.isOutgoing ? .white.opacity(0.42) : .primary.opacity(0.24)
    }

    private var accentColor: Color {
        message.isOutgoing ? .white : VisualStyle.accent
    }

    var body: some View {
        HStack(spacing: 8) {
            if !message.isOutgoing {
                bubbleBody
                if isUnplayedIncoming {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                        .accessibilityLabel("未听语音")
                        .accessibilityIdentifier(identifier + ".unplayed")
                }
            } else {
                bubbleBody
            }
        }
        .task(id: mediaNode.downloadState) {
            if message.isOutgoing {
                playback.adoptRecentOutgoingWaveformIfNeeded(for: media.mediaID)
            }
            if case .downloaded(let downloaded) = mediaNode.downloadState {
                playback.cacheWaveformIfMissing(
                    for: media.mediaID,
                    from: downloaded,
                    contentType: presentation.contentType
                )
            }
        }
        .onChange(of: message.isWithdrawn) { _, withdrawn in
            if withdrawn {
                playback.stopIfMatches(messageID: message.id)
            }
        }
    }

    private var bubbleBody: some View {
        HStack(spacing: 10) {
            Button(action: handlePrimaryTap) {
                ZStack {
                    Circle()
                        .fill(message.isOutgoing ? Color.white.opacity(0.22) : VisualStyle.accent.opacity(0.14))
                        .frame(width: 34, height: 34)
                    if isLoadingAudio {
                        ProgressView()
                            .controlSize(.small)
                            .tint(accentColor)
                    } else if isFailed {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(message.isOutgoing ? .white : .red)
                    } else {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(accentColor)
                            .offset(x: isPlaying ? 0 : 1)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "暂停语音" : "播放语音")
            .accessibilityValue(displayedDurationText)
            .accessibilityIdentifier(identifier + ".play")

            VoiceWaveformScrubber(
                bars: waveformBars,
                progress: isActive ? playback.progress : 0,
                activeColor: accentColor,
                inactiveColor: foregroundMuted,
                isInteractive: isActive && !isLoadingAudio,
                onSeek: { fraction in
                    playback.seek(toFraction: fraction, for: message.id)
                }
            )
            .frame(height: 24)

            Text(displayedDurationText)
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(message.isOutgoing ? .white.opacity(0.92) : .secondary)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(width: bubbleWidth, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            handlePrimaryTap()
        }
    }

    private func handlePrimaryTap() {
        playback.togglePlay(
            message: message,
            media: media,
            presentation: presentation,
            store: store
        ) { finishedMessageID in
            advanceToNextUnplayedIncomingVoice(after: finishedMessageID)
        }
    }

    private func advanceToNextUnplayedIncomingVoice(after finishedMessageID: String) {
        guard !message.isOutgoing else { return }
        let msgs = store.messages
        guard let currentIndex = msgs.firstIndex(where: { $0.id == finishedMessageID }) else { return }
        let nextIndex = currentIndex + 1
        guard msgs.indices.contains(nextIndex) else { return }
        let candidate = msgs[nextIndex]
        guard !candidate.isOutgoing,
              !candidate.isWithdrawn,
              candidate.media.count == 1,
              let nextMedia = candidate.media.first,
              candidate.presentation(for: nextMedia).kind == .audio,
              !playback.isPlayed(messageID: candidate.id) else { return }
        let nextPresentation = candidate.presentation(for: nextMedia)
        playback.togglePlay(
            message: candidate,
            media: nextMedia,
            presentation: nextPresentation,
            store: store
        ) { nextFinishedID in
            advanceToNextUnplayedIncomingVoice(after: nextFinishedID)
        }
    }

    static func formatSeconds(_ seconds: TimeInterval) -> String {
        let total = max(1, Int(seconds.rounded()))
        if total < 60 {
            return "\(total)\""
        }
        let minutes = total / 60
        let remainder = total % 60
        return String(format: "%d:%02d", minutes, remainder)
    }
}

/// 交互式语音波形条：展示 24~32 根归一化声波柱，播放态支持点击与拖动 Seek。
struct VoiceWaveformScrubber: View {
    let bars: [UInt8]
    let progress: Double
    let activeColor: Color
    let inactiveColor: Color
    var isInteractive: Bool = false
    var onSeek: ((Double) -> Void)? = nil

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let height = max(1, geometry.size.height)
            let displayCount = max(12, min(bars.count, Int(width / 4.2)))
            let sampled = resampledBars(count: displayCount)
            let spacing: CGFloat = 2
            let barWidth = max(2, (width - CGFloat(displayCount - 1) * spacing) / CGFloat(displayCount))
            let clampedProgress = min(1, max(0, progress))

            HStack(alignment: .center, spacing: spacing) {
                ForEach(0..<sampled.count, id: \.self) { index in
                    let fraction = Double(index + 1) / Double(sampled.count)
                    let amplitude = max(0.16, CGFloat(sampled[index]) / 255.0)
                    Capsule(style: .continuous)
                        .fill(fraction <= clampedProgress + 0.001 && clampedProgress > 0 ? activeColor : inactiveColor)
                        .frame(width: barWidth, height: max(4, amplitude * height))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard isInteractive else { return }
                        let ratio = Double(value.location.x / width)
                        onSeek?(min(1, max(0, ratio)))
                    }
            )
            .allowsHitTesting(isInteractive)
        }
    }

    private func resampledBars(count: Int) -> [UInt8] {
        guard !bars.isEmpty else { return Array(repeating: 64, count: count) }
        if bars.count == count { return bars }
        return (0..<count).map { index in
            let sourceIndex = min(bars.count - 1, index * bars.count / count)
            return bars[sourceIndex]
        }
    }
}
