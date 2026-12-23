import IMCore
import Observation
import ProgressivePixelReveal
import SwiftUI
import IMClientKit

enum MessageTimelineRow: Hashable, Identifiable {
    case committed(ConversationTimelineItem)
    case pending(DurableConversationSendService.Pending)
    var id: String {
        switch self {
        case .committed(let item):
            if case .message(let message, _) = item, let intentID = message.localSendIntentID {
                return "pending-" + intentID.uuidString
            }
            return item.id
        case .pending(let item): return "pending-" + item.id.uuidString
        }
    }
}

/// Publish a validated window atomically so a pending send and its acknowledgement share one row.
@MainActor @Observable
final class MessageTimelinePresentation {
    struct Snapshot: Equatable {
        let timeline: [ConversationTimelineItem]
        let pending: [DurableConversationSendService.Pending]
        var revision: UInt64 = 0
    }

    private(set) var rowIDs: [String] = []
    @ObservationIgnored private(set) var rows: [MessageTimelineRow] = []
    @ObservationIgnored private var rowsByID: [String: MessageTimelineRow] = [:]
    @ObservationIgnored let rowNodes = MessageRowNodeStore()
    private(set) var hasInvalidSnapshot = false
    @ObservationIgnored private(set) var revision = 0

    #if os(iOS)
    func contains(_ key: MessageZoomID) -> Bool {
        rowsByID[key.rowID].map(key.matches) ?? false
    }
    #endif

    func rowNode(for id: String) -> MessageRowNode? {
        rowNodes.node(for: id) { rowsByID[id] }
    }

    func prepare(_ items: [ConversationTimelineItem], pending: [DurableConversationSendService.Pending]) -> [MessageTimelineRow]? {
        let next = Self.merge(items, pending: pending)
        hasInvalidSnapshot = Set(next.map(\.id)).count != next.count
        return hasInvalidSnapshot ? nil : next
    }

    func publish(_ next: [MessageTimelineRow]) {
        guard next != rows else { return }
        rows = next
        var map: [String: MessageTimelineRow] = [:]
        map.reserveCapacity(next.count)
        var nextIDs: [String] = []
        nextIDs.reserveCapacity(next.count)
        for item in next {
            map[item.id] = item
            nextIDs.append(item.id)
        }
        rowsByID = map
        rowNodes.sync(with: next)
        if nextIDs != rowIDs {
            rowIDs = nextIDs
        }
        revision &+= 1
    }

    private static func merge(_ items: [ConversationTimelineItem], pending: [DurableConversationSendService.Pending]) -> [MessageTimelineRow] {
        let confirmed = Set(items.compactMap { item -> UUID? in
            if case .message(let message, _) = item { return message.localSendIntentID }
            return nil
        })
        let pending = pending.filter { !confirmed.contains($0.id) }.sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
        var result: [MessageTimelineRow] = []
        result.reserveCapacity(items.count + pending.count)
        var next = 0
        // Server timeline order remains authoritative even across clock changes.
        // Local sends are inserted by their frozen creation time, independent of
        // failure status or the journal's active/terminal pagination priority.
        for item in items {
            let timestamp: Date = switch item {
            case .message(let message, _): message.createdAt
            case .activity(let activity): activity.createdAt
            }
            while next < pending.count && pending[next].createdAt <= timestamp {
                result.append(.pending(pending[next]))
                next += 1
            }
            result.append(.committed(item))
        }
        result.append(contentsOf: pending[next...].map(MessageTimelineRow.pending))
        return result
    }

}

struct OwnMessageAvatar: View {
    let key: ProfileViewLookupKey?

