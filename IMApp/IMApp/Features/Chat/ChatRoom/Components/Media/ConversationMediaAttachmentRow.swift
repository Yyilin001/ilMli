import AVKit
import Foundation
import ImageIO
import IMClientKit
import IMCore
import Observation
import ProgressivePixelReveal
import QuickLook
#if canImport(QuickLookUI)
import QuickLookUI
#endif
import SwiftUI
import UniformTypeIdentifiers

struct ConversationMediaAttachmentRow: View {
    @Bindable var store: ConversationDetailStore
    let message: ConversationMessageItem
    let media: MediaReference
    let presentation: MediaPresentation
    let index: Int
    var isStandaloneSurface: Bool = false

    var body: some View {
        // 必须由子 View 强持有 `mediaNode`：MediaStateNodeStore 仅保存弱引用，
        // 若只在当前 body 局部变量里读取，body 返回后 ARC 会立即释放节点，
        // 导致冷启动首次 loadImagePreview 完成后状态更新丢失、图片一直停在占位图。
        ConversationMediaAttachmentRowContent(
            store: store,
            mediaNode: store.mediaStateNode(for: media.mediaID),
            message: message,
            media: media,
            presentation: presentation,
            index: index,
            isStandaloneSurface: isStandaloneSurface
        )
    }
}

private struct ConversationMediaAttachmentRowContent: View {
    private enum PresentedSheet: Identifiable {
        case player
        case preview
        var id: String { switch self { case .player: "player"; case .preview: "preview" } }
    }

    @State private var coverID = UUID()
    @Environment(\.accountResourceLibrary) private var library
    @Environment(\.stickerStore) private var stickerStore
    @Environment(\.imWindowSize) private var imWindowSize
    @Environment(\.colorScheme) private var colorScheme
    #if os(iOS)
    @Environment(\.messageZoomRow) private var zoomRow
    #endif
    @State private var quickLookPath = NavigationPath()

    @Bindable var store: ConversationDetailStore
    let mediaNode: MediaStateNode
    let message: ConversationMessageItem
    let media: MediaReference
    let presentation: MediaPresentation
    let index: Int
    let isStandaloneSurface: Bool
    @State private var presentedSheet: PresentedSheet?
    @State private var streamingSheet = false
    @State private var previewRequested = false
    @State private var model = ConversationMediaAttachmentRowModel()
    @State private var completionRevealProgress: Double
    @State private var completionRevealDuration: TimeInterval
    @State private var showsCompletionBar: Bool
    @State private var receiveRevealProgress: Double
    @State private var receiveHighResOpacity: Double
    @State private var receiveRevealStartedAt: ContinuousClock.Instant?
    @State private var receiveRevealFinished: Bool
    @State private var hasActiveReceiveReveal: Bool

    init(
        store: ConversationDetailStore,
        mediaNode: MediaStateNode,
        message: ConversationMessageItem,
        media: MediaReference,
        presentation: MediaPresentation,
        index: Int,
        isStandaloneSurface: Bool = false
    ) {
        self.store = store
        self.mediaNode = mediaNode
        self.message = message
        self.media = media
        self.presentation = presentation
        self.index = index
        self.isStandaloneSurface = isStandaloneSurface
        let handoff = message.isOutgoing
            ? UploadRevealProgressTracker.claimCompletionHandoff(for: media.mediaID)
            : nil
        let needsCompletionReveal = handoff != nil
        _completionRevealProgress = State(initialValue: handoff?.startProgress ?? 1.0)
        _completionRevealDuration = State(initialValue: handoff?.remainingDuration ?? 0.28)
        _showsCompletionBar = State(initialValue: needsCompletionReveal)

        let supportsThumbHashReveal = !message.isOutgoing
            && (presentation.kind == .image
                || presentation.kind == .animatedImage
                || presentation.kind == .video)
        let hasThumbHash = supportsThumbHashReveal && presentation.resourceDescriptor?.thumbHash != nil
        let hasCachedVisualPreview: Bool = {
            if ReceiveRevealCompletionTracker.isCompleted(for: media.mediaID) { return true }
            if case .downloaded = mediaNode.previewState { return true }
            if mediaNode.initialPreview != nil { return true }
            if message.isOutgoing, !message.isWithdrawn, store.outgoingPreview(for: media.mediaID) != nil {
                return true
            }
            return false
        }()
        let startsReceiveReveal = !needsCompletionReveal && hasThumbHash && !hasCachedVisualPreview
        let initialReceiveProgress = startsReceiveReveal
            ? max(
                TwoStageRevealProgressMath.initialProgress,
                ReceiveRevealCompletionTracker.progress(for: media.mediaID) ?? 0
            )
            : 1.0
        _receiveRevealProgress = State(initialValue: initialReceiveProgress)
        _receiveHighResOpacity = State(initialValue: startsReceiveReveal ? 0.0 : 1.0)
        _receiveRevealStartedAt = State(initialValue: startsReceiveReveal ? .now : nil)
        _receiveRevealFinished = State(initialValue: !startsReceiveReveal)
        _hasActiveReceiveReveal = State(initialValue: startsReceiveReveal)
    }

    private var thumbHashPlaceholderImage: PlatformImage? {
        ThumbHashPlaceholderCache.shared.image(for: presentation.resourceDescriptor?.thumbHash)
    }

    private var effectiveRevealProgress: Double {
        hasActiveReceiveReveal ? receiveRevealProgress : completionRevealProgress
    }

    private var effectiveRevealColorStyle: ProgressiveColorStyle {
        .colorOnly
    }

    private var effectiveRevealPalette: ProgressivePalette {
        TwoStageRevealProgressMath.neutralPalette(for: colorScheme)
    }

    private var isImageVisualReady: Bool {
        if case .downloaded = mediaNode.previewState { return true }
        if presentation.kind == .animatedImage, case .downloaded = mediaNode.downloadState { return true }
        if message.isOutgoing, !message.isWithdrawn, store.outgoingPreview(for: media.mediaID) != nil {
            return true
        }
        return false
    }

    private var isVideoPosterReady: Bool {
        if case .downloaded = mediaNode.previewState { return true }
        if mediaNode.initialPreview != nil { return true }
        if message.isOutgoing, !message.isWithdrawn, store.outgoingPreview(for: media.mediaID) != nil {
            return true
        }
        return false
    }

    private var activeDownloadByteSample: Int64? {
        guard let transfer = mediaNode.transfer, transfer.purpose == .download else { return nil }
        return max(transfer.confirmedBytes ?? 0, transfer.attemptProgress?.transferredBytes ?? 0)
    }

