import Foundation
import IMClientKit
import IMCore
import Observation
import SwiftUI
import AVKit
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#endif

struct ConversationDetailView: View {
    @Environment(\.accountResourceLibrary) private var resourceLibrary
    @Environment(\.stickerStore) private var stickerStore
    @Environment(\.callManager) private var callManager
    private enum PresentedDetailSheet: Identifiable {
        case groupReadReceipts(ConversationMessageItem)
        case edit(ConversationMessageItem)
        case forward
        case copyAttachments(ConversationMessageItem)

        var id: String {
            switch self {
            case .groupReadReceipts(let message):
                "groupReadReceipts-\(message.id)"
            case .edit(let message):
                "edit-\(message.id)"
            case .copyAttachments(let message):
                "copyAttachments-\(message.id)"
            case .forward:
                "forward"
            }
        }
    }

    @Environment(\.userInteractionContext) private var userContext
    @Environment(\.dynamicTypeSize) private var contentTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var timelineIsPresented = false
    @State private var visibleMessage: VisibleConversationMessage?
    @State private var peerActions: UserProfileActionStore?
    @Bindable var store: ConversationDetailStore
    @State private var presentedDetailSheet: PresentedDetailSheet?
    @State private var isPresentingAttachmentImporter = false
    private enum DraftRawMediaSource {
        case photo(OriginalLibraryPhoto)
        case video(RawPhotoLibraryVideo)

        func cleanup() {
            switch self {
            case .photo(let photo): photo.cleanup()
            case .video(let video): video.cleanup()
            }
        }
    }

    @State private var isPresentingPhotoPicker = false
    @State private var originalPhotos = false
    @State private var isSwitchingOriginalQuality = false
    @State private var rawMediaSources: [UUID: DraftRawMediaSource] = [:]
    @State private var photoBatch = ChatPhotoBatch()
    @State private var isPresentingCamera = false
    @State private var voiceRecorder = VoiceRecorderEngine()
    @State private var isCancellingVoiceHold = false
    @State private var isStickerPickerPresented = false
    #if os(iOS)
    private enum ComposerBottomTray: Equatable {
        case stickers
        case options
    }
    @State private var activeBottomTray: ComposerBottomTray? = nil
    @State private var isKeyboardVisible = false
    @State private var lastKeyboardBottomInset: CGFloat = 280
    @State private var keptTrayBehindKeyboard: ComposerBottomTray? = nil
    @State private var bottomDockAnimation = ChatBottomDockAnimation()
    @State private var dockController = ChatBottomDockController()
    #endif
    @State private var isImportingPhotos = false
    @State private var photoSelectionLimit = 1
    @State private var focusedMessageID: String?
    @State private var showsMentionInput = false
    @State private var followsOwnSend = false
    @State private var latestScrollRequest = 0
    #if os(macOS)
    @State private var isDropTargeted = false
    #endif
    private let initiallyFocusedMessageID: String?

    init(store: ConversationDetailStore, initiallyFocusedMessageID: String? = nil) {
        self.store = store
        self.initiallyFocusedMessageID = initiallyFocusedMessageID
        _focusedMessageID = State(initialValue: initiallyFocusedMessageID)
    }

    private enum PresentedConfirmation: Identifiable {
        case removeMessage(GroupManagementStore.MessageRemovalProposal)
        case pin(GroupManagementStore.PinProposal)

        var id: String {
            switch self {
            case .removeMessage(let proposal): "remove-\(proposal.id)"
            case .pin(let proposal): "pin-\(proposal.id)"
            }
        }
    }

    private var activeConfirmation: PresentedConfirmation? {
        if let proposal = store.groupManagement.messageRemovalProposal { return .removeMessage(proposal) }
        if let proposal = store.groupManagement.pendingPin { return .pin(proposal) }
        return nil
    }

    private var confirmationTitle: String {
        switch activeConfirmation {
        case .removeMessage: "管理移除这条消息？"
        case .pin(let proposal): proposal.baseline.isPinned ? "取消置顶这条消息？" : "置顶这条消息？"
        case nil: ""
        }
    }