    var body: some View {
        Group {
            if let key {
                AuthorizedAvatarView(key: key, size: 40)
            } else {
                AvatarPlaceholder(title: "我", size: 40)
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

struct MessageBubbleInsets: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minWidth: 44, minHeight: 44)
    }
}

struct MessageBubbleSurface: ViewModifier {
    let isOutgoing: Bool
    var isWithdrawn = false
    var hasPaddedText = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Group {
            if hasPaddedText { content }
            else { content.modifier(MessageBubbleInsets()) }
        }
        .background(isOutgoing && !isWithdrawn ? VisualStyle.outgoing : VisualStyle.incoming, in: shape)
        .overlay { shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false) }
        .contentShape(shape)
    }
}

struct OptionalMessageBubbleSurface: ViewModifier {
    let enabled: Bool
    let isOutgoing: Bool
    var isWithdrawn = false
    var hasPaddedText = false

    func body(content: Content) -> some View {
        if enabled {
            content.modifier(MessageBubbleSurface(
                isOutgoing: isOutgoing,
                isWithdrawn: isWithdrawn,
                hasPaddedText: hasPaddedText
            ))
        } else {
            content
        }
    }
}

struct PendingMessageRow: View {
    let pending: DurableConversationSendService.Pending
    var avatarKey: ProfileViewLookupKey? = nil
    var sendingRestricted = false
    let retry: () -> Void
    let cancel: () -> Void
    var rememberImage: (@MainActor (PlatformImage, MediaID) -> Void)? = nil
    var borrowImage: (@MainActor (UUID) async throws -> ResourceFileLease)? = nil
    @State private var showsSlowCancel = false

    private var voiceAttachment: PendingResourceSendSnapshot.LocalAttachment? {
        guard pending.text.isEmpty,
              pending.images.isEmpty,
              pending.attachments.count == 1,
              pending.total == 1,
              let first = pending.attachments.first,
              first.isAudio else {
            return nil
        }
        return first
    }

    private var visualMediaOnly: Bool {
        pending.text.isEmpty && !pending.images.isEmpty && pending.attachments.isEmpty &&
            pending.fileUploads.isEmpty &&
            pending.total == pending.images.count
    }

    private var fileOnly: Bool {
        pending.text.isEmpty && pending.images.isEmpty && voiceAttachment == nil && pending.total > 0
    }

    private var usesStandaloneMediaSurface: Bool {
        visualMediaOnly || fileOnly
    }