    private func advanceStage1FromTransferIfAvailable() {
        guard hasActiveReceiveReveal, !receiveRevealFinished,
              let transfer = mediaNode.transfer, transfer.purpose == .download else { return }
        let received = max(transfer.confirmedBytes ?? 0, transfer.attemptProgress?.transferredBytes ?? 0)
        let expected = transfer.totalBytes ?? transfer.attemptProgress?.expectedBytes ?? presentation.byteCount
        let next = TwoStageRevealProgressMath.stage1ByteProgress(
            receivedBytes: received,
            expectedBytes: expected,
            previous: receiveRevealProgress
        )
        guard next > receiveRevealProgress + 0.002 else { return }
        ReceiveRevealCompletionTracker.recordProgress(next, for: media.mediaID)
        withAnimation(.linear(duration: 0.15)) {
            receiveRevealProgress = next
        }
    }

    private func completeReceiveRevealIfNeeded() {
        guard hasActiveReceiveReveal, !receiveRevealFinished else { return }
        receiveRevealFinished = true
        ReceiveRevealCompletionTracker.markCompleted(for: media.mediaID)
        let elapsed = receiveRevealStartedAt.map { $0.duration(to: .now) } ?? .zero
        let duration = TwoStageRevealProgressMath.stage2FinishDuration(elapsed: elapsed)
        // 参考 ThumbHashStreamDemo：在 .progressivePixelReveal 内部双层交叉淡入，避免 ThumbHash → 原图跳变
        withAnimation(.easeInOut(duration: TwoStageRevealProgressMath.textureCrossfadeDuration)) {
            receiveHighResOpacity = 1.0
        }
        withAnimation(.easeOut(duration: duration)) {
            receiveRevealProgress = 1.0
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int((duration * 1000).rounded()) + 50))
            guard !Task.isCancelled else { return }
            hasActiveReceiveReveal = false
        }
    }

    private func cancelReceiveRevealOnFailure() {
        guard hasActiveReceiveReveal else { return }
        receiveRevealFinished = true
        // 失败态保持在粗像素块（0.25）而非 1.0，绝不暴露 32×32 原糊图。
        receiveRevealProgress = min(TwoStageRevealProgressMath.stage1Cap, max(0.24, receiveRevealProgress))
    }

    private func resumeReceiveRevealOnRetryIfNeeded() {
        guard !message.isOutgoing,
              thumbHashPlaceholderImage != nil,
              !ReceiveRevealCompletionTracker.isCompleted(for: media.mediaID),
              !isImageVisualReady else { return }
        hasActiveReceiveReveal = true
        receiveRevealFinished = false
        receiveHighResOpacity = 0.0
        receiveRevealStartedAt = .now
        if receiveRevealProgress >= 0.999 {
            receiveRevealProgress = TwoStageRevealProgressMath.initialProgress
        }
        Task { @MainActor in
            await runReceiveStage1AsymptoticLoop { isImageVisualReady }
        }
    }

    private func runReceiveStage1AsymptoticLoop(isReady: @escaping @MainActor () -> Bool) async {
        guard hasActiveReceiveReveal, !receiveRevealFinished else { return }
        if isReady() {
            completeReceiveRevealIfNeeded()
            return
        }
        let started = receiveRevealStartedAt ?? .now
        receiveRevealStartedAt = started
        while !Task.isCancelled && hasActiveReceiveReveal && !receiveRevealFinished && !isReady() {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, hasActiveReceiveReveal, !receiveRevealFinished, !isReady() else { break }
            if activeDownloadByteSample != nil {
                advanceStage1FromTransferIfAvailable()
                continue
            }
            let elapsed = started.duration(to: .now)
            let elapsedSeconds = Double(elapsed.components.seconds)
                + Double(elapsed.components.attoseconds) / 1e18
            let next = TwoStageRevealProgressMath.stage1AsymptoticProgress(
                elapsedSeconds: elapsedSeconds,
                previous: receiveRevealProgress
            )
            if next > receiveRevealProgress + 0.002 {
                ReceiveRevealCompletionTracker.recordProgress(next, for: media.mediaID)
                withAnimation(.linear(duration: 0.14)) {
                    receiveRevealProgress = next
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if presentation.kind == .file {
                fileAttachmentCard(mediaNode: mediaNode)
            } else if presentation.kind == .image || presentation.kind == .animatedImage {
                imageAttachment(mediaNode: mediaNode)
            } else if presentation.kind == .video {
                videoAttachment(mediaNode: mediaNode)
            } else if presentation.kind == .audio {
                VoiceMessageBubble(
                    store: store,
                    mediaNode: mediaNode,
                    message: message,
                    media: media,
                    presentation: presentation,
                    identifier: identifier
                )
            } else {
                switch mediaNode.downloadState {
                case .notDownloaded:
                    if presentation.kind == .audio {
                        Button("播放音频", systemImage: "play.circle") { streamingSheet = true }
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityIdentifier(identifier + ".play")
                    }
                    if mediaNode.transfer == nil { downloadButton(title: downloadTitle, systemImage: "arrow.down.circle") }
                case .downloading:
                    if mediaNode.transfer == nil {
                        Label("正在下载\(kindLabel)", systemImage: "arrow.down.circle")
                            .font(.caption)
                            .foregroundStyle(secondaryContentColor)
                            .accessibilityLabel("正在下载\(kindLabel)")
                            .accessibilityIdentifier(identifier)
                    }
                case .downloaded(let downloaded):
                    downloadedContent(downloaded)
                case .failed:
                    if mediaNode.transfer == nil { downloadButton(title: "重新下载\(kindLabel)", systemImage: "arrow.clockwise") }
                }
                transferSection(mediaNode: mediaNode)
            }
        }
        .environment(store)
        .onChange(of: presentedSheet != nil || streamingSheet) { _, shown in store.setMediaPresented(shown, id: coverID) }
        .foregroundStyle(usesNativeCardForeground ? Color.primary : contentColor)
        .tint(usesNativeCardForeground ? VisualStyle.accent : contentColor)
        .sheet(isPresented: $streamingSheet) {
            player(downloaded: nil)
                .platformSheetSize(.media)
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .player:
                if case .downloaded(let downloaded) = mediaNode.downloadState {
                    player(downloaded: downloaded)
                        .platformSheetSize(.media)
                }
            case .preview:
                if let item = model.preview {
                    NavigationStack(path: $quickLookPath) {
                        ResourceQuickLook(presentation: item)
                            .platformSheetHeader(item.descriptor.displayName.value, surface: .plain) {
                                EmptyView()
                            } trailing: {
                                Button("完成") { presentedSheet = nil }
                            }
                    }
                    .platformSheetSize(.media)
                }
            }
        }
        .onChange(of: presentedSheet) { _, value in
            if value == nil { Task { await model.dismissPreview() } }
        }
        .onChange(of: message.isWithdrawn) { _, withdrawn in
            if withdrawn { streamingSheet = false; presentedSheet = nil }
        }
        .task(id: [message.id, String(message.revision), media.mediaID.rawValue].joined(separator: ":")) {
            await store.loadMediaRow(media, from: message, presentation: presentation)
        }
        .onDisappear {
            store.setMediaPresented(false, id: coverID)
            store.releaseRowFiles(for: media.mediaID)
            previewRequested = false
            Task { await model.dismissPreview() }
        }
    }

    private var usesNativeCardForeground: Bool {
        isStandaloneSurface && presentation.kind == .file
    }

    @ViewBuilder
    private func transferSection(mediaNode: MediaStateNode) -> some View {
        if let transfer = mediaNode.transfer, let library {
            MessageDownloadProgress(transfer: transfer)
            if !transfer.actions.isEmpty {
                ResourceTransferControls(center: library.center, transfer: transfer).id(transfer.id)
            }
        }
    }

    @ViewBuilder
    private func fileAttachmentCard(mediaNode: MediaStateNode) -> some View {
        let displayName = presentation.resourceDescriptor?.displayName.value ?? "文件"
        let badge = FileCardStyle.resolve(fileName: displayName, contentType: presentation.contentType)
        let cardShape = RoundedRectangle(cornerRadius: isStandaloneSurface ? 14 : 12, style: .continuous)
        let primaryText: Color = usesNativeCardForeground ? .primary : contentColor
        let secondaryText: Color = usesNativeCardForeground ? .secondary : secondaryContentColor
        let downloadedMedia: DownloadedConversationMedia? = {
            if case .downloaded(let downloaded) = mediaNode.downloadState { return downloaded }
            return nil
        }()
        let subtitle: String = {
            var parts: [String] = []
            if !badge.shortLabel.isEmpty { parts.append(badge.shortLabel) }
            if presentation.byteCount > 0 { parts.append(byteCountLabel) }
            switch mediaNode.downloadState {
            case .notDownloaded:
                parts.append(mediaNode.needsAuthorization ? "联网打开" : "点击下载")
            case .downloading:
                parts.append("正在下载")
            case .downloaded:
                parts.append("已下载")
            case .failed:
                parts.append("下载失败 · 点击重试")
            }
            return parts.joined(separator: " · ")
        }()
        let cardContent = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(usesNativeCardForeground ? badge.accent.opacity(0.14) : Color.white.opacity(message.isOutgoing ? 0.2 : 0.12))
                        .frame(width: 44, height: 44)
                    Image(systemName: badge.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(usesNativeCardForeground ? badge.accent : (message.isOutgoing ? .white : badge.accent))
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryText)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.leading)
                        .accessibilityIdentifier(identifier + ".name")
                    Text(subtitle)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                fileCardTrailingIndicator(state: mediaNode.downloadState, accent: badge.accent)
            }

            if let transfer = mediaNode.transfer, let library {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                        .opacity(usesNativeCardForeground ? 0.6 : 0.25)
                    MessageDownloadProgress(transfer: transfer, expandsHorizontally: true)
                    if !transfer.actions.isEmpty {
                        ResourceTransferControls(center: library.center, transfer: transfer)
                            .id(transfer.id)
                            .font(.caption)
                    }
                }
            }

            if let failure = model.fileActionFailure {
                Text(failure)
                    .font(.caption)
                    .foregroundStyle(secondaryText)
                    .accessibilityIdentifier(identifier + ".feedback")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(width: isStandaloneSurface ? 248 : 232, alignment: .leading)
        .background(
            usesNativeCardForeground
                ? VisualStyle.incoming
                : (message.isOutgoing ? Color.white.opacity(0.14) : Color.primary.opacity(0.05)),
            in: cardShape
        )
        .overlay {
            if usesNativeCardForeground {
                cardShape
                    .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
        }
        .shadow(color: usesNativeCardForeground ? .black.opacity(0.04) : .clear, radius: 3, y: 1)
        .contentShape(cardShape)

        Group {
            if let downloaded = downloadedMedia, let descriptor = presentation.resourceDescriptor {
                Button {
                    previewRequested = true
                } label: {
                    cardContent
                }
                .buttonStyle(.plain)
                .disabled(previewRequested || model.preview != nil)
                .accessibilityLabel("查看文件，\(displayName)")
                .accessibilityValue(byteCountLabel)
                .accessibilityIdentifier(identifier + ".open")
                .task(id: previewRequested) {
                    guard previewRequested else { return }
                    defer { previewRequested = false }
                    if await model.openFilePreview(downloaded: downloaded, presentation: presentation,
                                                   descriptor: descriptor) {
                        store.mediaFileUnavailable(downloaded)
                    } else if model.preview != nil {
                        presentedSheet = .preview
                    }
                }
            } else if case .downloading = mediaNode.downloadState {
                cardContent
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("正在下载文件，\(displayName)")
                    .accessibilityIdentifier(identifier)
            } else {
                Button {
                    Task {
                        await store.downloadMedia(media, from: message)
                        if case .downloaded = mediaNode.downloadState {
                            previewRequested = true
                        }
                    }
                } label: {
                    cardContent
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mediaNode.downloadState == .failed ? "重新下载文件，\(displayName)" : "\(downloadTitle)，\(displayName)")
                .accessibilityHint("优先使用本机文件，需要时下载，\(byteCountLabel)")
                .accessibilityIdentifier(identifier)
            }
        }
    }

    @ViewBuilder
    private func fileCardTrailingIndicator(state: ConversationMediaDownloadState, accent: Color) -> some View {
        let iconColor: Color = usesNativeCardForeground ? accent : (message.isOutgoing ? .white : accent)
        let circleFill: Color = usesNativeCardForeground
            ? accent.opacity(0.12)
            : Color.white.opacity(message.isOutgoing ? 0.18 : 0.1)
        ZStack {
            Circle()
                .fill(state == .failed ? Color.red.opacity(usesNativeCardForeground ? 0.12 : 0.25) : circleFill)
                .frame(width: 30, height: 30)
            switch state {
            case .notDownloaded:
                Image(systemName: "arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(iconColor)
            case .downloading:
                ProgressView()
                    .controlSize(.small)
                    .tint(iconColor)
            case .downloaded:
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(iconColor)
            case .failed:
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(usesNativeCardForeground ? Color.red : .white)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func downloadedContent(_ downloaded: DownloadedConversationMedia) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if presentation.kind == .image || presentation.kind == .animatedImage {
                LocalMediaImagePreview(
                    downloaded: downloaded,
                    accessibilityLabel: kindLabel,
                    accessibilityValue: byteCountLabel,
                    accessibilityIdentifier: identifier + ".preview",
                    cornerRadius: isStandaloneSurface ? 14 : 10,
                    onUnavailable: { store.mediaFileUnavailable(downloaded) }
                )
            }
            if presentation.kind == .audio {
                Button(playbackTitle, systemImage: playbackSymbol) {
                    presentedSheet = .player
                }
                .font(.caption)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityHint("播放已下载到此设备的\(kindLabel)")
                .accessibilityIdentifier(identifier + ".play")
            }
            if let failure = model.fileActionFailure {
                Text(failure).font(.caption).foregroundStyle(secondaryContentColor)
                    .accessibilityIdentifier(identifier + ".feedback")
            }
        }
    }

    private var imageDimensions: LocalResourceImageDimensions? {
        if let width = presentation.resourceDescriptor?.pixelWidth,
           let height = presentation.resourceDescriptor?.pixelHeight,
           let exact = try? LocalResourceImageDimensions(width: width, height: height) {
            return exact
        }
        // 发送方在待发送阶段已持有精确原图宽高；优先沿用以避免 Pending → Committed 高度跳变。
        if message.isOutgoing, let measured = store.previewDimensions(for: media.mediaID) {
            return measured
        }
        if let thumbDimensions = ThumbHashPlaceholderCache.shared.approximateDimensions(
            for: presentation.resourceDescriptor?.thumbHash
        ) {
            return thumbDimensions
        }
        return store.previewDimensions(for: media.mediaID)
    }

    /// Preserve the original file for animated images and oversized originals.
    /// Quick Look owns decoding these formats instead of flattening frame zero.
    private var usesNativeOriginalViewer: Bool {
        guard let descriptor = presentation.resourceDescriptor else { return false }
        let largest = max(descriptor.pixelWidth ?? 0, descriptor.pixelHeight ?? 0)
        return presentation.kind == .animatedImage || largest > 4096 ||
            descriptor.byteCount > 12 * 1024 * 1024
    }

    private var cachedNativeOriginal: (@MainActor () async -> ResourcePresentation?)? {
        guard usesNativeOriginalViewer, let descriptor = presentation.resourceDescriptor else { return nil }
        return {
            guard let file = await store.cachedLocalFile(media, from: message), !Task.isCancelled else { return nil }
            do {
                let lease = try await LocalMediaShareSheet.prepareLease(file.borrowFile(), kind: presentation.kind,
                    contentType: presentation.contentType, displayName: descriptor.displayName)
                guard !Task.isCancelled else { await lease.release(); return nil }
                return ResourcePresentation(purpose: .preview, descriptor: descriptor, lease: lease)
            } catch { return nil }
        }
    }

    private var nativeOriginal: (@MainActor () async -> ResourcePresentation?)? {
        guard usesNativeOriginalViewer, let descriptor = presentation.resourceDescriptor else { return nil }
        return {
            await store.downloadMedia(media, from: message)
            guard !Task.isCancelled, case .downloaded(let file) = store.mediaDownloadState(for: media) else { return nil }
            do {
                let lease = try await LocalMediaShareSheet.prepareLease(file.borrowFile(), kind: presentation.kind,
                    contentType: presentation.contentType, displayName: descriptor.displayName)
                guard !Task.isCancelled else { await lease.release(); return nil }
                return ResourcePresentation(purpose: .preview, descriptor: descriptor, lease: lease)
            } catch { return nil }
        }
    }

    private var saveAsStickerAction: (@MainActor () async -> Void)? {
        guard let stickerStore,
              !message.isWithdrawn,
              presentation.kind == .image || presentation.kind == .animatedImage else {
            return nil
        }
        return {
            let cached = await store.cachedLocalFile(media, from: message)
            let file: DownloadedConversationMedia?
            if let cached {
                file = cached
            } else {
                await store.downloadMedia(media, from: message)
                if case .downloaded(let downloaded) = store.mediaDownloadState(for: media) {
                    file = downloaded
                } else {
                    file = nil
                }
            }
            if let roomID = try? RoomID(store.roomID),
               let messageID = try? MessageID(message.id) {
                _ = await stickerStore.saveFromMessage(
                    roomID: roomID,
                    messageID: messageID,
                    media: media,
                    presentation: presentation,
                    downloadedFile: file
                )
            }
        }
    }

    private func imageAttachment(mediaNode: MediaStateNode) -> some View {
        let cornerRadius: CGFloat = isStandaloneSurface ? 14 : 10
        let imageShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let downloadedOriginal: DownloadedConversationMedia? = {
            if case .downloaded(let downloaded) = mediaNode.downloadState { return downloaded }
            return nil
        }()
        let showsAnimatedOriginal = presentation.kind == .animatedImage && downloadedOriginal != nil
        let thumbPlaceholder = thumbHashPlaceholderImage
        #if DEBUG
        let _ = UploadRevealProgressTracker.debugSampleObserver?(media.mediaID, "committed", effectiveRevealProgress)
        #endif
        return VStack(alignment: .leading, spacing: 6) {
            ConversationImageLayout(
                dimensions: imageDimensions,
                maxHeight: ConversationImageLayout.defaultMaxHeight
            ) {
                // 使用 Color.clear 锁定 ZStack 几何边界与 ConversationImageLayout 完全一致，
                // 避免 scaledToFill 撑大 ZStack 导致阶段切换时 proxy.size 与像素网格跳动。
                Color.clear
                    .overlay {
                        if let thumbPlaceholder {
                            Image(platformImage: thumbPlaceholder)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .opacity((!isImageVisualReady || hasActiveReceiveReveal) ? 1.0 : 0.0)
                                .allowsHitTesting(false)
                                .accessibilityLabel("正在加载缩略图")
                        } else if !isImageVisualReady && mediaNode.previewState != .failed {
                            ConversationMediaPlaceholder().accessibilityLabel("正在加载缩略图")
                        }
                    }
                    .overlay {
                        // 顶层：高清预览 / 动图 / 发送端本地预览
                        if showsAnimatedOriginal, let downloadedOriginal {
                            let placeholder = mediaNode.initialPreview?.image
                                ?? (message.isOutgoing && !message.isWithdrawn ? store.outgoingPreview(for: media.mediaID) : nil)
                                ?? thumbPlaceholder
                            ZStack {
                                AnimatedMediaLeaseView(
                                    cacheKey: "msg:\(media.mediaID.rawValue)",
                                    borrowLease: {
                                        let lease = try await downloadedOriginal.borrowFile()
                                        return .init(fileURL: lease.fileURL, release: { await lease.release() })
                                    },
                                    maximumPixelSize: 540,
                                    contentMode: .fill,
                                    placeholderImage: placeholder,
                                    onUnavailable: { store.mediaFileUnavailable(downloadedOriginal) }
                                )
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .allowsHitTesting(false)

                                ZoomableConversationImage(
                                    image: placeholder,
                                    originalSize: byteCountLabel,
                                    loadCachedOriginal: { await store.cachedOriginalImage(media, from: message) },
                                    loadCachedNativeOriginal: cachedNativeOriginal,
                                    loadExpanded: { await store.expandedImage(media, from: message) },
                                    loadOriginal: { await store.originalImage(media, from: message) },
                                    loadNativeOriginal: nativeOriginal,
                                    rendersTransparentHitArea: true,
                                    onSaveAsSticker: saveAsStickerAction
                                )
                            }
                            .opacity(hasActiveReceiveReveal ? receiveHighResOpacity : 1.0)
                        } else if case .downloaded(let file) = mediaNode.previewState {
                            LocalMediaImagePreview(downloaded: file, accessibilityLabel: kindLabel,
                                accessibilityValue: byteCountLabel, accessibilityIdentifier: identifier + ".preview",
                                initialImage: mediaNode.initialPreview?.image,
                                fallbackPlaceholder: thumbPlaceholder,
                                maximumPixelSize: ConversationDetailStore.bubbleImageMaxPixelSize,
                                cornerRadius: cornerRadius,
                                loadCachedOriginal: { await store.cachedOriginalImage(media, from: message) },
                                loadCachedNativeOriginal: cachedNativeOriginal,
                                loadExpanded: { await store.expandedImage(media, from: message) },
                                loadOriginal: { await store.originalImage(media, from: message) },
                                loadNativeOriginal: nativeOriginal,
                                onSaveAsSticker: saveAsStickerAction,
                                onUnavailable: { store.imagePreviewUnavailable(file) })
                                .opacity(hasActiveReceiveReveal ? receiveHighResOpacity : 1.0)
                        } else if message.isOutgoing, !message.isWithdrawn,
                                  let pixels = store.outgoingPreview(for: media.mediaID) {
                            ZoomableConversationImage(image: pixels, originalSize: byteCountLabel,
                                loadCachedOriginal: { await store.cachedOriginalImage(media, from: message) },
                                loadCachedNativeOriginal: cachedNativeOriginal,
                                loadExpanded: { await store.expandedImage(media, from: message) },
                                loadOriginal: { await store.originalImage(media, from: message) },
                                loadNativeOriginal: nativeOriginal,
                                onSaveAsSticker: saveAsStickerAction)
                        }
                    }
                    .clipped()
                    .progressivePixelReveal(
                        progress: (!isImageVisualReady && thumbPlaceholder != nil)
                            ? min(
                                TwoStageRevealProgressMath.stage1Cap,
                                max(
                                    mediaNode.previewState == .failed ? 0.24 : TwoStageRevealProgressMath.initialProgress,
                                    effectiveRevealProgress
                                )
                            )
                            : effectiveRevealProgress,
                        densityScale: 1.0,
                        fillMode: .dissolve,
                        colorStyle: effectiveRevealColorStyle,
                        palette: effectiveRevealPalette
                    )
                    .overlay {
                        // 失败重试按钮置于像素特效外层，保持图标清晰锐利，同时底层 ThumbHash 维持粗像素态不露糊图
                        if mediaNode.previewState == .failed && !isImageVisualReady {
                            ConversationImageAvailabilityPlaceholder(availability: .retry,
                                download: {
                                    resumeReceiveRevealOnRetryIfNeeded()
                                    Task { await store.loadImagePreview(media, from: message) }
                                })
                                .accessibilityIdentifier(identifier)
                        }
                    }
                    // 必须放在 .progressivePixelReveal 外层，防止 UIViewRepresentable 定位锚点被 Metal layerEffect 栅格化出黄色禁止符
                    .messageZoomSource(media.mediaID)
            }
            .overlay(alignment: .bottom) {
                if showsCompletionBar {
                    UploadProgressOverlayBar(progress: completionRevealProgress)
                        .transition(.opacity)
                }
            }
            .background(.secondary.opacity(0.12), in: imageShape)
            .clipShape(imageShape)
            .onChange(of: isImageVisualReady) { _, ready in
                if ready { completeReceiveRevealIfNeeded() }
            }
            .onChange(of: mediaNode.previewState) { _, state in
                if state == .failed { cancelReceiveRevealOnFailure() }
            }
            .onChange(of: activeDownloadByteSample) { _, _ in
                advanceStage1FromTransferIfAvailable()
            }
            .task(id: media.mediaID) {
                UploadRevealProgressTracker.markCompleted(for: media.mediaID)
                if completionRevealProgress < 0.999 {
                    let duration = max(0.08, completionRevealDuration)
                    withAnimation(.easeOut(duration: duration)) {
                        completionRevealProgress = 1.0
                    }
                    try? await Task.sleep(for: .milliseconds(Int((duration * 1000).rounded()) + 30))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        showsCompletionBar = false
                    }
                }
                if isImageVisualReady {
                    completeReceiveRevealIfNeeded()
                } else {
                    await runReceiveStage1AsymptoticLoop { isImageVisualReady }
                }
            }
            if mediaNode.previewState == .failed, mediaNode.transfer == nil,
               ConversationDetailStore.allowsOriginalWithoutPreview(presentation) {
                ZoomableConversationImage(image: nil, originalSize: byteCountLabel,
                    loadOriginal: { await store.originalWithoutPreview(media, from: message) }, loadNativeOriginal: nativeOriginal)
                    .messageZoomSource(media.mediaID)
                    .accessibilityIdentifier(identifier + ".original")
            } else if mediaNode.previewState == .failed, mediaNode.transfer == nil,
                      mediaNode.downloadState == .notDownloaded || mediaNode.downloadState == .failed {
                downloadButton(title: "作为文件下载 · " + byteCountLabel, systemImage: "arrow.down.circle")
            }
            if let failure = model.fileActionFailure {
                Text(failure).font(.caption).foregroundStyle(secondaryContentColor)
                    .accessibilityIdentifier(identifier + ".feedback")
            }
        }
    }

    private func videoAttachment(mediaNode: MediaStateNode) -> some View {
        let downloadedMedia: DownloadedConversationMedia? = {
            if case .downloaded(let downloaded) = mediaNode.downloadState { return downloaded }
            return nil
        }()
        let downloadedPoster: DownloadedConversationMedia? = {
            if case .downloaded(let file) = mediaNode.previewState { return file }
            return nil
        }()
        let outgoingPoster = (message.isOutgoing && !message.isWithdrawn)
            ? store.outgoingPreview(for: media.mediaID)
            : nil
        let durationText = MediaDurationFormatting.formatted(presentation.resourceDescriptor?.durationMilliseconds)
        let downloadProgress: Double? = {
            guard let transfer = mediaNode.transfer, transfer.purpose == .download else { return nil }
            let received = max(transfer.confirmedBytes ?? 0, transfer.attemptProgress?.transferredBytes ?? 0)
            let expected = transfer.totalBytes ?? transfer.attemptProgress?.expectedBytes ?? presentation.byteCount
            guard expected > 0 else { return nil }
            return min(1.0, max(0.0, Double(received) / Double(expected)))
        }()

        return VideoAttachmentBubble(
            dimensions: imageDimensions,
            isStandaloneSurface: isStandaloneSurface,
            downloadState: mediaNode.downloadState,
            downloadProgress: downloadProgress,
            posterFile: downloadedPoster,
            initialPoster: mediaNode.initialPreview?.image ?? outgoingPoster,
            thumbHashPlaceholder: thumbHashPlaceholderImage,
            contentType: presentation.contentType,
            durationText: durationText,
            byteCountLabel: byteCountLabel,
            identifier: identifier,
            completionRevealProgress: effectiveRevealProgress,
            revealColorStyle: effectiveRevealColorStyle,
            revealPalette: effectiveRevealPalette,
            showsCompletionBar: showsCompletionBar,
            onDownload: { Task { await store.downloadMedia(media, from: message) } },
            onPlay: { poster in
                #if os(iOS)
                if #available(iOS 18, *), let zoomRow {
                    zoomRow.present(mediaID: media.mediaID, store: store) { close in
                        player(downloaded: downloadedMedia, poster: poster, onClose: close)
                            .preferredColorScheme(.dark)
                    }
                    return
                }
                #endif
                if downloadedMedia == nil { streamingSheet = true } else { presentedSheet = .player }
            },
            onPosterUnavailable: { file in store.imagePreviewUnavailable(file) }
        )
        .messageZoomSource(media.mediaID)
        .onChange(of: isVideoPosterReady) { _, ready in
            if ready { completeReceiveRevealIfNeeded() }
        }
        .onChange(of: mediaNode.previewState) { _, state in
            if state == .failed { cancelReceiveRevealOnFailure() }
        }
        .task(id: media.mediaID) {
            UploadRevealProgressTracker.markCompleted(for: media.mediaID)
            if completionRevealProgress < 0.999 {
                let duration = max(0.08, completionRevealDuration)
                withAnimation(.easeOut(duration: duration)) {
                    completionRevealProgress = 1.0
                }
                try? await Task.sleep(for: .milliseconds(Int((duration * 1000).rounded()) + 30))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.18)) {
                    showsCompletionBar = false
                }
            }
            if isVideoPosterReady {
                completeReceiveRevealIfNeeded()
            } else {
                await runReceiveStage1AsymptoticLoop { isVideoPosterReady }
            }
        }
    }

    private func player(
        downloaded: DownloadedConversationMedia?,
        poster: PlatformImage? = nil,
        onClose: (@MainActor () -> Void)? = nil
    ) -> LocalMediaPlayerSheet {
        var player = LocalMediaPlayerSheet(
            downloaded: downloaded,
            kind: presentation.kind,
            contentType: presentation.contentType,
            accessibilityIdentifier: identifier + ".player",
            onUnavailable: store.mediaFileUnavailable,
            poster: poster,
            onClose: onClose
        )
        if downloaded == nil {
            player.localFile = { [store, media, message] in try await store.localPlaybackFile(media, from: message) }
            player.stream = { [store, media, message] in try await store.openPlayback(media, from: message) }
            player.downloadAndReturnFile = { [store, media, message] in
                if let cached = await store.cachedLocalFile(media, from: message) {
                    return cached
                }
                await store.downloadMedia(media, from: message)
                if case .downloaded(let fetched) = store.mediaDownloadState(for: media) {
                    return fetched
                }
                return nil
            }
            player.onDownload = { [store, media, message] in
                Task { await store.downloadMedia(media, from: message) }
            }
        }
        if presentation.kind == .video {
            let contentType = presentation.contentType
            let displayName = presentation.resourceDescriptor?.displayName
            player.prepareShare = { [store, media, message] in
                let file: DownloadedConversationMedia?
                if let downloaded {
                    file = downloaded
                } else if let cached = await store.cachedLocalFile(media, from: message) {
                    file = cached
                } else {
                    await store.downloadMedia(media, from: message)
                    if case .downloaded(let fetched) = store.mediaDownloadState(for: media) {
                        file = fetched
                    } else {
                        file = nil
                    }
                }
                guard let file else { return nil }
                return try await LocalMediaShareSheet.prepareLease(
                    file.borrowFile(),
                    kind: .video,
                    contentType: contentType,
                    displayName: displayName
                )
            }
        }
        return player
    }

    @ViewBuilder
    private func downloadButton(title: String, systemImage: String) -> some View {
        Button(title, systemImage: systemImage) {
            Task {
                await store.downloadMedia(media, from: message)
                if presentation.kind == .file, case .downloaded = mediaNode.downloadState {
                    previewRequested = true
                }
            }
        }
        .font(.caption)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityHint("优先使用本机\(kindLabel)，需要时下载，\(byteCountLabel)")
        .accessibilityIdentifier(identifier)
    }

    private var contentColor: Color { message.isOutgoing ? .white : .primary }
    private var secondaryContentColor: Color { message.isOutgoing ? .white.opacity(0.85) : .secondary }

    private var kindLabel: String {
        switch presentation.kind {
        case .image: "图片"
        case .animatedImage: "动图"
        case .video: "视频"
        case .audio: "音频"
        case .file: "文件"
        }
    }

    private var downloadTitle: String {
        mediaNode.needsAuthorization ? "联网打开" : "下载\(kindLabel)"
    }

    private var byteCountLabel: String {
        presentation.byteCount > 0
            ? ByteCountFormatter.string(fromByteCount: presentation.byteCount, countStyle: .file)
            : "大小未知"
    }

    private var identifier: String {
        "im.message.media." + message.id + "." + String(index)
    }

    private var playbackTitle: String { presentation.kind == .video ? "播放视频" : "播放音频" }
    private var playbackSymbol: String { presentation.kind == .video ? "play.rectangle" : "play.circle" }
}

