import SwiftUI
#if os(iOS)
import UIKit
#endif

/// 右侧独立圆形长按录音按钮（按住录制、松开发送、左滑取消、上滑锁定免提录音）。
///
/// - iOS：按住 ≥ 140ms 后启动录音，避免误触打断后台音频；轻点仅提示「按住录音，松开发送」。
/// - macOS：按住 ≥ 180ms 走按住录制/松开发送，轻点则直接进入锁定录音栏方便桌面端免按住录制。
struct VoiceHoldToRecordButton: View {
    @Bindable var recorder: VoiceRecorderEngine
    let isDisabled: Bool
    @Binding var isCancelling: Bool
    var onBeginHold: () -> Void = {}
    let onSendClip: (RecordedVoiceClip) -> Void

    @State private var isPressing = false
    @State private var didStartHoldRecording = false
    @State private var didLockCurrentPress = false
    @State private var lockProgress: CGFloat = 0
    @State private var startTask: Task<Void, Never>?

    private let cancelThresholdX: CGFloat = -72
    private let lockThresholdY: CGFloat = -64

    private var isActiveHold: Bool {
        if case .recording(locked: false) = recorder.state { return true }
        return didStartHoldRecording
    }

    var body: some View {
        ComposerFloatingCircle {
            ZStack {
                if isActiveHold {
                    Circle()
                        .fill(isCancelling ? Color.red : Color(red: 0.17, green: 0.37, blue: 0.96))
                        .frame(width: 44, height: 44)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
                Image(systemName: isActiveHold ? (isCancelling ? "trash.fill" : "mic.fill") : "mic")
                    #if os(iOS)
                    .font(.system(size: 19, weight: .medium))
                    #else
                    .font(.system(size: 17, weight: .medium))
                    #endif
                    .foregroundStyle(isActiveHold ? Color.white : (isDisabled ? Color.secondary : Color.primary))
                    .scaleEffect(isActiveHold ? 1.08 : 1.0)
            }
        }
        .overlay(alignment: .top) {
            if isActiveHold && !isCancelling {
                VStack(spacing: 3) {
                    Image(systemName: lockProgress > 0.75 ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(lockProgress > 0.75 ? Color.white : Color.primary)
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(lockProgress > 0.75 ? Color.white.opacity(0.9) : Color.secondary)
                }
                .frame(width: 34, height: 44)
                .background(
                    lockProgress > 0.75 ? AnyShapeStyle(Color(red: 0.17, green: 0.37, blue: 0.96)) : AnyShapeStyle(.regularMaterial),
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
                .offset(y: -58 - lockProgress * 12)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .animation(.snappy(duration: 0.18), value: isActiveHold)
        .animation(.snappy(duration: 0.16), value: isCancelling)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard !isDisabled, !didLockCurrentPress else { return }
                    if !isPressing {
                        beginPress()
                        return
                    }
                    guard didStartHoldRecording else { return }

                    let dx = value.translation.width
                    let dy = value.translation.height

                    let nextCancelling = dx <= cancelThresholdX
                    if nextCancelling != isCancelling {
                        isCancelling = nextCancelling
                        haptic(.light)
                    }

                    if nextCancelling {
                        lockProgress = 0
                        return
                    }

                    let progress = max(0, min(1, -dy / abs(lockThresholdY)))
                    lockProgress = progress

                    if dy <= lockThresholdY {
                        didLockCurrentPress = true
                        isPressing = false
                        didStartHoldRecording = false
                        isCancelling = false
                        lockProgress = 0
                        recorder.lockRecording()
                        haptic(.heavy)
                    }
                }
                .onEnded { _ in
                    endPress()
                }
        )
        .disabled(isDisabled)
        .help("按住录制语音（松开发送，左滑取消，上滑锁定）")
        .accessibilityLabel("按住录制语音")
        .accessibilityHint("按住开始录制语音，松开发送，左滑取消，上滑锁定录音")
        .accessibilityIdentifier("im.voice.hold-to-talk")
        .onDisappear {
            startTask?.cancel()
            startTask = nil
            isPressing = false
            didStartHoldRecording = false
            didLockCurrentPress = false
            lockProgress = 0
        }
    }

    private func beginPress() {
        isPressing = true
        didStartHoldRecording = false
        didLockCurrentPress = false
        isCancelling = false
        lockProgress = 0
        startTask?.cancel()

        #if os(iOS)
        let holdDelayMs = 60
        let hapticGenerator = UIImpactFeedbackGenerator(style: .medium)
        hapticGenerator.prepare()
        #else
        let holdDelayMs = 110
        #endif

        startTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(holdDelayMs))
            } catch {
                return
            }
            guard !Task.isCancelled, isPressing else { return }
            didStartHoldRecording = true
            onBeginHold()
            #if os(iOS)
            hapticGenerator.impactOccurred()
            #endif
            let started = await recorder.startRecording(locked: false)
            guard !Task.isCancelled, isPressing else {
                if started { recorder.cancel() }
                return
            }
            if !started {
                didStartHoldRecording = false
                isPressing = false
                isCancelling = false
                lockProgress = 0
            }
        }
    }