    var body: some View {
        Group {
            switch store.state {
            case .loading:
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                VStack(spacing: 12) {
                    ContentUnavailableView("无法读取本地消息", systemImage: "exclamationmark.triangle")
                    Button("重试") { Task { await store.refresh() } }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                conversationTimeline
                    .safeAreaInset(edge: .top, spacing: 0) {
                        #if os(iOS)
                        if store.isGroupConversation && contentTypeSize > .large {
                            Text(store.title)
                                .font(.headline)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal)
                                .padding(.vertical, 6)
                                .background(VisualStyle.surface)
                                .accessibilityAddTraits(.isHeader)
                        }
                        #endif
                        if let peerActions, let key = store.presentationKey, peerActions.relationship != nil, peerActions.relationship != .friend {
                            HStack(spacing: 12) {
                                Text(peerActions.relationshipTitle).font(.footnote).foregroundStyle(.secondary)
                                Spacer()
                                Button(peerActions.relationship == .stranger ? "添加好友" : "查看资料") { userContext?.navigation.push(ConversationDetailDestination.profile(key)) }
                                    .font(.footnote.weight(.semibold))
                                    .accessibilityIdentifier("im.chat.relationship-action")
                            }
                            .padding(.horizontal)
                            .padding(.vertical, 10)
                            .background(VisualStyle.surface)
                            .accessibilityIdentifier("im.chat.relationship-banner")
                        }
                    }
            }
        }
        .pageSurface()
        .authorPresentationPage(context: store.authorPresentationContext)
        .overlay(alignment: .top) {
            if let notice = store.messageActionNotice {
                Text(notice.text)
                    .font(.subheadline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding()
                    .allowsHitTesting(false)
                    .task(id: notice.id) {
                        announceAccessibilityAnnouncement(notice.text)
                        do { try await Task.sleep(for: .seconds(3)) } catch { return }
                        if store.messageActionNotice?.id == notice.id { store.messageActionNotice = nil }
                    }
            }
        }
        #if os(macOS)
        .navigationTitle(store.presentationKey != nil || store.isGroupConversation ? "" : "会话")
        #else
        .navigationTitle(store.isGroupConversation ? store.title : "会话")
        .toolbar(.visible, for: .navigationBar)
        #endif
        .platformInlineNavigationTitle()
        .toolbar {
            conversationPrincipalToolbar
            conversationToolbar
        }
        .sheet(item: $presentedDetailSheet) { sheet in
            Group {
                switch sheet {
                case .groupReadReceipts(let message):
                    GroupReadReceiptsSheet(store: store.groupReadReceipts, message: message)
                        .platformSheetSize(.standard)
                case .edit(let message):
                    MessageEditSheet(store: store, message: message)
                        .platformSheetSize(.compact)
                case .copyAttachments(let message):
                    CopyAttachmentsSheet(store: store, message: message)
                        .platformSheetSize(.standard)
                case .forward:
                    ForwardMessagesSheet(store: store)
                        .platformSheetSize(.standard)
                }
            }
        }
        .task(id: store.presentationKey) {
            guard let key = store.presentationKey else { return }
            peerActions = userContext?.contacts.profileActions(for: key.userID)
            await peerActions?.run()
        }
        .fileImporter(
            isPresented: $isPresentingAttachmentImporter,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            Task { await store.composer.stageAttachment(from: url) }
        }
        .photoAndVideoLibraryPicker(isPresented: $isPresentingPhotoPicker,
                                    maximumSelectionCount: photoSelectionLimit, original: originalPhotos, batch: photoBatch) { media in
            await stageSelectedMedia(media)
        }
        .onChange(of: store.composer.attachments.map(\.id)) { _, activeIDs in
            pruneRawMediaSources(keeping: Set(activeIDs))
        }
        .chatCameraPicker(isPresented: $isPresentingCamera, isImporting: $isImportingPhotos) { media in
            await stageSelectedMedia(media)
        }
        .task(id: store.roomID) { _ = await store.composer.restoreDraft() }
        .task(id: store.roomID) { await store.observeProjectionChanges(skipInitialCatchUpGate: focusedMessageID != nil) }
        .task(id: store.roomID) { await store.pollVisibleHybridGroupEvents() }
        .task(id: store.composer.trackedSendIntentID) { await store.composer.observeSendConfirmation() }
        .task(id: store.composer.pendingResourceSendPage) { await store.observeResourceSends() }
        .task(id: store.composer.observesUploads) { await store.composer.observeUploadProgress() }
        .task(id: store.roomID) {
            if let resourceLibrary { await store.observeDownloads(in: resourceLibrary.center) }
        }
        .task(id: store.messages.last?.id) {
            await promotePendingLocalStickersIfNeeded()
        }
        .onAppear {
            timelineIsPresented = true
            store.groupManagement.beginMessageRemovalPage()
            voiceRecorder.onAutoComplete = { clip in
                sendRecordedVoice(clip)
            }
            if let target = userContext?.navigation.takeSearchResult(for: store.roomID) {
                focusMessage(target)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                voiceRecorder.cancel()
                isCancellingVoiceHold = false
                VoiceMessagePlaybackController.shared.stop()
            }
        }
        .onChange(of: store.roomID) { previousRoom, _ in
            voiceRecorder.cancel()
            isCancellingVoiceHold = false
            isStickerPickerPresented = false
            clearAllRawMediaSources()
            #if os(iOS)
            activeBottomTray = nil
            keptTrayBehindKeyboard = nil
            #endif
            VoiceMessagePlaybackController.shared.stopIfInRoom(previousRoom)
        }
        .onChange(of: store.composer.sendingRestricted) { _, restricted in
            #if os(iOS)
            if restricted {
                activeBottomTray = nil
                keptTrayBehindKeyboard = nil
            }
            #endif
        }
        .task(id: readableMessage) {
            if let readableMessage {
                await store.reportVisibleMessage(readableMessage)
            } else {
                store.stopReportingVisibleMessages()
            }
        }
        .onDisappear {
            timelineIsPresented = false
            voiceRecorder.cancel()
            isCancellingVoiceHold = false
            isStickerPickerPresented = false
            clearAllRawMediaSources()
            #if os(iOS)
            activeBottomTray = nil
            isKeyboardVisible = false
            keptTrayBehindKeyboard = nil
            #endif
            VoiceMessagePlaybackController.shared.stopIfInRoom(store.roomID)
            store.messageActionNotice = nil
            store.groupManagement.endMessageRemovalPage()
            store.cancelInitialImagePreviews()
            store.stopReportingVisibleMessages()
            visibleMessage = nil
        }
        .task(id: store.roomID) {
            await store.groupManagement.loadGroupMembers()
            guard !Task.isCancelled else { return }
            await store.groupManagement.loadGroupRolePolicies()
        }
        .task(id: store.groupManagement.messageRemovalProposal?.expires) {
            guard let expires = store.groupManagement.messageRemovalProposal?.expires else { return }
            do { try await Task.sleep(until: expires, clock: .continuous) }
            catch { return }
            if store.groupManagement.messageRemovalProposal?.expires == expires { store.groupManagement.messageRemovalProposal = nil }
        }
        .confirmationDialog(confirmationTitle,
                            isPresented: Binding(get: { activeConfirmation != nil }, set: { if !$0 {
                                store.groupManagement.messageRemovalProposal = nil
                                store.groupManagement.pendingPin = nil
                            } }), titleVisibility: .visible, presenting: activeConfirmation) { confirmation in
            switch confirmation {
            case .removeMessage(let proposal):
                Button("移除消息", role: .destructive) {
                    Task { await store.groupManagement.confirmMessageRemoval(proposal) }
                }
                Button("取消", role: .cancel) { store.groupManagement.messageRemovalProposal = nil }
            case .pin(let proposal):
                Button(proposal.baseline.isPinned ? "取消置顶" : "置顶") {
                    Task { await store.groupManagement.confirmPinInGroup(proposal) }
                }
                Button("取消", role: .cancel) { store.groupManagement.invalidatePin() }
            }
        } message: { confirmation in
            if case .removeMessage = confirmation {
                Text("移除后，所有群成员都将无法查看这条消息。")
            }
        }
        .task(id: store.roomID) { await store.groupManagement.observeGroupCapabilities() }
        .task(id: store.roomID) { await store.groupManagement.observeMembership() }
        .task(id: store.roomID) { await store.groupManagement.observeMemberAdministration() }
        .task(id: store.roomID) { await store.liveActivity.observe() }
        .task(id: focusedMessageID) {
            guard let focusedMessageID else { return }
            await store.loadTimeline(containing: focusedMessageID)
        }
        .onChange(of: initiallyFocusedMessageID) { _, next in
            guard let next else { return }
            focusMessage(next)
        }
        #if os(macOS)
        .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
            handleMacAttachmentDrop(providers)
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        Label("松开以添加为消息附件", systemImage: "arrow.down.doc.fill")
                            .font(.headline)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(.regularMaterial, in: Capsule())
                    }
                    .padding(16)
                    .allowsHitTesting(false)
            }
        }
        #endif
    }

    private func focusMessage(_ id: String) {
        if focusedMessageID == id {
            focusedMessageID = nil
            Task { @MainActor in focusedMessageID = id }
        } else {
            focusedMessageID = id
        }
    }

    private var headerActivityText: String? {
        if !store.liveActivity.typingUserIDs.isEmpty {
            if store.isGroupConversation {
                return store.liveActivity.typingUserIDs.count == 1 ? "有人正在输入…" : "多位成员正在输入…"
            }
            return "对方正在输入…"
        }
        guard !store.isGroupConversation, let presence = store.liveActivity.peerPresence else { return nil }
        return presence.isOnline ? "在线" : "离线"
    }

    @ViewBuilder
    private var headerActivity: some View {
        if let text = headerActivityText {
            Text(text)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityLabel(store.isGroupConversation ? "会话状态" : "对方状态")
                .accessibilityValue(text)
                .accessibilityIdentifier(store.liveActivity.typingUserIDs.isEmpty ? "im.conversation.presence" : "im.conversation.typing")
        }
    }

    private var readableMessage: VisibleConversationMessage? {
        guard timelineIsPresented, scenePhase == .active, presentedDetailSheet == nil,
              activeConfirmation == nil, !isPresentingAttachmentImporter,
              !isPresentingPhotoPicker, !isPresentingCamera, store.coveringMedia.isEmpty else { return nil }
        return visibleMessage
    }

    private var conversationTimeline: some View {
        // UIKit-hosted cells have their own SwiftUI environment.
        let navigation = userContext?.navigation
        return ChatTimelineScroll(
            snapshot: .init(timeline: store.timeline, pending: store.composer.pendingResourceSends,
                            revision: store.timelineRevision),
            roomID: store.roomID, visibleMessage: $visibleMessage,
            historical: store.isBrowsingHistoricalTimeline, focusedMessageID: $focusedMessageID,
            followsOwnSend: $followsOwnSend, latestRequest: latestScrollRequest,
            canLoadOlder: store.canLoadOlderTimeline && !store.isLoadingOlderTimeline && !store.isLoadingNewerTimeline && !store.isReturningToLatestTimeline,
            loadOlder: { await store.loadOlderTimeline() },
            canLoadNewer: store.canLoadNewerTimeline && !store.isLoadingNewerTimeline && !store.isLoadingOlderTimeline && !store.isReturningToLatestTimeline,
            loadNewer: { await store.loadNewerTimeline() },
            bottomTrayHeight: activeBottomTrayHeight,
            bottomTrayContentHeight: displayedBottomTrayContentHeight,
            keepsTrayVisible: keepsBottomTrayVisible,
            isKeyboardTrackingEnabled: isKeyboardDockTrackingEnabled,
            bottomTrayAnimation: resolvedBottomDockAnimation,
            dockController: resolvedDockController,
            onKeyboardMetricsChanged: { visible, heightAboveSafeArea in
                #if os(iOS)
                if heightAboveSafeArea >= 180 {
                    lastKeyboardBottomInset = heightAboveSafeArea
                }
                isKeyboardVisible = visible
                if visible, let active = activeBottomTray {
                    keptTrayBehindKeyboard = active
                    activeBottomTray = nil
                } else if !visible && activeBottomTray == nil {
                    keptTrayBehindKeyboard = nil
                }
                #endif
            },
            onKeyboardDidShow: {
                #if os(iOS)
                if keptTrayBehindKeyboard != nil {
                    keptTrayBehindKeyboard = nil
                }
                #endif
            },
            onInteractWithTimeline: {
                #if os(iOS)
                if activeBottomTray != nil {
                    dismissBottomTrayAnimated()
                }
                #else
                if isStickerPickerPresented {
                    withAnimation(Self.stickerTrayAnimation) {
                        isStickerPickerPresented = false
                    }
                }
                #endif
            }
        ) {
            VStack(spacing: 8) {
                if store.composer.pendingResourceSendPage > 0 {
                    Button("较新的待处理发送") { store.composer.previousPendingResourceSendPage() }
                }
                if store.composer.hasNextPendingResourceSendPage {
                    Button("查看更多待处理发送") { store.composer.nextPendingResourceSendPage() }
                }
                if store.isLoadingOlderTimeline {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .accessibilityLabel("正在加载更早消息")
                        .accessibilityIdentifier("im.message.loading-older")
                } else if store.canLoadOlderTimeline {
                    Button(store.olderTimelineLoadFailed ? "加载更早消息失败，轻点重试" : "加载更早消息") {
                        Task { await store.loadOlderTimeline() }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .disabled(store.isReturningToLatestTimeline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .accessibilityIdentifier("im.message.load-older")
                } else if store.isHistoryIncomplete {
                    Label("更早的消息已不可用", systemImage: "clock.badge.exclamationmark")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .accessibilityLabel("更早的消息已不可用")
                        .accessibilityIdentifier("im.message.history-incomplete")
                }
            }.padding(.horizontal, 16)
        } row: { item in
            Group {
                switch item {
                case .committed(.message(let message, _)):
                    ConversationMessageRow(
                        store: store,
                        message: message,
                        showProfile: { navigation?.push(ConversationDetailDestination.profile($0)) },
                        beginEditing: { presentedDetailSheet = .edit(message) },
                        showReadReceipts: { presentedDetailSheet = .groupReadReceipts(message) },
                        copyAttachments: { presentedDetailSheet = .copyAttachments(message) },
                        beginForward: {
                            store.beginForwardSelection(with: message)
                            presentedDetailSheet = .forward
                        }
                    )
                case .committed(.activity(let activity)):
                    ConversationTimelineActivityRow(activity: activity)
                case .pending(let pending):
                    PendingMessageRow(pending: pending, avatarKey: store.ownAvatarKey,
                        sendingRestricted: store.composer.sendingRestricted,
                        retry: { Task { await store.composer.retryResourceSend(pending) } },
                        cancel: { Task { await store.composer.cancelResourceSend(pending.id) } },
                        rememberImage: store.rememberOutgoingPreview,
                        borrowImage: { try await store.composer.borrowPendingImage(jobID: $0) })
                        .environment(store)
                }
            }
            .padding(.horizontal, 12)
            .environment(\.accountResourceLibrary, resourceLibrary)
            .padding(.vertical, 8)
        } composer: {
            floatingComposer
        } bottomTray: {
            composerBottomTray
        }
        #if os(iOS)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        #endif
    }

    #if os(iOS)
    private var optionsTrayHeight: CGFloat {
        ComposerOptionsTray.fixedHeight(
            for: composerOptionsDisplay,
            isAccessibilitySize: contentTypeSize.isAccessibilitySize
        )
    }

    private func trayHeight(for tray: ComposerBottomTray?) -> CGFloat {
        switch tray {
        case .stickers where stickerStore != nil:
            return lastKeyboardBottomInset
        case .options:
            return optionsTrayHeight
        default:
            return 0
        }
    }
    #endif

    private var activeBottomTrayHeight: CGFloat {
        #if os(iOS)
        trayHeight(for: activeBottomTray)
        #else
        0
        #endif
    }

    private var displayedBottomTrayContentHeight: CGFloat {
        #if os(iOS)
        trayHeight(for: activeBottomTray ?? keptTrayBehindKeyboard)
        #else
        0
        #endif
    }

    private var keepsBottomTrayVisible: Bool {
        #if os(iOS)
        (activeBottomTray ?? keptTrayBehindKeyboard) != nil
        #else
        false
        #endif
    }

    private var isKeyboardDockTrackingEnabled: Bool {
        #if os(iOS)
        timelineIsPresented
            && presentedDetailSheet == nil
            && !isPresentingPhotoPicker
            && !isPresentingCamera
            && !isPresentingAttachmentImporter
        #else
        false
        #endif
    }

    private var resolvedDockController: ChatBottomDockController? {
        #if os(iOS)
        dockController
        #else
        nil
        #endif
    }

    private var resolvedBottomDockAnimation: ChatBottomDockAnimation {
        #if os(iOS)
        bottomDockAnimation
        #else
        ChatBottomDockAnimation()
        #endif
    }

    @ViewBuilder
    private var composerBottomTray: some View {
        #if os(iOS)
        let displayedTray = activeBottomTray ?? keptTrayBehindKeyboard
        let showsTray: Bool = switch displayedTray {
        case .stickers: stickerStore != nil
        case .options: true
        case nil: false
        }
        if showsTray, let displayedTray {
            VStack(spacing: 0) {
                Divider().opacity(0.6)
                switch displayedTray {
                case .stickers:
                    if let stickerStore {
                        StickerPickerTray(store: stickerStore) { record in
                            sendSticker(record, clearDraft: false)
                        }
                    }
                case .options:
                    ComposerOptionsTray(display: composerOptionsDisplay) { action in
                        dismissBottomTrayAnimated()
                        handleComposerOptionAction(action)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(KeyboardDismissal.PreservedRegion())
        } else {
            Color.clear
        }
        #else
        EmptyView()
        #endif
    }

    #if os(iOS)
    private static let trayAnimationDuration: Double = 0.28

    private func recordDockAnimation(duration: Double) {
        bottomDockAnimation = ChatBottomDockAnimation(
            duration: duration,
            token: bottomDockAnimation.token &+ 1
        )
    }

    private func dismissBottomTrayAnimated() {
        recordDockAnimation(duration: Self.trayAnimationDuration)
        keptTrayBehindKeyboard = nil
        activeBottomTray = nil
    }

    private func toggleBottomTray(_ tray: ComposerBottomTray) {
        let nextTray: ComposerBottomTray? = (activeBottomTray == tray) ? nil : tray
        if nextTray != nil && isKeyboardVisible {
            // 先同步将目标面板高度锁定进 UIKit 控制器并声明“待真实面板完成首次布局后再脱离 SwiftUI 事务收起键盘”，
            // 既保证面板在键盘滑落前就已完成渲染（零空白闪现），又避免 duration=0 瞬移。
            dockController.stagePendingTrayHeight(
                trayHeight(for: nextTray),
                dismissKeyboardAfterUpdate: true
            )
            keptTrayBehindKeyboard = nil
            activeBottomTray = nextTray
        } else {
            recordDockAnimation(duration: Self.trayAnimationDuration)
            keptTrayBehindKeyboard = nil
            activeBottomTray = nextTray
        }
    }
    #endif

    private var floatingComposer: some View {
        VStack(spacing: 0) {
            if store.initialCatchUpState == .catchingUpInBackground, store.timeline.isEmpty, store.composer.pendingResourceSends.isEmpty {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("正在同步最新消息…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 8)
                .accessibilityIdentifier("im.message.syncing-latest")
            } else if store.pendingNewMessagesBannerCount > 0 {
                Button {
                    Task {
                        await store.acknowledgePendingNewMessages()
                        focusedMessageID = nil
                        latestScrollRequest &+= 1
                    }
                } label: {
                    Label("\(store.pendingNewMessagesBannerCount) 条新消息", systemImage: "arrow.down")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .buttonBorderShape(.capsule)
                .padding(.bottom, 8)
                .accessibilityIdentifier("im.message.jump-new-messages")
            }

            if store.isBrowsingHistoricalTimeline && (!store.timeline.isEmpty || !store.composer.pendingResourceSends.isEmpty) {
                Button {
                    Task {
                        await store.returnToLatestTimeline()
                        if !store.isBrowsingHistoricalTimeline {
                            focusedMessageID = nil
                            latestScrollRequest &+= 1
                        }
                    }
                } label: {
                    if store.isReturningToLatestTimeline {
                        ProgressView("正在返回最新消息…")
                    } else {
                        Label("返回最新消息", systemImage: "arrow.down.to.line")
                    }
                }
                .disabled(store.isLoadingOlderTimeline || store.isReturningToLatestTimeline)
                .frame(maxWidth: .infinity)
                .accessibilityHint("重新加载当前会话的最新消息")
                .accessibilityIdentifier("im.message.return-latest")
            }

            if store.composer.sendingRestricted || store.directAccountKind == .system {
                Group {
                    if store.composer.roomIsFrozen {
                        Text("会话已冻结，暂时无法发送或编辑消息")
                    } else if let until = store.groupManagement.memberMuteUntil {
                        Text("你已被禁言至 \(until.formatted(date: .abbreviated, time: .standard))")
                    } else {
                        Text(store.isGroupConversation ? "当前群角色没有发送消息权限" :
                            (store.directAccountKind == .system ? "此系统账号仅用于发送通知" : "当前无法向此会话发送消息"))
                    }
                }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("im.message.sending-restricted")
            }
            if let feedback = store.composer.availabilityFeedback {
                Text(feedback).font(.footnote).foregroundStyle(.secondary)
                    .onAppear { announceAccessibilityAnnouncement(feedback) }
                    .onChange(of: feedback) { _, value in announceAccessibilityAnnouncement(value) }
                    .accessibilityIdentifier("im.message.availability-feedback")
            }
            if let sendFeedback = store.composer.sendFeedback {
                Text(sendFeedback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .onAppear { announceAccessibilityAnnouncement(sendFeedback) }
                    .onChange(of: sendFeedback) { _, updatedFeedback in
                        announceAccessibilityAnnouncement(updatedFeedback)
                    }
                    .accessibilityIdentifier("im.message.send-feedback")
            }
            if let messageActionFeedback = store.messageActionFeedback {
                Text(messageActionFeedback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .onAppear { announceAccessibilityAnnouncement(messageActionFeedback) }
                    .onChange(of: messageActionFeedback) { _, updatedFeedback in
                        announceAccessibilityAnnouncement(updatedFeedback)
                    }
                    .accessibilityIdentifier("im.message.action-feedback")
            }
            if let feedback = store.groupManagement.messageFeedback {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .onAppear { announceAccessibilityAnnouncement(feedback) }
                    .onChange(of: feedback) { _, value in announceAccessibilityAnnouncement(value) }
                    .accessibilityIdentifier("im.group.action-feedback")
            }
            if let voiceFeedback = voiceRecorder.feedbackMessage {
                Text(voiceFeedback)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 8)
                    .task(id: voiceFeedback) {
                        do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
                        if voiceRecorder.feedbackMessage == voiceFeedback {
                            voiceRecorder.clearFeedback()
                        }
                    }
                    .accessibilityIdentifier("im.voice.feedback")
            }
            if let stickerFeedback = stickerStore?.feedbackMessage {
                Text(stickerFeedback)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 8)
                    .task(id: stickerFeedback) {
                        do { try await Task.sleep(for: .seconds(2.2)) } catch { return }
                        if stickerStore?.feedbackMessage == stickerFeedback {
                            stickerStore?.clearFeedback()
                        }
                    }
                    .accessibilityIdentifier("im.sticker.feedback")
            }
            if case .recording(locked: false) = voiceRecorder.state {
                VoiceRecordingOverlayHUD(recorder: voiceRecorder, isCancelling: isCancellingVoiceHold)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            messageComposer
        }
    }

    private var messageComposer: some View {
        @Bindable var composer = store.composer
        return MessageComposerPanel {
            if !composer.attachments.isEmpty || !photoBatch.entries.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(originalPhotos ? "原图 · 保留原始画质与拍摄信息" : "已选 \(composer.attachments.count + photoBatch.entries.count) 项")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if !rawMediaSources.isEmpty || !photoBatch.entries.isEmpty {
                            Button {
                                toggleOriginalMediaQuality()
                            } label: {
                                HStack(spacing: 5) {
                                    ZStack {
                                        if isSwitchingOriginalQuality {
                                            ProgressView()
                                                .controlSize(.mini)
                                        } else {
                                            Image(systemName: originalPhotos ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(originalPhotos ? Color.accentColor : Color.secondary)
                                        }
                                    }
                                    .frame(width: 15, height: 15)
                                    Text("原图")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(originalPhotos ? Color.primary : Color.secondary)
                                }
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(
                                    originalPhotos ? Color.primary.opacity(0.08) : VisualStyle.incoming,
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(composer.isSending || isSwitchingOriginalQuality || !photoBatch.entries.isEmpty)
                            .accessibilityLabel(originalPhotos ? "关闭原图" : "开启原图")
                            .accessibilityIdentifier("im.message.photo.original")
                        }
                    }
                    .frame(height: 28)
                    .padding(.horizontal, 4)

                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(composer.attachments) { attachment in
                                ConversationAttachmentRow(store: composer, attachment: attachment)
                            }
                            ForEach(photoBatch.entries) { entry in
                                ChatPhotoPreparationRow(batch: photoBatch, entry: entry)
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .scrollIndicators(.hidden)
                    .frame(height: 82)
                    .accessibilityIdentifier("im.message.attachments")
                }
                .frame(height: 116)
            }
            if store.isGroupConversation && (showsMentionInput || !composer.mentionHandlesText.isEmpty) {
                ComposerTextInput(
                    text: $composer.mentionHandlesText,
                    placeholder: "提及（@all 或 @handle）",
                    accessibilityLabel: "提及成员",
                    accessibilityHint: "输入 @all 或成员公开 ID，用逗号或换行分隔；最多 20 个"
                )
                .platformAutocapitalizationDisabled()
                .autocorrectionDisabled()
                .disabled(composer.isSending || composer.sendingRestricted)
                .accessibilityIdentifier("im.message.mentions")
            }
            if let replyTarget = composer.replyTarget {
                HStack(spacing: 8) {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                    Text("回复：\(replyTarget.text.isEmpty ? "附件" : replyTarget.text)")
                        .lineLimit(1)
                    Spacer()
                    Button("取消") { composer.cancelReply() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("im.message.reply.cancel")
                }
                .font(.subheadline)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("im.message.reply.composer")
            }
            if let stickerStore,
               !composer.isSending,
               composer.attachments.isEmpty,
               voiceRecorder.state == .idle,
               !composer.sendingRestricted,
               store.directAccountKind != .system {
                let matches = stickerStore.matchingStickers(for: composer.draft)
                if !matches.isEmpty {
                    StickerShortcutBar(matches: matches, store: stickerStore) { record in
                        sendSticker(record, clearDraft: true)
                    }
                }
            }
            if case .recording(locked: true) = voiceRecorder.state {
                VoiceLockedRecorderBar(
                    recorder: voiceRecorder,
                    onCancel: {
                        voiceRecorder.cancel()
                        isCancellingVoiceHold = false
                    },
                    onSendClip: sendRecordedVoice
                )
            } else if case .previewing = voiceRecorder.state {
                VoiceLockedRecorderBar(
                    recorder: voiceRecorder,
                    onCancel: {
                        voiceRecorder.cancel()
                        isCancellingVoiceHold = false
                    },
                    onSendClip: sendRecordedVoice
                )
            } else {
                MessageComposerBar(
                    sendState: composer.isSending ? .saving : (canSendDraft ? .ready : .unavailable),
                    showsSendButton: hasComposerPayload || composer.isSending,
                    sendIdentifier: "im.message.send",
                    onSend: sendFromComposer,
                    leading: {
                        ComposerFloatingCircle {
                            composerOptions.disabled(composer.sendingRestricted)
                        }
                    },
                    trailing: {
                        voiceHoldRecordButton
                    }
                ) {
                    stickerToggleButton
                    ComposerTextInput(
                        text: $composer.draft,
                        placeholder: "发送消息…",
                        accessibilityLabel: "消息内容",
                        accessibilityHint: "输入要发送的消息",
                        onSubmit: {
                            if canSendDraft { sendFromComposer() }
                        }
                    )
                    .disabled(composer.sendingRestricted || store.directAccountKind == .system)
                    .onChange(of: composer.draft) { _, draft in store.liveActivity.updateTyping(for: draft) }
                    #if os(macOS)
                    .onKeyPress(characters: CharacterSet(charactersIn: "vV")) { press in
                        guard press.modifiers.contains(.command) else { return .ignored }
                        return handleMacClipboardImagePaste() ? .handled : .ignored
                    }
                    #endif
                    .accessibilityIdentifier("im.message.draft")
                }
            }
        }
    }

    private static let stickerTrayAnimation: Animation = .spring(duration: 0.28, bounce: 0.0)

    private var stickerToggleButton: some View {
        let canSendSticker = stickerStore != nil
            && !store.composer.sendingRestricted
            && store.directAccountKind != .system
        #if os(iOS)
        let isShowingStickers = activeBottomTray == .stickers
        #else
        let isShowingStickers = isStickerPickerPresented
        #endif
        return Button {
            #if os(iOS)
            toggleBottomTray(.stickers)
            #else
            isStickerPickerPresented.toggle()
            #endif
        } label: {
            Image(systemName: isShowingStickers ? "face.smiling.inverse" : "face.smiling")
                #if os(macOS)
                .font(.system(size: 20, weight: .medium))
                #else
                .font(.system(size: 22, weight: .medium))
                #endif
                .foregroundStyle(isShowingStickers ? VisualStyle.accent : (canSendSticker ? Color.primary : Color.secondary))
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canSendSticker)
        .help("表情包")
        .accessibilityLabel(isShowingStickers ? "收起表情包" : "打开表情包")
        .accessibilityIdentifier("im.sticker.toggle")
        #if os(macOS)
        .popover(isPresented: $isStickerPickerPresented, arrowEdge: .top) {
            if let stickerStore {
                StickerPickerTray(store: stickerStore) { record in
                    isStickerPickerPresented = false
                    sendSticker(record, clearDraft: false)
                }
                .frame(width: 360, height: 320)
            }
        }
        #endif
    }

    private func sendSticker(_ record: LocalAccountSticker, clearDraft: Bool) {
        guard let stickerStore else { return }
        Task {
            // 统一走正常乐观发送通道：点击瞬间展示贴纸/GIF 本地预览，
            // 服务端在 POST /api/resource-uploads 阶段基于 (sha256, byte_count, content_type)
            // 自动命中「本账号可见范围秒传」（0 字节上传、跳过重复扫描、直接就绪发送）。
            do {
                let fileURL = try await stickerStore.prepareTemporaryFileForSend(record)
                let sent = await store.composer.sendImmediateSticker(fileURL: fileURL, clearDraft: clearDraft)
                if sent {
                    if record.syncState == .local {
                        stickerStore.markPendingUploadPromotion(stickerID: record.id, in: store.roomID)
                    }
                    followsOwnSend = true
                }
            } catch {
                stickerStore.reportFeedback("无法发送表情包，请重试。")
            }
        }
    }

    private func promotePendingLocalStickersIfNeeded() async {
        guard let stickerStore, stickerStore.hasPendingUploadPromotion(in: store.roomID) else { return }
        let recentOutgoing = store.messages.suffix(6).filter { $0.isOutgoing && !$0.isWithdrawn }
        guard !recentOutgoing.isEmpty else { return }
        var candidates: [StickerStore.PromotionCandidate] = []
        for message in recentOutgoing {
            guard let messageID = try? MessageID(message.id) else { continue }
            for media in message.media {
                let presentation = message.presentation(for: media)
                guard presentation.kind == .image || presentation.kind == .animatedImage,
                      presentation.byteCount > 0 else { continue }
                var checksum: ResourceChecksum? = presentation.resourceDescriptor?.checksum
                if checksum == nil,
                   let cached = await store.cachedLocalFile(media, from: message),
                   let lease = try? await cached.borrowFile() {
                    if let data = try? Data(contentsOf: lease.fileURL, options: [.mappedIfSafe]) {
                        checksum = try? StickerStore.sha256Checksum(of: data)
                    }
                    await lease.release()
                }
                candidates.append(
                    StickerStore.PromotionCandidate(
                        messageID: messageID,
                        mediaID: media.mediaID,
                        byteCount: presentation.byteCount,
                        contentType: presentation.contentType,
                        checksum: checksum
                    )
                )
            }
        }
        guard !candidates.isEmpty else { return }
        await stickerStore.promotePendingLocalStickers(in: store.roomID, candidates: candidates)
    }

    private var voiceHoldRecordButton: some View {
        let isDisabled = store.composer.sendingRestricted || store.directAccountKind == .system
        return VoiceHoldToRecordButton(
            recorder: voiceRecorder,
            isDisabled: isDisabled,
            isCancelling: $isCancellingVoiceHold,
            onBeginHold: {
                #if os(iOS)
                if activeBottomTray != nil {
                    dismissBottomTrayAnimated()
                }
                KeyboardDismissal.dismiss()
                #else
                isStickerPickerPresented = false
                #endif
            },
            onSendClip: sendRecordedVoice
        )
    }

    private func sendRecordedVoice(_ clip: RecordedVoiceClip) {
        isCancellingVoiceHold = false
        Task {
            let sent = await store.composer.sendImmediateVoice(clip)
            if sent {
                followsOwnSend = true
            }
        }
    }

    private var composerOptionsDisplay: ComposerOptionsDisplay {
        let canStartDirectCall = !store.isGroupConversation && store.directAccountKind != .system && store.presentationKey != nil
        return ComposerOptionsDisplay(
            canAttach: store.composer.canAddAttachment && store.directAccountKind != .system && !isImportingPhotos && photoBatch.entries.isEmpty,
            isImporting: isImportingPhotos || photoBatch.next != nil,
            mentionsTitle: store.isGroupConversation ? (showsMentionInput ? "收起提及" : "提及成员") : nil,
            canStartDirectCall: canStartDirectCall
        )
    }

    private func handleComposerOptionAction(_ action: ComposerOptionsAction) {
        switch action {
        case .photos:
            photoSelectionLimit = MessageCommandLimits.maxMediaAttachments - store.composer.attachments.count
            isPresentingPhotoPicker = true
        case .camera:
            isPresentingCamera = true
        case .file:
            isPresentingAttachmentImporter = true
        case .mentions:
            showsMentionInput.toggle()
        case .audioCall:
            startDirectCall(kind: .audio)
        case .videoCall:
            startDirectCall(kind: .video)
        }
    }

    private var composerOptions: some View {
        #if os(iOS)
        ComposerOptionsToggleButton(
            isImporting: composerOptionsDisplay.isImporting,
            isExpanded: activeBottomTray == .options,
            onToggle: { toggleBottomTray(.options) }
        )
        .frame(width: 52, height: 52)
        #else
        ComposerOptionsButton(
            display: composerOptionsDisplay,
            onSelect: handleComposerOptionAction
        )
        .frame(width: 52, height: 52)
        #endif
    }

    private func startDirectCall(kind: CallKind) {
        guard let callManager,
              !store.isGroupConversation,
              let roomID = try? RoomID(store.roomID),
              let peerUserID = store.presentationKey?.userID
        else { return }
        callManager.startCall(
            roomID: roomID,
            peerUserID: peerUserID,
            peerName: store.title,
            kind: kind
        )
    }

    #if os(macOS)
    private func handleMacAttachmentDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !isImportingPhotos, store.composer.canAddAttachment, store.directAccountKind != .system else { return false }
        let items = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                || $0.hasItemConformingToTypeIdentifier(UTType.image.identifier)
        }
        guard !items.isEmpty else { return false }
        isImportingPhotos = true
        Task { @MainActor [composer = store.composer] in
            defer { isImportingPhotos = false }
            // 草稿一次只接收一个导入任务，按拖入顺序逐个完成暂存。
            for provider in items {
                guard !Task.isCancelled, composer.canAddAttachment else { break }
                if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    let data: Data? = await withCheckedContinuation { continuation in
                        _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                            continuation.resume(returning: data)
                        }
                    }
                    guard let data, let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL else { continue }
                    await composer.stageAttachment(from: url)
                } else {
                    let image: PhotoLibraryImage? = await withCheckedContinuation { continuation in
                        _ = provider.loadTransferable(type: PhotoLibraryImage.self) { result in
                            continuation.resume(returning: try? result.get())
                        }
                    }
                    if let image { await composer.stageAttachment(photo: image.content) }
                }
            }
        }
        return true
    }

    private func handleMacClipboardImagePaste() -> Bool {
        guard !isImportingPhotos, store.composer.canAddAttachment, store.directAccountKind != .system else { return false }
        let pasteboard = NSPasteboard.general
        // 若剪贴板含纯文本，交给系统输入框执行常规文本粘贴，不拦截。
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            return false
        }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let first = urls.first {
            Task { @MainActor in
                await store.composer.stageAttachment(from: first)
            }
            return true
        }
        if let image = NSImage(pasteboard: pasteboard),
           let normalized = Self.normalizeMacPastedImage(image) {
            Task { @MainActor in
                await store.composer.stageAttachment(photo: normalized)
            }
            return true
        }
        return false
    }

    private static func normalizeMacPastedImage(_ image: NSImage) -> NormalizedPhoto? {
        guard let cgImage = image.cgImageCompat,
              let data = image.jpegDataCompat(compressionQuality: 0.86),
              !data.isEmpty else { return nil }
        let dims = try? LocalResourceImageDimensions(width: cgImage.width, height: cgImage.height)
        return NormalizedPhoto(data: data, format: .jpeg, imageDimensions: dims)
    }
    #endif

    @discardableResult
    private func stageSelectedMedia(_ media: PhotoLibraryMediaItem) async -> Bool {
        let stagedID: UUID?
        let rawSource: DraftRawMediaSource?
        switch media {
        case .photo(let photo, let raw):
            stagedID = await store.composer.stageAttachmentReturningID(photo: photo)
            rawSource = raw.map(DraftRawMediaSource.photo)
        case .original(let photo):
            stagedID = await store.composer.stageAttachmentReturningID(from: photo.url)
            rawSource = .photo(photo)
        case .video(let video, let raw):
            stagedID = await store.composer.stageAttachmentReturningID(from: video.temporaryFileURL)
            rawSource = raw.map(DraftRawMediaSource.video)
        }
        if let stagedID, let rawSource {
            rawMediaSources[stagedID] = rawSource
        } else if stagedID == nil {
            rawSource?.cleanup()
        }
        return stagedID != nil
    }

    private func pruneRawMediaSources(keeping activeIDs: Set<UUID>) {
        guard !isSwitchingOriginalQuality else { return }
        let removedIDs = rawMediaSources.keys.filter { !activeIDs.contains($0) }
        for id in removedIDs {
            rawMediaSources.removeValue(forKey: id)?.cleanup()
        }
        if activeIDs.isEmpty && photoBatch.entries.isEmpty {
            originalPhotos = false
        }
    }

    private func clearAllRawMediaSources() {
        for source in rawMediaSources.values {
            source.cleanup()
        }
        rawMediaSources.removeAll()
        originalPhotos = false
    }

    private func toggleOriginalMediaQuality() {
        guard !isSwitchingOriginalQuality, !store.composer.isSending else { return }
        let nextOriginal = !originalPhotos
        originalPhotos = nextOriginal
        let targets = store.composer.attachments.compactMap { item -> (UUID, DraftRawMediaSource)? in
            guard let raw = rawMediaSources[item.id] else { return nil }
            return (item.id, raw)
        }
        guard !targets.isEmpty else { return }
        isSwitchingOriginalQuality = true
        Task { @MainActor in
            defer {
                isSwitchingOriginalQuality = false
                pruneRawMediaSources(keeping: Set(store.composer.attachments.map(\.id)))
            }
            for (oldID, raw) in targets {
                guard !Task.isCancelled else { break }
                let newID: UUID?
                switch raw {
                case .photo(let originalPhoto):
                    if nextOriginal {
                        newID = await store.composer.replaceAttachment(id: oldID, withFile: originalPhoto.url)
                    } else {
                        let prepared = try? await Task.detached(priority: .userInitiated) {
                            try PhotoLibraryImage.prepare(from: originalPhoto.url)
                        }.value
                        if let prepared {
                            newID = await store.composer.replaceAttachment(id: oldID, withPhoto: prepared.content)
                        } else {
                            newID = nil
                        }
                    }
                case .video(let rawVideo):
                    let prepared = try? await ChatVideoTranscoder.prepareForSending(
                        sourceURL: rawVideo.temporaryFileURL,
                        preserveOriginal: nextOriginal
                    )
                    if let prepared {
                        defer { prepared.cleanup() }
                        newID = await store.composer.replaceAttachment(id: oldID, withFile: prepared.temporaryFileURL)
                    } else {
                        newID = nil
                    }
                }
                if let newID {
                    rawMediaSources.removeValue(forKey: oldID)
                    rawMediaSources[newID] = raw
                }
            }
        }
    }

    private func sendFromComposer() {
        focusedMessageID = nil
        followsOwnSend = true
        Task {
            await store.sendDraft()
            if !store.composer.draft.isEmpty { followsOwnSend = false }
        }
    }

    private var hasComposerPayload: Bool {
        !store.composer.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !store.composer.attachments.isEmpty
            || !photoBatch.entries.isEmpty
            || store.composer.attachmentImportsInFlight > 0
    }

    private var canSendDraft: Bool {
        !store.composer.isSending
            && !isSwitchingOriginalQuality
            && store.composer.attachmentImportsInFlight == 0
            && !isImportingPhotos && photoBatch.entries.isEmpty
            && store.directAccountKind != .system
            && !store.composer.sendingRestricted
            && (!store.composer.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !store.composer.attachments.isEmpty)
    }

    @ToolbarContentBuilder
    private var conversationPrincipalToolbar: some ToolbarContent {
        if let key = store.presentationKey {
            ToolbarItem(placement: .principal) {
                ConversationHeaderPeerButton(
                    key: key,
                    activityText: headerActivityText,
                    activityView: headerActivity
                ) {
                    userContext?.navigation.push(ConversationDetailDestination.profile(key))
                }
            }
            .macSharedBackgroundHidden()
            .duoHorizontalOnlyAxis()
        } else if store.isGroupConversation, let room = try? RoomID(store.roomID) {
            ToolbarItem(placement: .principal) {
                #if os(macOS)
                HStack(spacing: 8) {
                    AuthorizedGroupAvatarView(roomID: room, size: 28, fallbackTitle: store.title)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.title)
                            .font(.headline)
                            .lineLimit(1)
                        headerActivity
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .fixedSize(horizontal: true, vertical: false)
                #else
                HStack(spacing: 8) {
                    AuthorizedGroupAvatarView(roomID: room, size: 32, fallbackTitle: store.title)
                    VStack(alignment: .leading, spacing: 1) {
                        if contentTypeSize <= .large {
                            Text(store.title).font(.body.weight(.semibold)).lineLimit(1)
                        }
                        headerActivity
                    }
                }
                .environment(\.dynamicTypeSize, contentTypeSize)
                .accessibilityShowsLargeContentViewer { Text(store.title) }
                #endif
            }
            .macSharedBackgroundHidden()
            .duoHorizontalOnlyAxis()
        }
    }

    @ToolbarContentBuilder
    private var conversationToolbar: some ToolbarContent {
        if store.isSelectingMessagesForForward {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { store.endForwardSelection() }
                    .accessibilityIdentifier("im.message.forward.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("转发 \(store.selectedForwardCount)") { presentedDetailSheet = .forward }
                    .disabled(store.selectedForwardCount == 0)
                    .accessibilityIdentifier("im.message.forward.selected")
            }
        } else {
            if !store.isGroupConversation && store.directAccountKind != .system && store.presentationKey != nil {
                ToolbarItemGroup(placement: .platformTopBarTrailing) {
                    Button {
                        startDirectCall(kind: .audio)
                    } label: {
                        Image(systemName: "phone")
                    }
                    .accessibilityLabel("语音通话")
                    .accessibilityIdentifier("im.conversation.call.audio")

                    Button {
                        startDirectCall(kind: .video)
                    } label: {
                        Image(systemName: "video")
                    }
                    .accessibilityLabel("视频通话")
                    .accessibilityIdentifier("im.conversation.call.video")
                }
                .duoVerticalPreferredAxis()
            }
            ToolbarItem(placement: .platformTopBarTrailing) {
                if let navigation = userContext?.navigation {
                    Button {
                        navigation.showSettings(for: store)
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("会话设置")
                    .accessibilityIdentifier("im.conversation.detail.tools")
                } else {
                    NavigationLink(value: ConversationDetailDestination.settings(roomID: store.roomID)) { Image(systemName: "ellipsis") }
                        .accessibilityLabel("会话设置")
                        .accessibilityIdentifier("im.conversation.detail.tools")
                }
            }
            .duoVerticalPreferredAxis()
        }
    }
}

private struct ConversationHeaderPeerButton<Activity: View>: View {
    let key: ProfileViewLookupKey
    let activityText: String?
    let activityView: Activity
    let action: () -> Void
    @State private var isHovering = false

    private var avatarSize: CGFloat {
        #if os(macOS)
        28
        #else
        32
        #endif
    }

    var body: some View {
        Button(action: action) {
            ProfilePresentationView(key: key, size: avatarSize, observesScrollVisibility: false) { profile in
                HStack(spacing: 8) {
                    ProfileAvatar(user: profile, size: avatarSize)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(profile.name ?? "用户")
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        activityView
                    }
                }
                #if os(macOS)
                .padding(.leading, 4)
                .padding(.trailing, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isHovering ? Color.primary.opacity(0.07) : Color.clear)
                )
                .contentShape(Capsule())
                .fixedSize(horizontal: true, vertical: false)
                #endif
            }
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .onHover { isHovering = $0 }
        #endif
        .accessibilityLabel("查看对方资料")
        .accessibilityValue(activityText ?? "")
        .accessibilityIdentifier("im.chat.peer-profile")
    }
}

private extension ToolbarContent {
    @ToolbarContentBuilder
    func macSharedBackgroundHidden() -> some ToolbarContent {
        #if os(macOS)
        if #available(macOS 26.0, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
