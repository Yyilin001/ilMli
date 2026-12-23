import Foundation
import IMClientKit
import IMCore
import Observation
import SwiftUI
import AVKit
import UniformTypeIdentifiers

private struct VideoBubbleShareItem: Identifiable {
    let id = UUID()
    let lease: ConversationMediaFileLease
}

struct ConversationMessageBubble: View {
    @Environment(\.stickerStore) private var stickerStore
    @Environment(\.callManager) private var callManager
    @Bindable var store: ConversationDetailStore
    let message: ConversationMessageItem
    let beginEditing: () -> Void
    let showReadReceipts: () -> Void
    let copyAttachments: () -> Void
    let beginForward: () -> Void
    @State private var exportedVideoShare: VideoBubbleShareItem?

    private var textOnly: Bool {
        !message.text.isEmpty && message.replyTo == nil && message.mentions.isEmpty &&
            message.media.isEmpty && !message.entities.contains { $0.kind == .link && $0.linkURL != nil }
    }

    private var visualMediaOnly: Bool {
        !message.isWithdrawn && message.text.isEmpty && message.replyTo == nil && message.mentions.isEmpty &&
            !message.media.isEmpty &&
            message.media.allSatisfy {
                let kind = message.presentation(for: $0).kind
                return kind == .image || kind == .animatedImage || kind == .video
            } &&
            !message.entities.contains { $0.kind == .link && $0.linkURL != nil }
    }

    private var fileOnly: Bool {
        !message.isWithdrawn && message.text.isEmpty && message.replyTo == nil && message.mentions.isEmpty &&
            !message.media.isEmpty &&
            message.media.allSatisfy { message.presentation(for: $0).kind == .file } &&
            !message.entities.contains { $0.kind == .link && $0.linkURL != nil }
    }

    private var usesStandaloneMediaSurface: Bool {
        visualMediaOnly || fileOnly
    }

    @ViewBuilder
    private var messageBody: some View {
        switch message.body {
        case .text(let text, let entities):
            if !text.isEmpty {
                Group {
                    if textOnly {
                        RichMessageText(text: text, entities: entities).modifier(MessageBubbleInsets())
                    } else {
                        RichMessageText(text: text, entities: entities)
                    }
                }
                .foregroundStyle(message.isOutgoing && !message.isWithdrawn ? Color.white : Color.primary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text)
                .accessibilityValue(Text(message.createdAt, format: .dateTime.hour().minute()))
                .accessibilityIdentifier("im.message.body.\(message.id)")
            }
        case .callRecord(let record):
            callRecordBubble(record)
        }
    }