    private func endPress() {
        startTask?.cancel()
        startTask = nil

        guard isPressing else {
            didLockCurrentPress = false
            lockProgress = 0
            return
        }

        let hadStartedRecording = didStartHoldRecording
        let shouldCancel = isCancelling
        isPressing = false
        didStartHoldRecording = false
        isCancelling = false
        didLockCurrentPress = false
        lockProgress = 0

        if !hadStartedRecording {
            #if os(iOS)
            haptic(.light)
            recorder.reportFeedback("按住录音，松开发送")
            #else
            onBeginHold()
            Task {
                _ = await recorder.startRecording(locked: true)
            }
            #endif
            return
        }

        if shouldCancel {
            recorder.cancel()
            haptic(.light)
        } else if let clip = recorder.finishAndTakeClip() {
            haptic(.light)
            onSendClip(clip)
        }
    }

    private func haptic(_ style: VoiceHapticStyle) {
        #if os(iOS)
        let uiStyle: UIImpactFeedbackGenerator.FeedbackStyle = switch style {
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        }
        UIImpactFeedbackGenerator(style: uiStyle).impactOccurred()
        #endif
    }

    private enum VoiceHapticStyle {
        case light, medium, heavy
    }
}

/// 按住录音期间悬浮在输入栏上方的动态声波与操作提示 HUD。
struct VoiceRecordingOverlayHUD: View {
    let recorder: VoiceRecorderEngine
    let isCancelling: Bool

    var body: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(Color.red)
                .frame(width: 9, height: 9)
                .opacity(isCancelling ? 1 : 0.85)

            VoiceLiveMeterBars(
                levels: recorder.liveMeterLevels,
                tint: isCancelling ? .red : VisualStyle.accent
            )
            .frame(width: 96, height: 22)

            Text(formattedElapsed)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(isCancelling ? Color.red : Color.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let countdown = recorder.remainingCountdownSeconds {
                Text("还可说 \(countdown) 秒")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            } else {
                Text(isCancelling ? "松开取消发送" : "左滑取消 · 上滑锁定")
                    .font(.caption)
                    .foregroundStyle(isCancelling ? Color.red : .secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isCancelling ? Color.red.opacity(0.45) : VisualStyle.separator, lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    }

    private var formattedElapsed: String {
        let total = max(0, Int(recorder.elapsedSeconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// 锁定录音 / 试听控制栏（iOS 锁定态与 macOS 桌面端共用）。
struct VoiceLockedRecorderBar: View {
    @Bindable var recorder: VoiceRecorderEngine
    let onCancel: () -> Void
    let onSendClip: (RecordedVoiceClip) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onCancel) {
                Image(systemName: "trash")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: 36, height: 36)
                    .background(Color.red.opacity(0.12), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("取消录音")
            .accessibilityIdentifier("im.voice.cancel")

            switch recorder.state {
            case .recording:
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                    VoiceLiveMeterBars(levels: recorder.liveMeterLevels, tint: VisualStyle.accent)
                        .frame(maxWidth: .infinity, maxHeight: 22)
                    Text(formattedElapsed)
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(recorder.remainingCountdownSeconds != nil ? .orange : .primary)
                        .lineLimit(1)
                }

                Button {
                    recorder.stopToPreview()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 34, height: 34)
                        .background(Color.primary.opacity(0.08), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("停止并试听")
                .accessibilityIdentifier("im.voice.stop-preview")

            case .previewing(let clip):
                Button {
                    recorder.togglePreviewPlayback()
                } label: {
                    Image(systemName: recorder.isPreviewPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(VisualStyle.accent)
                        .frame(width: 34, height: 34)
                        .background(VisualStyle.accent.opacity(0.14), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(recorder.isPreviewPlaying ? "暂停试听" : "试听语音")
                .accessibilityIdentifier("im.voice.preview-play")

                VoiceWaveformScrubber(
                    bars: clip.waveform,
                    progress: recorder.isPreviewPlaying ? recorder.previewProgress : 0,
                    activeColor: VisualStyle.accent,
                    inactiveColor: Color.primary.opacity(0.24),
                    isInteractive: false
                )
                .frame(maxWidth: .infinity, maxHeight: 22)

                Text(VoiceMessageBubble.formatSeconds(Double(clip.durationMilliseconds) / 1000.0))
                    .font(.subheadline.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

            case .idle:
                Spacer()
            }

            Button {
                if let clip = recorder.finishAndTakeClip() {
                    onSendClip(clip)
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(Color(red: 0.17, green: 0.37, blue: 0.96))
                        .frame(width: 34, height: 34)
                    Image(systemName: "arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.return, modifiers: [])
            .accessibilityLabel("发送语音")
            .accessibilityIdentifier("im.voice.send")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .modifier(VoiceBarGlassSurface())
    }

    private var formattedElapsed: String {
        let total = max(0, Int(recorder.elapsedSeconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct VoiceLiveMeterBars: View {
    let levels: [Float]
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            let count = max(1, levels.count)
            let spacing: CGFloat = 2
            let width = max(2, (geometry.size.width - CGFloat(count - 1) * spacing) / CGFloat(count))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(0..<levels.count, id: \.self) { index in
                    let level = max(0.14, min(1.0, CGFloat(levels[index])))
                    Capsule(style: .continuous)
                        .fill(tint.opacity(0.45 + 0.55 * level))
                        .frame(width: width, height: max(4, level * geometry.size.height))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

private struct VoiceBarGlassSurface: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}