    private var unrepresentedAttachmentCount: Int {
        let represented = pending.images.count + max(pending.attachments.count, pending.fileUploads.count)
        return max(0, pending.total - represented)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Spacer(minLength: 44)
            VStack(alignment: .trailing, spacing: 5) {
                VStack(alignment: .trailing, spacing: 6) {
                    if !pending.text.isEmpty || (pending.images.isEmpty && pending.attachments.isEmpty && pending.total == 0) {
                        Text(verbatim: pending.text.isEmpty ? "附件" : pending.text)
                    }
                    if let voiceAttachment {
                        PendingVoiceBubble(durationMilliseconds: voiceAttachment.durationMilliseconds)
                    } else {
                        if !pending.images.isEmpty {
                            ForEach(pending.images, id: \.jobID) { image in
                                PendingImagePreview(
                                    image: image,
                                    targetProgress: pending.jobProgress[image.jobID] ?? 0.0,
                                    cornerRadius: visualMediaOnly ? 14 : 10,
                                    remember: rememberImage,
                                    borrow: borrowImage
                                )
                            }
                        }
                        if !pending.attachments.isEmpty {
                            ForEach(pending.attachments, id: \.jobID) { attachment in
                                PendingFileUploadCard(
                                    displayName: attachment.displayName,
                                    targetProgress: pending.jobProgress[attachment.jobID],
                                    totalBytes: attachment.byteCount,
                                    isStandaloneCard: fileOnly
                                )
                            }
                        } else {
                            ForEach(pending.fileUploads, id: \.jobID) { upload in
                                PendingFileUploadCard(
                                    displayName: "文件附件",
                                    targetProgress: pending.jobProgress[upload.jobID] ?? 0,
                                    totalBytes: upload.totalBytes,
                                    isStandaloneCard: fileOnly
                                )
                            }
                        }
                        ForEach(0..<unrepresentedAttachmentCount, id: \.self) { _ in
                            PendingFileUploadCard(
                                displayName: "文件附件",
                                targetProgress: nil,
                                totalBytes: nil,
                                isStandaloneCard: fileOnly
                            )
                        }
                    }
                }
                .foregroundStyle(usesStandaloneMediaSurface ? Color.primary : Color.white)
                .modifier(OptionalMessageBubbleSurface(
                    enabled: !usesStandaloneMediaSurface,
                    isOutgoing: true
                ))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if pending.requiresAttention {
                        Text(pending.status)
                            .foregroundStyle(pending.canRetry ? Color.red : Color.secondary)
                        if pending.permitsRetry(sendingRestricted: sendingRestricted) { Button(pending.retryTitle, action: retry) }
                        if pending.canCancel { Button("取消", action: cancel) }
                    } else {
                        // 正常发送流转对用户静默：保持与已提交消息一致的时间戳行高与版式，
                        // 仅在上传超过宽限时间时温和露出“取消”入口，避免状态文案频繁抖动。
                        if showsSlowCancel && pending.canCancel {
                            Button("取消", action: cancel)
                                .foregroundStyle(.secondary)
                        }
                        Text(pending.createdAt, format: .dateTime.hour().minute())
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.caption2)
                .lineLimit(1)
                .buttonStyle(.borderless)
                .padding(.horizontal, 4)
            }
            OwnMessageAvatar(key: avatarKey)
        }
        .accessibilityValue(pending.status)
        .accessibilityIdentifier("im.message.pending.\(pending.id.uuidString)")
        .task(id: pending.id) {
            guard !pending.requiresAttention, pending.canCancel else { return }
            do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                showsSlowCancel = true
            }
        }
    }
}

private struct PendingVoiceBubble: View {
    let durationMilliseconds: Int64?

    private var totalSeconds: TimeInterval {
        guard let ms = durationMilliseconds, ms > 0 else { return 4.0 }
        return Double(ms) / 1000.0
    }

    private var bubbleWidth: CGFloat {
        let clamped = min(60.0, max(1.0, totalSeconds))
        let ratio = (clamped - 1.0) / 59.0
        return 136 + CGFloat(sqrt(ratio)) * 100
    }

    private var durationLabel: String {
        guard let ms = durationMilliseconds, ms > 0 else { return "语音" }
        let rounded = max(1, Int((Double(ms) / 1000.0).rounded()))
        if rounded < 60 { return "\(rounded)\"" }
        return String(format: "%d:%02d", rounded / 60, rounded % 60)
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 34, height: 34)
                Image(systemName: "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(x: 1)
            }
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<18, id: \.self) { index in
                    let height: CGFloat = 6 + CGFloat((index * 7 + 3) % 13)
                    Capsule()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 2.5, height: height)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24, alignment: .leading)
            Text(durationLabel)
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.white)
        }
        .frame(width: bubbleWidth)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("待发送语音，\(durationLabel)")
    }
}

/// 在待发送气泡与已提交消息之间平滑衔接真实资源上传的像素渐进进度（0.06 → 1.0）。
/// 进度严格单调递增，动画中支持按当前插值进度无缝交接，且每个 `mediaID` 至多完成一次揭晓，
/// 杜绝“先清晰→倒退马赛克→再变清晰”或视图重建导致的多次特效激活。
@MainActor
enum UploadRevealProgressTracker {
    static let initialRevealProgress: Double = 0.10

    struct CompletionHandoff: Equatable {
        let startProgress: Double
        let remainingDuration: TimeInterval
    }

    private struct ActiveState {
        var progress: Double
        var transitionStart: Double
        var transitionTarget: Double
        var transitionStartedAt: ContinuousClock.Instant
        var transitionDuration: TimeInterval
    }