/// The platform controller retains its byte owner until UIKit releases the
/// actual preview hierarchy, including any dismissal transition.
#if canImport(UIKit)
struct ResourceQuickLook: UIViewControllerRepresentable {
    let presentation: ResourcePresentation
    func makeCoordinator() -> Coordinator { Coordinator(presentation: presentation) }
    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.owner = context.coordinator
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: Controller, context: Context) {}
    static func dismantleUIViewController(_ controller: Controller, coordinator: Coordinator) {
        controller.dataSource = nil
    }
    final class Controller: QLPreviewController { var owner: Coordinator? }
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        private let presentation: ResourcePresentation
        private let item: Item
        init(presentation: ResourcePresentation) { self.presentation = presentation; item = Item(presentation: presentation) }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { item }
    }
    final class Item: NSObject, QLPreviewItem {
        let previewItemURL: URL?
        let previewItemTitle: String?
        init(presentation: ResourcePresentation) {
            previewItemURL = presentation.lease.fileURL
            previewItemTitle = presentation.descriptor.displayName.value
        }
    }
}
#elseif canImport(QuickLookUI)
struct ResourceQuickLook: NSViewRepresentable {
    let presentation: ResourcePresentation

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
        view.autostarts = true
        view.previewItem = presentation.lease.fileURL as NSURL
        return view
    }

    func updateNSView(_ nsView: QLPreviewView, context: Context) {
        let url = presentation.lease.fileURL as NSURL
        if nsView.previewItem as? NSURL != url {
            nsView.previewItem = url
        }
    }

    static func dismantleNSView(_ nsView: QLPreviewView, coordinator: ()) {
        nsView.close()
    }
}
#endif

