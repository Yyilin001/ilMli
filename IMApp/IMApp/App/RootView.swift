import IMCore
import IMClientKit
import OSLog
import SwiftUI
#if os(macOS)
import AppKit
#endif

struct RootView: View {
    @State private var revocationPath = NavigationPath()

    @State private var signInPath = NavigationPath()

    @Environment(\.scenePhase) private var scenePhase
    private let configuration: AppLaunchConfiguration
    private let store: AppStore
    @State private var protectedDataRetryTask: Task<Void, Never>?
    @State private var pendingGroupInvitationURL: URL?
    @State private var pendingFriendHandle: String?
    @State private var showsPreviousSignOut = false
    #if DEBUG
    @State private var revocationVisualFixture: DeviceRevocationPresentation?
    #endif

    init(configuration: AppLaunchConfiguration, store: AppStore) {
        self.configuration = configuration
        self.store = store
        #if DEBUG
        _revocationVisualFixture = State(initialValue: configuration.showsPausedRevocation ? .paused : nil)
        #endif
    }

    var body: some View {
        #if DEBUG
        if configuration.revocationVisualAccessibility {
            rootContent
                .environment(\.dynamicTypeSize, .accessibility5)
                .environment(\.layoutDirection, .rightToLeft)
        } else {
            rootContent
        }
        #else
        rootContent
        #endif
    }

    private var rootContent: some View {
        #if os(macOS)
        let isMacToolbarVisible = !store.callManager.isFullScreenPresented
        let usesTransparentTitlebar = !store.route.showsAccount || store.callManager.isFullScreenPresented
        #endif
        return ZStack {
            if store.route.showsAccount {
                accountContent
            } else {
                signInEntry
            }
            CallOverlayHost(callManager: store.callManager)
                .environment(\.avatarPipeline, store.avatarPipeline)
        }
        #if os(macOS)
        .toolbarVisibility(isMacToolbarVisible ? .visible : .hidden, for: .windowToolbar)
        .toolbarBackgroundVisibility(usesTransparentTitlebar ? .hidden : .automatic, for: .windowToolbar)
        .background(
            MacWindowToolbarStateBridge(
                isToolbarVisible: isMacToolbarVisible,
                isTitlebarTransparent: usesTransparentTitlebar
            )
        )
        #endif
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PlatformSystemColors.systemGroupedBackground)
        .onDisappear { protectedDataRetryTask?.cancel() }
        .task {
            await store.restore()
            #if os(macOS)
            // macOS 桌面应用即便在后台窗口启动也需立即保持实时连接，确保随时可接收来电与消息。
            await store.applicationDidBecomeActive()
            #endif
        }
        .task(id: scenePhase) {
            switch scenePhase {
            case .active:
                await store.applicationDidBecomeActive()
            case .background:
                #if !os(macOS)
                await store.applicationDidEnterBackground()
                #endif
            case .inactive:
                break
            @unknown default:
                break
            }
        }
        .onOpenURL { url in
            guard let payload = IMQRCodePayload.parse(url: url) else { return }
            switch payload {
            case .groupInvite:
                Logger(subsystem: "com.stskcxfz.imapp", category: "GroupInvitationRouting")
                    .info("Invitation URL received; scene active: \(scenePhase == .active, privacy: .public)")
                pendingGroupInvitationURL = url
            case .addFriend(let handle):
                pendingFriendHandle = handle
            }
        }
    }

    @ViewBuilder private var accountContent: some View {
        if let conversationStore = store.conversationStore,
           let contactsStore = store.contactsStore,
           let privacySettingsStore = store.privacySettingsStore {
            SignedInRootView(
                appStore: store,
                conversationStore: conversationStore,
                contactsStore: contactsStore,
                privacySettingsStore: privacySettingsStore,
                userBlockSettingsStore: store.userBlockSettingsStore,
                publicIdentitySettingsStore: store.publicIdentitySettingsStore,
                deviceSessionsStore: store.deviceSessionsStore,
                groupInvitationStore: store.groupInvitationStore,
                pendingGroupInvitationURL: $pendingGroupInvitationURL,
                pendingFriendHandle: $pendingFriendHandle,
                localE2EConversationLaunchFixture: configuration.localE2EConversationLaunchFixture,
                passwordLifecycleClient: store.passwordLifecycleClient(),
                signOut: { store.requestSignOut() }
            )
            .environment(\.mediaThumbnailCache, store.mediaThumbnailCache)
            .environment(\.accountResourceLibrary, store.resourceLibrary)
            .environment(\.stickerStore, store.stickerStore)
            .environment(\.avatarPipeline, store.avatarPipeline)
            .environment(\.callManager, store.callManager)
        } else {
            ProgressView("正在打开本地会话…")
        }
    }

    @ViewBuilder private var signInEntry: some View {
        if let interruption = store.route.signInInterruption {
            signInStatus(interruption)
        } else {
            signedOutContent.disabled(store.route == .authenticating)
        }
    }

    @ViewBuilder private func signInStatus(_ interruption: AppStore.SignInInterruption) -> some View {
        switch interruption {
        case .launching:
            PlatformSystemColors.systemBackground.ignoresSafeArea()
                .accessibilityIdentifier("im.launch.local-bootstrap")
        case .retry(let retry):
            accountAccessNotice(retry)
        case .unavailable(let message):
            ContentUnavailableView("暂不可用", systemImage: "exclamationmark.triangle", description: Text(message))
        case .testCleanupCompleted:
            Text("本地 E2E 测试数据已清理")
                .accessibilityIdentifier("im.local-e2e.cleanup.completed")
        }
    }

    private func accountAccessNotice(_ retry: AppStore.AccountAccessRetry) -> some View {
        let isSignOut = retry == .signOut
        return VStack(spacing: 16) {
            ContentUnavailableView(
                isSignOut ? "正在完成退出登录" : "受保护凭据暂不可用",
                systemImage: "lock.trianglebadge.exclamationmark",
                description: Text(isSignOut
                    ? "请解锁设备后重试，以保存退出任务并删除本机登录凭据。"
                    : "请解锁设备后重试。")
            )
            Button("重试") {
                protectedDataRetryTask?.cancel()
                protectedDataRetryTask = Task {
                    if isSignOut {
                        await store.retryPendingCredentialDeletion()
                    } else {
                        await store.retryProtectedDataAccess()
                    }
                }
            }
            .accessibilityIdentifier(isSignOut ? "im.sign-out.pending.retry" : "im.protected-data.retry")
        }
    }

    @ViewBuilder private var signedOutContent: some View {
        #if DEBUG
        if let scope = configuration.mediaFileTestScope {
            MediaFileUsageUITestView(scope: scope,
                cleanup: configuration.mediaFileTestCleanup)
        } else if let scope = configuration.groupAvatarRecoveryTestScope {
            GroupAvatarRecoveryUITestView(scope: scope,
                cleanup: configuration.groupAvatarRecoveryTestCleanup)
        } else if let fixture = configuration.pullSearchFixture {
            PullSearchUITestView(fixture: fixture)
        } else if configuration.showsChatMessageZoomFixture {
            #if os(iOS)
            ChatMessageZoomUITestView()
            #else
            signInContent
            #endif
        } else if configuration.showsChatTimelineScrollFixture {
            #if os(iOS)
            ChatTimelineScrollUITestView()
            #else
            signInContent
            #endif
        } else { signInContent }
        #else
        signInContent
        #endif
    }

    private var signInContent: some View {
        NavigationStack(path: $signInPath) {
            SignInView(store: store, authenticationMessage: store.authenticationMessage,
                initialPasswordMode: configuration.initialPasswordMode, initialAccountHandle: configuration.initialLocalE2ETestAccountHandle,
                initialPassword: configuration.initialLocalE2ETestPassword, initialPublicHandle: configuration.initialLocalE2ETestPublicHandle,
                initialDisplayName: configuration.initialLocalE2ETestDisplayName)
                .toolbar {
                    if revocationPresentation != .hidden {
                        ToolbarItem(placement: .platformTopBarTrailing) {
                            Button("上次退出") { showsPreviousSignOut = true }
                                .accessibilityIdentifier("im.revocation.open")
                        }
                    }
                }
                #if os(iOS)
                .toolbar(revocationPresentation == .hidden ? .hidden : .visible, for: .navigationBar)
                .toolbarBackground(.hidden, for: .navigationBar)
                #endif
        }
        .sheet(isPresented: $showsPreviousSignOut) {
            NavigationStack(path: $revocationPath) {
                PlatformGroupedList {
                    Section {
                        if revocationPresentation == .hidden {
                            Text("此前的退出任务已处理。")
                        } else {
                            DeviceRevocationStatusView(state: revocationPresentation) {
                                #if DEBUG
                                if revocationVisualFixture != nil { revocationVisualFixture = .pending; return }
                                #endif
                                await store.retryDeviceRevocation()
                            }
                        }
                    }
                }
                .groupedPageSurface()
                .platformSheetHeader("上次退出") {
                    EmptyView()
                } trailing: {
                    Button("完成") { showsPreviousSignOut = false }
                        .accessibilityIdentifier("im.revocation.close")
                }
            }
            .platformSheetSize(.compact)
        }
    }

    private var revocationPresentation: DeviceRevocationPresentation {
        #if DEBUG
        if let revocationVisualFixture { return revocationVisualFixture }
        #endif
        return store.deviceRevocationPresentation
    }
}