    private static var activeStates: [MediaID: ActiveState] = [:]
    private static var insertionOrder: [MediaID] = []
    private static var completedMediaIDs: Set<MediaID> = []
    private static var completedOrder: [MediaID] = []
    #if DEBUG
    static var debugSampleObserver: (@MainActor (MediaID, String, Double) -> Void)?
    #endif

    static func peek(for mediaID: MediaID) -> Double? {
        if completedMediaIDs.contains(mediaID) {
            return 1.0
        }
        return activeStates[mediaID]?.progress
    }

    static func currentProgress(
        for mediaID: MediaID,
        now: ContinuousClock.Instant = .now
    ) -> Double? {
        if completedMediaIDs.contains(mediaID) {
            return 1.0
        }
        guard let state = activeStates[mediaID] else { return nil }
        return interpolatedProgress(for: state, now: now)
    }

    static func isCompleted(for mediaID: MediaID) -> Bool {
        completedMediaIDs.contains(mediaID)
    }

    static func record(
        _ progress: Double,
        duration: TimeInterval = 0,
        for mediaID: MediaID,
        now: ContinuousClock.Instant = .now
    ) {
        guard !completedMediaIDs.contains(mediaID) else { return }
        let clamped = min(1.0, max(0.0, progress))
        let existing = activeStates[mediaID]
        let currentVisible = existing.map { interpolatedProgress(for: $0, now: now) } ?? clamped
        let monotonicTarget = max(existing?.progress ?? 0.0, clamped)

        if monotonicTarget >= 0.999 && duration <= 0.001 {
            markCompleted(for: mediaID)
            return
        }

        if existing == nil {
            insertionOrder.append(mediaID)
            if insertionOrder.count > 64 {
                let oldest = insertionOrder.removeFirst()
                activeStates.removeValue(forKey: oldest)
            }
        }

        let start = min(monotonicTarget, max(currentVisible, existing?.transitionStart ?? 0.0))
        activeStates[mediaID] = ActiveState(
            progress: monotonicTarget,
            transitionStart: start,
            transitionTarget: monotonicTarget,
            transitionStartedAt: now,
            transitionDuration: max(0, duration)
        )
    }

    /// 供已提交消息行一次性认领未播完的上传揭晓进度。
    /// 认领后立即锁定该 `mediaID` 为已完成态，确保后续重绘或列表重载绝不二次触发。
    static func claimCompletionHandoff(
        for mediaID: MediaID,
        now: ContinuousClock.Instant = .now
    ) -> CompletionHandoff? {
        guard !completedMediaIDs.contains(mediaID),
              let state = activeStates[mediaID] else {
            return nil
        }
        let current = interpolatedProgress(for: state, now: now)
        let elapsed = elapsedSeconds(from: state.transitionStartedAt, to: now)
        markCompleted(for: mediaID)
        guard current < 0.999 else { return nil }
        let remaining: TimeInterval
        if state.transitionTarget >= 0.999 && state.transitionDuration > 0 {
            remaining = min(0.32, max(0.08, state.transitionDuration - elapsed))
        } else {
            remaining = 0.28
        }
        return CompletionHandoff(startProgress: current, remainingDuration: remaining)
    }

    static func markCompleted(for mediaID: MediaID) {
        activeStates.removeValue(forKey: mediaID)
        insertionOrder.removeAll { $0 == mediaID }
        if completedMediaIDs.insert(mediaID).inserted {
            completedOrder.append(mediaID)
            if completedOrder.count > 128 {
                let oldest = completedOrder.removeFirst()
                completedMediaIDs.remove(oldest)
            }
        }
    }

    static func clear(for mediaID: MediaID) {
        activeStates.removeValue(forKey: mediaID)
        insertionOrder.removeAll { $0 == mediaID }
    }