private struct FileCardStyle {
    let symbol: String
    let accent: Color
    let shortLabel: String

    static func resolve(fileName: String, contentType: String) -> Self {
        let ext = (fileName as NSString).pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let mime = contentType.lowercased()
        if ext == "pdf" || mime == "application/pdf" {
            return .init(symbol: "doc.richtext.fill", accent: Color(red: 0.88, green: 0.25, blue: 0.24), shortLabel: "PDF")
        }
        if ["doc", "docx", "rtf", "pages"].contains(ext) || mime.contains("word") {
            return .init(symbol: "doc.text.fill", accent: Color(red: 0.16, green: 0.45, blue: 0.90), shortLabel: ext.isEmpty ? "DOC" : ext.uppercased())
        }
        if ["xls", "xlsx", "csv", "numbers"].contains(ext) || mime.contains("spreadsheet") || mime.contains("excel") {
            return .init(symbol: "tablecells.fill", accent: Color(red: 0.15, green: 0.64, blue: 0.36), shortLabel: ext.isEmpty ? "XLS" : ext.uppercased())
        }
        if ["ppt", "pptx", "key"].contains(ext) || mime.contains("presentation") || mime.contains("powerpoint") {
            return .init(symbol: "chart.bar.doc.horizontal.fill", accent: Color(red: 0.90, green: 0.46, blue: 0.14), shortLabel: ext.isEmpty ? "PPT" : ext.uppercased())
        }
        if ["zip", "rar", "7z", "tar", "gz", "bz2", "xz", "dmg", "pkg"].contains(ext) || mime.contains("zip") || mime.contains("archive") || mime.contains("compressed") {
            return .init(symbol: "doc.zipper", accent: Color(red: 0.56, green: 0.36, blue: 0.86), shortLabel: ext.isEmpty ? "ZIP" : ext.uppercased())
        }
        if ["mp3", "m4a", "wav", "flac", "aac", "ogg"].contains(ext) || mime.hasPrefix("audio/") {
            return .init(symbol: "waveform", accent: Color(red: 0.88, green: 0.27, blue: 0.50), shortLabel: ext.isEmpty ? "AUDIO" : ext.uppercased())
        }
        if ["swift", "json", "xml", "yaml", "yml", "py", "js", "ts", "tsx", "jsx", "kt", "java", "go", "rs", "c", "cpp", "h", "sh", "sql", "html", "css"].contains(ext) {
            return .init(symbol: "chevron.left.forwardslash.chevron.right", accent: Color(red: 0.33, green: 0.38, blue: 0.86), shortLabel: ext.uppercased())
        }
        if ["txt", "md", "markdown", "log"].contains(ext) || mime.hasPrefix("text/") {
            return .init(symbol: "doc.plaintext.fill", accent: Color(red: 0.32, green: 0.54, blue: 0.78), shortLabel: ext.isEmpty ? "TXT" : ext.uppercased())
        }
        let label = ext.count > 0 && ext.count <= 6 ? ext.uppercased() : "文件"
        return .init(symbol: "doc.fill", accent: Color(red: 0.42, green: 0.48, blue: 0.56), shortLabel: label)
    }
}