    private func callRecordBubble(_ record: CallRecord) -> some View {
        let iconName: String = record.finalKind.isVideo ? "video.fill" : "phone.fill"
        let statusText = record.statusText(isOutgoing: message.isOutgoing)
        let isMissedIncoming = !message.isOutgoing && (record.endReason == .missed || record.endReason == .busy)
        return Button {
            guard let callManager,
                  !store.isGroupConversation,
                  let roomID = try? RoomID(store.roomID),
                  let peerUserID = store.presentationKey?.userID
            else { return }
            callManager.startCall(
                roomID: roomID,
                peerUserID: peerUserID,
                peerName: store.title,
                kind: record.finalKind
            )
        } label: {
            let iconTint: Color = isMissedIncoming
                ? VisualStyle.unreadBadge
                : (message.isOutgoing ? Color.white : Color.primary)
            let badgeFill: Color = isMissedIncoming
                ? VisualStyle.unreadBadge.opacity(0.14)
                : (message.isOutgoing ? Color.white.opacity(0.16) : Color.primary.opacity(0.08))
            HStack(spacing: 9) {
                Image(systemName: iconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(iconTint)
                    .frame(width: 26, height: 26)
                    .background(badgeFill, in: Circle())
                Text(statusText)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(isMissedIncoming ? VisualStyle.unreadBadge : (message.isOutgoing ? Color.white : Color.primary))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(record.summaryPreviewText) \(statusText)，双击回拨")
        .accessibilityIdentifier("im.message.callrecord.\(message.id)")
    }

    var body: some View {
        VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 5) {
            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 3) {
                if let replyTo = message.replyTo {
                    Label(store.replyPreview(for: replyTo), systemImage: "arrowshape.turn.up.left")
                        .font(.caption)
                        .foregroundStyle(message.isOutgoing && !message.isWithdrawn ? Color.white : Color.secondary)
                        .lineLimit(1)
                        .accessibilityLabel("回复：\(store.replyPreview(for: replyTo))")
                        .accessibilityIdentifier("im.message.reply.reference.\(message.id)")
                }
                messageBody
                if !message.mentions.isEmpty {
                    Text(mentionSummary)
                        .font(.caption)
                        .foregroundStyle(message.isOutgoing && !message.isWithdrawn ? Color.white : Color.secondary)
                        .lineLimit(2)
                        .accessibilityLabel(mentionSummary)
                        .accessibilityIdentifier("im.message.mentions.\(message.id)")
                }
                let links = Array(Set(message.entities.compactMap { entity -> URL? in
                    entity.kind == .link ? entity.linkURL : nil
                }))
                if !links.isEmpty {
                    ForEach(links, id: \.self) { url in
                        SafeLinkPreview(url: url, messageID: message.id)
                    }
                }
                if !message.media.isEmpty {
                    VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 6) {
                        ForEach(Array(message.media.enumerated()), id: \.element.mediaID) { index, media in
                            ConversationMediaAttachmentRow(
                                store: store,
                                message: message,
                                media: media,
                                presentation: message.presentation(for: media),
                                index: index,
                                isStandaloneSurface: usesStandaloneMediaSurface
                            )
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("消息附件")
                    .accessibilityValue(message.text.isEmpty
                        ? attachmentSummary + ", " + message.createdAt.formatted(.dateTime.hour().minute())
                        : attachmentSummary)
                    .accessibilityIdentifier("im.message.attachments.\(message.id)")
                }
            }
            .modifier(OptionalMessageBubbleSurface(
                enabled: !usesStandaloneMediaSurface,
                isOutgoing: message.isOutgoing,
                isWithdrawn: message.isWithdrawn,
                hasPaddedText: textOnly
            ))
            .contextMenu { messageActions }
            .sheet(item: $exportedVideoShare) { item in
                LocalMediaShareSheet(lease: item.lease)
            }
            MessageTimestamp(message: message)
            if message.isForwarded {
                Label("转发的消息", systemImage: "arrowshape.turn.up.right")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("im.message.forwarded.\(message.id)")
            }
            if store.isGroupConversation && message.isPinnedInGroup {
                Label("已置顶", systemImage: "pin.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("im.group.message.pinned.\(message.id)")
            }
        }
    }

    @ViewBuilder
    private var messageActions: some View {
        if !message.isWithdrawn {
            #if os(iOS)
            if message.media.contains(where: { message.presentation(for: $0).kind == .audio }) {
                let earpiece = VoiceMessagePlaybackController.shared.useEarpiece
                Button(
                    earpiece ? "扬声器播放" : "听筒播放",
                    systemImage: earpiece ? "speaker.wave.2" : "ear"
                ) {
                    VoiceMessagePlaybackController.shared.setUseEarpiece(!earpiece)
                }
                .accessibilityIdentifier("im.message.voice.route.\(message.id)")
            }
            #endif
            Button("回复", systemImage: "arrowshape.turn.up.left") { store.composer.beginReply(to: message) }
                .accessibilityIdentifier("im.message.reply.\(message.id)")
        }
        if message.isOutgoing && store.isGroupConversation && !message.isWithdrawn {
            Button("查看已读", systemImage: "checkmark.message") { showReadReceipts() }
                .accessibilityIdentifier("im.message.group-readers.\(message.id)")
        }
        if !message.isWithdrawn {
            Button("转发", systemImage: "arrowshape.turn.up.right") { beginForward() }
                .accessibilityIdentifier("im.message.forward.\(message.id)")
        }
        if store.canCopyAttachments(message) {
            Button("复制附件", systemImage: "doc.on.doc") { copyAttachments() }
                .accessibilityIdentifier("im.message.copy.\(message.id)")
        }
        if store.canEditMessage(message) {
            Button("编辑", systemImage: "pencil") { beginEditing() }
                .accessibilityIdentifier("im.message.edit.\(message.id)")
        }
        if store.canWithdrawMessage(message) {
            Button("撤回", systemImage: "arrow.uturn.backward", role: .destructive) {
                Task { await store.withdrawMessage(message) }
            }
            .disabled(!store.canWithdrawMessage(message))
            .accessibilityValue(store.isMessageActionInFlight(message) ? "正在保存消息操作" : "")
            .accessibilityIdentifier("im.message.withdraw.\(message.id)")
        }
        if !message.isWithdrawn {
            if let stickerStore,
               let imageMedia = message.media.first(where: {
                   let kind = message.presentation(for: $0).kind
                   return kind == .image || kind == .animatedImage
               }) {
                let presentation = message.presentation(for: imageMedia)
                Button("存为表情包", systemImage: "face.smiling") {
                    Task {
                        let cached = await store.cachedLocalFile(imageMedia, from: message)
                        let file: DownloadedConversationMedia?
                        if let cached {
                            file = cached
                        } else {
                            await store.downloadMedia(imageMedia, from: message)
                            if case .downloaded(let downloaded) = store.mediaDownloadState(for: imageMedia) {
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
                                media: imageMedia,
                                presentation: presentation,
                                downloadedFile: file
                            )
                        }
                    }
                }
                .accessibilityIdentifier("im.message.save-sticker.\(message.id)")
            }
            if let videoMedia = message.media.first(where: { message.presentation(for: $0).kind == .video }) {
                let presentation = message.presentation(for: videoMedia)
                Button("保存或分享视频", systemImage: "square.and.arrow.up") {
                    Task {
                        let file: DownloadedConversationMedia?
                        if let cached = await store.cachedLocalFile(videoMedia, from: message) {
                            file = cached
                        } else {
                            await store.downloadMedia(videoMedia, from: message)
                            if case .downloaded(let downloaded) = store.mediaDownloadState(for: videoMedia) {
                                file = downloaded
                            } else {
                                file = nil
                            }
                        }
                        guard let file else { return }
                        if let lease = try? await LocalMediaShareSheet.prepareLease(
                            file.borrowFile(),
                            kind: .video,
                            contentType: presentation.contentType,
                            displayName: presentation.resourceDescriptor?.displayName
                        ) {
                            exportedVideoShare = VideoBubbleShareItem(lease: lease)
                        }
                    }
                }
                .accessibilityIdentifier("im.message.share-video.\(message.id)")
            }
            Button("收藏", systemImage: "star") { Task { await store.createFavorite(message) } }
            .accessibilityIdentifier("im.message.favorite.\(message.id)")
            if store.groupManagement.canManageMessages && !message.isWithdrawn {
                Button("管理移除消息", systemImage: "trash", role: .destructive) {
                    Task { await store.groupManagement.prepareMessageRemoval(message) }
                }
                .accessibilityIdentifier("im.group.message.remove.\(message.id)")
            }
            if store.groupManagement.canPin(message) {
                Button(message.isPinnedInGroup ? "取消置顶消息" : "置顶消息", systemImage: message.isPinnedInGroup ? "pin.slash" : "pin") { Task { await store.groupManagement.pinInGroup(message) } }
                    .accessibilityIdentifier("im.group.message.pin.\(message.id)")
            }
        }
    }

    private var attachmentSummary: String {
        let images = message.mediaPresentations.filter { $0.kind == .image || $0.kind == .animatedImage }.count
        let videos = message.mediaPresentations.filter { $0.kind == .video }.count
        let audio = message.mediaPresentations.filter { $0.kind == .audio }.count
        let files = message.media.count - images - videos - audio
        let components = [
            images > 0 ? "\(images) 张图片" : nil,
            videos > 0 ? "\(videos) 个视频" : nil,
            audio > 0 ? "\(audio) 个音频" : nil,
            files > 0 ? "\(files) 个文件" : nil,
        ].compactMap { $0 }
        return components.joined(separator: "、")
    }

    private var mentionSummary: String {
        let userCount = message.mentions.reduce(into: 0) { count, target in
            if case .user = target { count += 1 }
        }
        let includesEveryone = message.mentions.contains(.everyone)
        switch (includesEveryone, userCount) {
        case (true, 0): return "提及所有人"
        case (true, _): return "提及所有人及 \(userCount) 位成员"
        case (false, _): return "提及 \(userCount) 位成员"
        }
    }
}

struct MessageTimestamp: View {
    let message: ConversationMessageItem

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if message.isOutgoing {
                // 回执只改变可见性，保持时间位置和消息行尺寸不变。
                Text("已读")
                    .opacity(message.isReadByPeer ? 1 : 0)
                    .accessibilityHidden(!message.isReadByPeer)
                    .accessibilityLabel("对方已读")
                    .accessibilityIdentifier("im.message.read.\(message.id)")
            }
            // 消息正文或附件摘要已经向 VoiceOver 提供时间。
            Text(message.createdAt, format: .dateTime.hour().minute())
                .accessibilityHidden(true)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 4)
    }
}