    private static func interpolatedProgress(
        for state: ActiveState,
        now: ContinuousClock.Instant
    ) -> Double {
        guard state.transitionDuration > 0.001,
              state.transitionTarget > state.transitionStart else {
            return state.transitionTarget
        }
        let elapsed = elapsedSeconds(from: state.transitionStartedAt, to: now)
        let rawT = min(1.0, max(0.0, elapsed / state.transitionDuration))
        // 近似 easeOut 曲线，避免交接瞬间速度跳变
        let eased = 1.0 - (1.0 - rawT) * (1.0 - rawT)
        return state.transitionStart + (state.transitionTarget - state.transitionStart) * eased
    }

    private static func elapsedSeconds(
        from start: ContinuousClock.Instant,
        to end: ContinuousClock.Instant
    ) -> TimeInterval {
        let duration = start.duration(to: end)
        let seconds = Double(duration.components.seconds)
            + Double(duration.components.attoseconds) / 1e18
        return max(0, seconds)
    }
}

/// 120Hz 同步插值的上传进度条浮层（`DitherProgressBar` + `Animatable` 百分比数字同步过渡）。
struct UploadProgressOverlayBar: View, @preconcurrency Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let clamped = min(max(progress, 0.0), 1.0)
        HStack(spacing: 8) {
            DitherProgressBar(
                progress: clamped,
                rows: 3,
                cellSize: 2.2,
                spacing: 0.8,
                filledColor: .white,
                emptyColor: .white.opacity(0.28)
            )
            Text("\(Int((clamped * 100).rounded()))%")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white)
                .frame(minWidth: 34, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(8)
    }
}

private struct PendingFileUploadCard: View {
    let displayName: String
    let targetProgress: Double?
    let totalBytes: Int64?
    let isStandaloneCard: Bool
    @State private var displayedProgress: Double

    init(
        displayName: String = "文件附件",
        targetProgress: Double?,
        totalBytes: Int64? = nil,
        isStandaloneCard: Bool = false
    ) {
        self.displayName = displayName
        self.targetProgress = targetProgress
        self.totalBytes = totalBytes
        self.isStandaloneCard = isStandaloneCard
        _displayedProgress = State(initialValue: min(1.0, max(0.0, targetProgress ?? 0)))
    }

    private var subtitleText: String {
        var parts: [String] = []
        if let totalBytes, totalBytes > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))
        }
        if let targetProgress, targetProgress > 0.001, targetProgress < 0.999 {
            parts.append("上传中 \(Int((displayedProgress * 100).rounded()))%")
        }
        return parts.isEmpty ? "文件" : parts.joined(separator: " · ")
    }

    var body: some View {
        let clampedTarget = min(1.0, max(0.0, targetProgress ?? 0))
        let showsActiveProgress = targetProgress != nil && clampedTarget > 0.001 && clampedTarget < 0.999
        let shape = RoundedRectangle(cornerRadius: isStandaloneCard ? 14 : 12, style: .continuous)
        let primaryColor: Color = isStandaloneCard ? .primary : .white
        let secondaryColor: Color = isStandaloneCard ? .secondary : .white.opacity(0.82)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isStandaloneCard ? VisualStyle.accent.opacity(0.14) : Color.white.opacity(0.2))
                        .frame(width: 44, height: 44)
                    Image(systemName: "doc.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isStandaloneCard ? VisualStyle.accent : .white)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryColor)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(subtitleText)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(secondaryColor)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            DitherProgressBar(
                progress: showsActiveProgress ? displayedProgress : 1.0,
                rows: 3,
                cellSize: 2.4,
                spacing: 0.9,
                filledColor: isStandaloneCard ? VisualStyle.accent : .white,
                emptyColor: isStandaloneCard ? VisualStyle.accent.opacity(0.18) : .white.opacity(0.28)
            )
            .opacity(showsActiveProgress ? 1 : 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(width: isStandaloneCard ? 248 : 232, alignment: .leading)
        .background(
            isStandaloneCard ? VisualStyle.incoming : Color.white.opacity(0.14),
            in: shape
        )
        .overlay {
            if isStandaloneCard {
                shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
            }
        }
        .shadow(color: isStandaloneCard ? .black.opacity(0.04) : .clear, radius: 3, y: 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(displayName)
        .accessibilityValue(targetProgress == nil ? "正在发送" : "\(Int(displayedProgress * 100))%")
        .onChange(of: clampedTarget) { _, next in
            guard next != displayedProgress else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                displayedProgress = next
            }
        }
    }
}