/// 消息里只展示整个附件的进度，单个分段的字节数不能当作完整下载进度。
private struct MessageDownloadProgress: View {
    let transfer: ManagedResourceTransfer
    var expandsHorizontally: Bool = false

    var body: some View {
        if transfer.waitingReason != nil || transfer.phase != .transferring {
            Text(transfer.statusDescription).font(.caption)
        } else if let total = transfer.totalBytes, total > 0, let completed = completedBytes, completed > 0 {
            ProgressView(value: Double(min(completed, total)), total: Double(total))
                .frame(maxWidth: expandsHorizontally ? .infinity : 160)
                .accessibilityLabel("正在下载")
        } else {
            ProgressView("正在下载").font(.caption).controlSize(.small)
        }
    }

    private var completedBytes: Int64? {
        if let sample = transfer.attemptProgress, sample.partNumber == nil, sample.expectedBytes == transfer.totalBytes {
            return sample.transferredBytes
        }
        return transfer.confirmedBytes
    }
}

enum MediaDurationFormatting {
    static func formatted(_ milliseconds: Int64?) -> String? {
        guard let milliseconds, milliseconds > 0 else { return nil }
        let totalSeconds = max(1, Int((Double(milliseconds) / 1000.0).rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// 固定宽高比的视频消息气泡：未下载 / 下载中 / 已下载 / 失败统一复用 `ConversationImageLayout`，
/// 优先展示服务端封面（或发送中本地封面缓存），无服务端封面时在下载后自动提取视频首帧兜底。
private struct VideoAttachmentBubble: View {
    let dimensions: LocalResourceImageDimensions?
    let isStandaloneSurface: Bool
    let downloadState: ConversationMediaDownloadState
    let downloadProgress: Double?
    let posterFile: DownloadedConversationMedia?
    let initialPoster: PlatformImage?
    let thumbHashPlaceholder: PlatformImage?
    let contentType: String
    let durationText: String?
    let byteCountLabel: String
    let identifier: String
    let completionRevealProgress: Double
    let revealColorStyle: ProgressiveColorStyle
    let revealPalette: ProgressivePalette
    let showsCompletionBar: Bool
    let onDownload: () -> Void
    let onPlay: (PlatformImage?) -> Void
    let onPosterUnavailable: @MainActor (DownloadedConversationMedia) -> Void

    @Environment(\.imWindowSize) private var imWindowSize
    @Environment(\.mediaThumbnailCache) private var thumbnailCache
    @State private var posterModel: LocalMediaImagePreviewModel?
    @State private var fallbackFrame: PlatformImage?

    private var activePoster: PlatformImage? {
        posterModel?.image ?? initialPoster ?? fallbackFrame
    }

    private var downloadedMedia: DownloadedConversationMedia? {
        if case .downloaded(let downloaded) = downloadState { return downloaded }
        return nil
    }

    private var badgeText: String {
        if let durationText {
            return "\(durationText) · \(byteCountLabel)"
        }
        return byteCountLabel
    }

    var body: some View {
        bubbleActionContainer {
            ConversationImageLayout(
                dimensions: dimensions,
                maxHeight: DuoLayoutMetrics.mediaBubbleMaxHeight(containerHeight: imWindowSize.height)
            ) {
                ZStack {
                    if let poster = activePoster ?? thumbHashPlaceholder {
                        Image(platformImage: poster)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .progressivePixelReveal(
                                progress: completionRevealProgress,
                                densityScale: 1.0,
                                fillMode: .dissolve,
                                colorStyle: revealColorStyle,
                                palette: revealPalette
                            )
                    } else {
                        Color.black.opacity(0.78)
                    }

                    centerOverlay
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 4) {
                        Image(systemName: "video.fill")
                            .font(.caption2)
                        Text(badgeText)
                            .font(.caption2.weight(.medium))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(8)
                }
            }
            .overlay(alignment: .bottom) {
                if showsCompletionBar {
                    UploadProgressOverlayBar(progress: completionRevealProgress)
                        .transition(.opacity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: isStandaloneSurface ? 14 : 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .task(id: posterFile) {
            guard let posterFile else { return }
            let activeModel = posterModel ?? {
                let created = LocalMediaImagePreviewModel(
                    initialImage: initialPoster,
                    downloaded: posterFile,
                    maximumPixelSize: ConversationDetailStore.bubbleImageMaxPixelSize
                )
                posterModel = created
                return created
            }()
            if await activeModel.load(posterFile, cache: thumbnailCache) == .unavailable {
                onPosterUnavailable(posterFile)
            }
        }
        .task(id: downloadedMedia?.mediaID) {
            guard let downloaded = downloadedMedia, activePoster == nil else { return }
            do {
                let original = try await downloaded.borrowFile()
                let ext = UTType(mimeType: contentType)?.preferredFilenameExtension?.lowercased() ?? "mp4"
                let loaded: SendableImage?
                if let presented = try? await original.forPresentation(fileExtension: ext) {
                    await original.release()
                    loaded = await PhotoLibraryVideo.preview(at: presented.fileURL, maximumPixelSize: 640)
                    await presented.release()
                } else {
                    loaded = await PhotoLibraryVideo.preview(at: original.fileURL, maximumPixelSize: 640)
                    await original.release()
                }
                guard !Task.isCancelled else { return }
                fallbackFrame = loaded?.image
            } catch {
                // Keep dark fallback with play button if thumbnail generation fails.
            }
        }
    }

    @ViewBuilder
    private func bubbleActionContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        switch downloadState {
        case .notDownloaded:
            Button { onPlay(activePoster) } label: { content() }
                .buttonStyle(.plain)
                .accessibilityLabel("播放视频")
                .accessibilityValue(badgeText)
                .accessibilityHint("按需加载，\(byteCountLabel)")
                .accessibilityIdentifier(identifier + ".play")
                .overlay(alignment: .topTrailing) {
                    Button(action: onDownload) {
                        Image(systemName: "arrow.down.circle.fill").font(.title2)
                            .symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain).accessibilityLabel("下载完整视频")
                    .accessibilityIdentifier(identifier)
                }
        case .downloading:
            content()
                .accessibilityElement(children: .combine)
                .accessibilityLabel("正在下载视频")
                .accessibilityValue(badgeText)
                .accessibilityIdentifier(identifier)
        case .failed:
            Button(action: onDownload) { content() }
                .buttonStyle(.plain)
                .accessibilityLabel("重新下载视频")
                .accessibilityValue(badgeText)
                .accessibilityHint("优先使用本机视频，需要时下载，\(byteCountLabel)")
                .accessibilityIdentifier(identifier)
        case .downloaded:
            Button { onPlay(activePoster) } label: { content() }
                .buttonStyle(.plain)
                .accessibilityLabel("播放视频")
                .accessibilityValue(badgeText)
                .accessibilityHint("播放已下载到此设备的视频")
                .accessibilityIdentifier(identifier + ".play")
        }
    }

    @ViewBuilder
    private var centerOverlay: some View {
        switch downloadState {
        case .notDownloaded, .downloaded:
            ZStack {
                Circle()
                    .fill(.black.opacity(0.46))
                    .frame(width: 54, height: 54)
                    .overlay {
                        Circle()
                            .strokeBorder(.white.opacity(0.32), lineWidth: 1)
                    }
                Image(systemName: "play.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
                    .offset(x: 2)
            }
            .shadow(color: .black.opacity(0.32), radius: 8, y: 3)
        case .downloading:
            ZStack {
                Circle()
                    .fill(.black.opacity(0.58))
                    .frame(width: 56, height: 56)
                if let progress = downloadProgress, progress > 0 {
                    Circle()
                        .stroke(.white.opacity(0.24), lineWidth: 3)
                        .frame(width: 44, height: 44)
                    Circle()
                        .trim(from: 0, to: CGFloat(progress))
                        .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 44, height: 44)
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.15), value: progress)
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                } else {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(.white)
                }
            }
        case .failed:
            Image(systemName: "arrow.clockwise.circle.fill")
                .font(.system(size: 44))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.6))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        }
    }
}

/// 本地媒体图片预览。
///
/// 即便会话行很小，下载到的图片也可能达到数千万像素。
/// 因此在 MainActor 之外解码并降采样，且只保留有界的缩略图缓存，
