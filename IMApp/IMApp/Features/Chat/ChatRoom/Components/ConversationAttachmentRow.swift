import Foundation
import IMClientKit
import IMCore
import Observation
import SwiftUI
import AVKit
import UniformTypeIdentifiers

struct ConversationAttachmentRow: View {
    @Bindable var store: ConversationComposerStore
    let attachment: ConversationAttachmentItem
    @State private var model = ConversationAttachmentRowModel()
    @State private var isPreviewingVideo = false
    @State private var isPreviewingPhoto = false

    private var isImage: Bool {
        attachment.attachment.contentType.hasPrefix("image/")
    }

    private var isGIF: Bool {
        attachment.attachment.contentType == "image/gif"
    }

    private var isVideo: Bool {
        attachment.attachment.contentType.hasPrefix("video/")
    }

    private var isVisualMedia: Bool {
        isImage || isVideo
    }

    var body: some View {
        let removalLabel = "移除附件 " + attachment.displayName
        let removeIdentifier = "im.message.attachment.remove." + attachment.id.uuidString
        ZStack(alignment: .topTrailing) {
            Group {
                if isVisualMedia {
                    visualMediaCard
                } else {
                    fileAttachmentCard
                }
            }
            .padding(.top, 6)
            .padding(.trailing, 6)

            Button {
                Task { await store.removeAttachment(id: attachment.id) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color.black.opacity(0.68), in: Circle())
                    .overlay {
                        Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
                    }
            }
            .buttonStyle(.plain)
            .frame(width: 30, height: 30, alignment: .topTrailing)
            .contentShape(Rectangle())
            .disabled(store.isSending)
            .opacity(store.isSending ? 0.4 : 1)
            .accessibilityLabel(removalLabel)
            .accessibilityIdentifier(removeIdentifier)
        }
        .contextMenu {
            if store.attachments.count > 1 {
                Button("向前移动", systemImage: "arrow.left") {
                    store.moveAttachment(id: attachment.id, step: -1)
                }
                .disabled(store.isSending || store.attachments.first?.id == attachment.id)

                Button("向后移动", systemImage: "arrow.right") {
                    store.moveAttachment(id: attachment.id, step: 1)
                }
                .disabled(store.isSending || store.attachments.last?.id == attachment.id)
            }
            Button("移除", systemImage: "trash", role: .destructive) {
                Task { await store.removeAttachment(id: attachment.id) }
            }
            .disabled(store.isSending)
        }
        .task(id: attachment.id) {
            await model.load(attachment: attachment) { id in
                try await store.borrowAttachment(id: id)
            }
        }
        .sheet(isPresented: $isPreviewingVideo) {
            StagedVideoPreviewSheet(
                displayName: attachment.displayName,
                contentType: attachment.attachment.contentType,
                borrow: { try await store.borrowAttachment(id: attachment.id) }
            )
            .platformSheetSize(.media)
        }
        .sheet(isPresented: $isPreviewingPhoto) {
            StagedPhotoPreviewSheet(
                displayName: attachment.displayName,
                byteCount: attachment.attachment.byteCount,
                fallbackImage: resolvedPreview,
                borrow: { try await store.borrowAttachment(id: attachment.id) }
            )
            .platformSheetSize(.media)
        }
    }

    private var resolvedPreview: PlatformImage? {
        model.preview ?? StagedAttachmentPreviewCache.shared.image(for: attachment.attachment.localAssetID.value)
    }