private struct PendingImagePreview: View {
    let image: PendingResourceSendSnapshot.LocalImage
    let targetProgress: Double
    let cornerRadius: CGFloat
    let remember: (@MainActor (PlatformImage, MediaID) -> Void)?
    let borrow: (@MainActor (UUID) async throws -> ResourceFileLease)?
    @Environment(\.imWindowSize) private var imWindowSize
    @Environment(\.mediaThumbnailCache) private var cache
    @Environment(\.colorScheme) private var colorScheme
    @State private var model = PendingImagePreviewModel()
    @State private var displayedProgress: Double
    @State private var displayedBarProgress: Double
    @State private var showsProgressBar: Bool
    @State private var finishBarTask: Task<Void, Never>?

    init(
        image: PendingResourceSendSnapshot.LocalImage,
        targetProgress: Double,
        cornerRadius: CGFloat = 10,
        remember: (@MainActor (PlatformImage, MediaID) -> Void)?,
        borrow: (@MainActor (UUID) async throws -> ResourceFileLease)?
    ) {
        self.image = image
        self.targetProgress = targetProgress
        self.cornerRadius = cornerRadius
        self.remember = remember
        self.borrow = borrow
        let clamped = min(1.0, max(0.0, targetProgress))
        let alreadyCompleted = UploadRevealProgressTracker.isCompleted(for: image.mediaID)
        if alreadyCompleted || clamped >= 0.999 {
            _displayedProgress = State(initialValue: 1.0)
            _displayedBarProgress = State(initialValue: 1.0)
            _showsProgressBar = State(initialValue: false)
        } else {
            // 首帧即进入低进度像素揭晓态并只允许单向递增，
            // 绝不先展示 1.0 清晰图再倒退回 0.0 马赛克。
            let tracked = UploadRevealProgressTracker.currentProgress(for: image.mediaID)
                ?? UploadRevealProgressTracker.initialRevealProgress
            let initialReveal = min(1.0, max(UploadRevealProgressTracker.initialRevealProgress, clamped, tracked))
            _displayedProgress = State(initialValue: initialReveal)
            _displayedBarProgress = State(initialValue: clamped)
            _showsProgressBar = State(initialValue: clamped > 0.001 && clamped < 0.999)
        }
    }