#if os(macOS)
/// 单一真相驱动 macOS 主窗口 `NSToolbar` 可见性与标题栏背景透明度：
/// 登录页与全屏通话时透明/隐藏，进入已登录会话界面或结束通话后立即确定性恢复系统导航背景，
/// 避免 `.toolbarBackgroundVisibility(.hidden, for: .windowToolbar)` 或通话恢复残留污染整个窗口生命周期。
private struct MacWindowToolbarStateBridge: NSViewRepresentable {
    let isToolbarVisible: Bool
    let isTitlebarTransparent: Bool

    final class ObserverView: NSView {
        var isToolbarVisible = true
        var isTitlebarTransparent = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyToWindow()
        }

        func applyToWindow() {
            guard let window else { return }
            if let toolbar = window.toolbar, toolbar.isVisible != isToolbarVisible {
                toolbar.isVisible = isToolbarVisible
            }
            if window.titlebarAppearsTransparent != isTitlebarTransparent {
                window.titlebarAppearsTransparent = isTitlebarTransparent
            }
        }
    }

    func makeNSView(context: Context) -> ObserverView {
        let view = ObserverView(frame: .zero)
        view.isToolbarVisible = isToolbarVisible
        view.isTitlebarTransparent = isTitlebarTransparent
        return view
    }

    func updateNSView(_ nsView: ObserverView, context: Context) {
        nsView.isToolbarVisible = isToolbarVisible
        nsView.isTitlebarTransparent = isTitlebarTransparent
        nsView.applyToWindow()
        Task { @MainActor [weak nsView] in
            nsView?.applyToWindow()
        }
    }
}
#endif