    private var visualMediaCard: some View {
        Button {
            if isVideo {
                isPreviewingVideo = true
            } else {
                isPreviewingPhoto = true
            }
        } label: {
            ZStack {
                if let preview = resolvedPreview {
                    Image(platformImage: preview)
                        .resizable()
                        .scaledToFill()
                } else {
                    VisualStyle.incoming
                        .overlay {
                            Image(systemName: isVideo ? "video.fill" : "photo")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                }

                if isVideo {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(Color.black.opacity(0.48), in: Circle())
                }

                if attachment.state == .uploading {
                    Color.black.opacity(0.42)
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else if attachment.state == .failed {
                    Color.black.opacity(0.48)
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.red)
                }
            }
            .frame(width: 76, height: 76)
            .overlay(alignment: .bottomLeading) {
                mediaCornerBadge
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel((isVideo ? "预览视频 " : "预览图片 ") + attachment.displayName)
        .accessibilityValue(attachmentStatusText(for: attachment.state))
    }

    @ViewBuilder
    private var mediaCornerBadge: some View {
        let badgeText: String? = if isVideo {
            MediaDurationFormatting.formatted(attachment.attachment.durationMilliseconds)
                ?? ResourceDisplay.bytes(attachment.attachment.byteCount)
        } else if isGIF {
            "GIF"
        } else {
            ResourceDisplay.bytes(attachment.attachment.byteCount)
        }
        if let badgeText {
            Text(badgeText)
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.56), in: Capsule())
                .padding(5)
        }
    }

    private var fileAttachmentCard: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(VisualStyle.incoming)
                .overlay {
                    Image(systemName: attachmentIcon(for: attachment.state))
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(attachmentColor(for: attachment.state))
                }
                .frame(width: 42, height: 42)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(attachment.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(attachmentStatusText(for: attachment.state))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10)
        .frame(width: 196, height: 76)
        .background(VisualStyle.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("附件 " + attachment.displayName)
        .accessibilityValue(attachmentStatusText(for: attachment.state))
    }

    private func attachmentIcon(for state: ConversationAttachmentItem.State) -> String {
        switch state {
        case .staged: "doc.fill"
        case .uploading: "arrow.up.circle.fill"
        case .available: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private func attachmentColor(for state: ConversationAttachmentItem.State) -> Color {
        switch state {
        case .staged: VisualStyle.AccountIcon.favorites
        case .uploading: .blue
        case .available: VisualStyle.AccountIcon.security
        case .failed: .red
        }
    }

    private func attachmentStatusText(for state: ConversationAttachmentItem.State) -> String {
        switch state {
        case .staged, .available:
            let bytes = ResourceDisplay.bytes(attachment.attachment.byteCount)
            if let duration = MediaDurationFormatting.formatted(attachment.attachment.durationMilliseconds) {
                return "\(duration) · \(bytes)"
            }
            return bytes
        case .uploading:
            return "正在上传"
        case .failed:
            return "上传失败，可重试"
        }
    }
}

/// 待发送草稿图片的大图预览页。
@MainActor
private struct StagedPhotoPreviewSheet: View {
    let displayName: String
    let byteCount: Int64
    let fallbackImage: PlatformImage?
    let borrow: @MainActor () async throws -> ResourceFileLease

    @Environment(\.dismiss) private var dismiss
    @State private var fullImage: PlatformImage?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image = fullImage ?? fallbackImage {
                    Image(platformImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if failed {
                    ContentUnavailableView("暂时无法预览图片", systemImage: "photo")
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
            .environment(\.colorScheme, .dark)
            .platformSheetHeader(ResourceDisplay.bytes(byteCount), surface: .plain) {
                EmptyView()
            } trailing: {
                Button("完成") { dismiss() }
            }
        }
        .task {
            do {
                let lease = try await borrow()
                let url = lease.fileURL
                let decoded = await Task.detached(priority: .userInitiated) { () -> SendableImage? in
                    guard !Task.isCancelled,
                          let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                          let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: 2_048,
                            kCGImageSourceShouldCacheImmediately: true
                          ] as CFDictionary) else { return nil }
                    return SendableImage(image: PlatformImage.from(cgImage: cgImage))
                }.value
                await lease.release()
                guard !Task.isCancelled else { return }
                if let decoded {
                    fullImage = decoded.image
                } else if fallbackImage == nil {
                    failed = true
                }
            } catch {
                if fallbackImage == nil { failed = true }
            }
        }
    }
}

/// 待发送草稿视频的本地预览播放器。
@MainActor
private struct StagedVideoPreviewSheet: View {
    let displayName: String
    let contentType: String
    let borrow: @MainActor () async throws -> ResourceFileLease

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var lease: ResourceFileLease?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if failed {
                    ContentUnavailableView("暂时无法预览视频", systemImage: "play.slash")
                } else if let player {
                    VideoPlayer(player: player)
                } else {
                    ProgressView("正在加载预览…")
                        .tint(.white)
                        .foregroundStyle(.white)
                }
            }
            .environment(\.colorScheme, .dark)
            .platformSheetHeader(displayName, surface: .plain) {
                EmptyView()
            } trailing: {
                Button("完成") { dismiss() }
            }
        }
        .task {
            VoiceMessagePlaybackController.shared.stop()
            do {
                let original = try await borrow()
                let ext = UTType(mimeType: contentType)?.preferredFilenameExtension?.lowercased() ?? "mp4"
                let active: ResourceFileLease
                if let presented = try? await original.forPresentation(fileExtension: ext) {
                    await original.release()
                    active = presented
                } else {
                    active = original
                }
                guard !Task.isCancelled else {
                    await active.release()
                    return
                }
                lease = active
                let avPlayer = AVPlayer(url: active.fileURL)
                player = avPlayer
                avPlayer.play()
            } catch is CancellationError {
                return
            } catch {
                failed = true
            }
        }
        .onDisappear {
            player?.pause()
            player?.replaceCurrentItem(with: nil)
            player = nil
            let released = lease
            lease = nil
            Task { await released?.release() }
        }
    }
}