    var body: some View {
        let clampedTarget = min(1.0, max(0.0, targetProgress))
        #if DEBUG
        let _ = UploadRevealProgressTracker.debugSampleObserver?(image.mediaID, "pending", displayedProgress)
        #endif
        VStack(spacing: 6) {
            ConversationImageLayout(
                dimensions: image.dimensions,
                maxHeight: ConversationImageLayout.defaultMaxHeight
            ) {
                Color.clear
                    .overlay {
                        if let thumbnail = model.thumbnail {
                            if image.isVideo {
                                Image(platformImage: thumbnail)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                ZoomableConversationImage(image: thumbnail)
                            }
                        } else if image.isVideo {
                            Color.black.opacity(0.75)
                        } else {
                            ConversationMediaPlaceholder()
                        }
                    }
                    .clipped()
                    .progressivePixelReveal(
                        progress: model.thumbnail == nil ? 1.0 : displayedProgress,
                        densityScale: 1.0,
                        fillMode: .dissolve,
                        colorStyle: .colorOnly,
                        palette: TwoStageRevealProgressMath.neutralPalette(for: colorScheme)
                    )
                    .messageZoomSource(image.mediaID)
                    .overlay(alignment: .topLeading) {
                        if image.isVideo {
                            HStack(spacing: 4) {
                                Image(systemName: "video.fill")
                                    .font(.caption2)
                                if let durationText = MediaDurationFormatting.formatted(image.durationMilliseconds) {
                                    Text(durationText)
                                        .font(.caption2.weight(.medium))
                                        .monospacedDigit()
                                }
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(8)
                        }
                    }
            }
            .overlay(alignment: .bottom) {
                if showsProgressBar {
                    UploadProgressOverlayBar(progress: displayedBarProgress)
                        .transition(.opacity)
                }
            }
            .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .accessibilityLabel(image.isVideo ? "待发送视频" : "待发送图片")
        .accessibilityValue("已上传 \(Int(displayedBarProgress * 100))%")
        .onAppear {
            if UploadRevealProgressTracker.isCompleted(for: image.mediaID) || displayedProgress >= 0.999 {
                displayedProgress = 1.0
                displayedBarProgress = 1.0
                showsProgressBar = false
                UploadRevealProgressTracker.markCompleted(for: image.mediaID)
                return
            }
            UploadRevealProgressTracker.record(displayedProgress, duration: 0, for: image.mediaID)
            advanceProgress(to: clampedTarget)
        }
        .onChange(of: clampedTarget) { _, next in
            // 上传进度严格单调递增：从 PUT 切入 finalize/scanning/submitted 时
            // 临时回落到 0 绝不倒退动画或二次触发特效。
            advanceProgress(to: next)
        }
        .onDisappear {
            finishBarTask?.cancel()
            finishBarTask = nil
        }
        .task(id: image.jobID) {
            async let thumbnailLoad: Void = model.load(image: image, borrow: borrow, cache: cache, remember: remember)
            async let graceDelay: Void = revealProgressBarIfStillPending()
            _ = await (thumbnailLoad, graceDelay)
        }
    }

    private func advanceProgress(to next: Double) {
        guard !UploadRevealProgressTracker.isCompleted(for: image.mediaID) else { return }

        if next > displayedBarProgress + 0.001 {
            if next > 0.001 && next < 0.95 && !showsProgressBar {
                showsProgressBar = true
            }
            withAnimation(.easeOut(duration: next >= 0.999 ? 0.30 : 0.22)) {
                displayedBarProgress = next
            }
        }

        let targetReveal = next >= 0.999 ? 1.0 : max(displayedProgress, next)
        guard targetReveal > displayedProgress + 0.001 else { return }

        let isFinal = targetReveal >= 0.999
        let duration: TimeInterval = isFinal ? 0.30 : 0.16
        UploadRevealProgressTracker.record(targetReveal, duration: duration, for: image.mediaID)
        withAnimation(isFinal ? .easeOut(duration: duration) : .linear(duration: duration)) {
            displayedProgress = targetReveal
        }

        if targetReveal >= 0.999 {
            finishBarTask?.cancel()
            let mediaID = image.mediaID
            finishBarTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(Int((duration * 1000).rounded()) + 30))
                guard !Task.isCancelled else { return }
                UploadRevealProgressTracker.markCompleted(for: mediaID)
                withAnimation(.easeOut(duration: 0.18)) {
                    showsProgressBar = false
                }
            }
        }
    }

    private func revealProgressBarIfStillPending() async {
        // 仅控制底部百分比浮条的延迟露面，不修改像素揭晓进度，避免 1.0 → 0.0 倒退闪烁。
        guard !showsProgressBar,
              !UploadRevealProgressTracker.isCompleted(for: image.mediaID),
              displayedProgress < 0.95,
              targetProgress < 0.95 else { return }
        do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        guard !Task.isCancelled,
              !showsProgressBar,
              !UploadRevealProgressTracker.isCompleted(for: image.mediaID),
              displayedProgress < 0.95,
              targetProgress < 0.95 else { return }
        withAnimation(.easeOut(duration: 0.16)) {
            showsProgressBar = true
        }
    }
}
