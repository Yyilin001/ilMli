import IMClientKit
import IMCore
import OSLog
import SwiftUI
import UserNotifications

struct SignedInRootView: View {
    @State private var publicIdentityPath = NavigationPath()

    @Environment(\.scenePhase) private var scenePhase
    #if !os(macOS)
        @Environment(\.dynamicTypeSize) private var contentTypeSize
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
        @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @State private var windowSize: CGSize = .zero

    private func desiredLayoutMode(hasSystemVerticalBar: Bool) -> RootNavigationStore.LayoutMode {
        #if os(macOS)
            DuoLayoutMetrics.layoutMode(
                isRegularHorizontal: true,
                containerWidth: windowSize.width,
                hasSystemVerticalBar: false
            )
        #else
            DuoLayoutMetrics.layoutMode(
                isRegularHorizontal: horizontalSizeClass == .regular,
                containerWidth: windowSize.width,
                hasSystemVerticalBar: hasSystemVerticalBar
            )
        #endif
    }

    private var isCompactHeightWindow: Bool {
        #if os(macOS)
            DuoLayoutMetrics.isCompactHeight(
                containerHeight: windowSize.height,
                isCompactVerticalSizeClass: false
            )
        #else
            DuoLayoutMetrics.isCompactHeight(
                containerHeight: windowSize.height,
                isCompactVerticalSizeClass: verticalSizeClass == .compact
            )
        #endif
    }

    private struct InvitationPresentationKey: Equatable {
        let url: URL?
        let isActive: Bool
    }

    private struct NotificationPresentationKey: Equatable {
        let route: PushNotificationAlertPayload?
        let isActive: Bool
    }

    private struct FriendDeepLinkKey: Equatable {
        let handle: String?
        let isActive: Bool
    }

    private enum PresentedSheet: String, Identifiable {
        case publicIdentity
        case joinGroup
        case myQRCode
        case qrScanner

        var id: String { rawValue }
    }

    let appStore: AppStore
    let conversationStore: ConversationListStore
    let contactsStore: ContactsStore
    let privacySettingsStore: PrivacySettingsStore
    let userBlockSettingsStore: UserBlockSettingsStore?
    let publicIdentitySettingsStore: PublicIdentitySettingsStore?
    let deviceSessionsStore: DeviceSessionsStore?
    let groupInvitationStore: GroupInvitationStore?
    @Binding var pendingGroupInvitationURL: URL?
    @Binding var pendingFriendHandle: String?
    let localE2EConversationLaunchFixture: LiveLocalAccountE2EConversationLaunchFixture?
    let passwordLifecycleClient: PasswordLifecycleClient?
    let signOut: @MainActor @Sendable () async -> Void
    @State private var signOutTask: Task<Void, Never>?
    @State private var isPresentingPublicIdentity = false
    @State private var isPresentingMyQRCode = false
    @State private var isPresentingQRScanner = false
    @State private var sheetTransitionTask: Task<Void, Never>?

    private var presentedSheetBinding: Binding<PresentedSheet?> {
        Binding(
            get: {
                if groupInvitationStore?.isPresentingJoin == true { return .joinGroup }
                if isPresentingQRScanner { return .qrScanner }
                if isPresentingMyQRCode { return .myQRCode }
                return isPresentingPublicIdentity ? .publicIdentity : nil
            },
            set: { value in
                switch value {
                case .publicIdentity:
                    isPresentingPublicIdentity = true
                case .myQRCode:
                    isPresentingMyQRCode = true
                case .qrScanner:
                    isPresentingQRScanner = true
                case .joinGroup:
                    break
                case nil:
                    isPresentingPublicIdentity = false
                    isPresentingMyQRCode = false
                    isPresentingQRScanner = false
                    if groupInvitationStore?.isPresentingJoin == true {
                        groupInvitationStore?.dismissJoin()
                    }
                }
            }
        )
    }

    @State private var rootNavigation: RootNavigationStore = {
        #if os(macOS)
            RootNavigationStore(layoutMode: .split)
        #else
            RootNavigationStore(layoutMode: .compact)
        #endif
    }()

    @State private var signedInProfilePageID = UUID()

    @ViewBuilder
    private var conversationToolsMenu: some View {
        Menu {
            Section("发起聊天") {
                Button("新建私聊", systemImage: "square.and.pencil") {
                    rootNavigation.request(.newDirect)
                }
                .accessibilityIdentifier("im.conversation.new-direct")
                Button("新建群聊", systemImage: "person.2") {
                    rootNavigation.request(.newGroup)
                }
                .accessibilityIdentifier("im.conversation.new-group")
                if let groupInvitationStore {
                    Button("加入群聊", systemImage: "person.badge.plus") {
                        groupInvitationStore.isPresentingJoin = true
                    }
                    .accessibilityIdentifier("im.group-join.open")
                }
                Button("扫一扫", systemImage: "qrcode.viewfinder") {
                    isPresentingQRScanner = true
                }
                .accessibilityIdentifier("im.qr-scanner.open")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                #if os(macOS)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
                #endif
        }
        .accessibilityLabel("会话工具")
        .accessibilityHint("发起聊天")
        .accessibilityIdentifier("im.conversation.tools")
    }

    private var conversationNavigationDependencies: ConversationNavigationDependencies {
        .init(
            conversationStore: conversationStore,
            groupInvitationStore: groupInvitationStore,
            navigation: rootNavigation,
            fixtureRoomID: rootNavigation.fixtureRoomID,
            fixtureInitialMessage: localE2EConversationLaunchFixture?.initialMessage,
            fixtureInitialMentionHandles: localE2EConversationLaunchFixture?.initialMentionHandles,
            onConversationAppear: { roomID, token in
                appStore.markConversationVisible(roomID: roomID, token: token)
                conversationStore.markActiveConversationVisible(roomID: roomID.rawValue, token: token)
            },
            onConversationDisappear: { token in
                appStore.markConversationDisappeared(token: token)
                conversationStore.markActiveConversationDisappeared(token: token)
            }
        )
    }

    var body: some View {
        DuoSystemVerticalBarScope { hasSystemVerticalBar in
            let activeLayoutMode = desiredLayoutMode(hasSystemVerticalBar: hasSystemVerticalBar)
            Group {
                if activeLayoutMode == .split {
                    splitShell
                } else {
                    compactShell
                }
            }
            .onAppear {
                rootNavigation.setLayoutMode(activeLayoutMode)
                conversationStore.setSceneActive(scenePhase == .active)
            }
            .onChange(of: activeLayoutMode) { _, nextMode in
                rootNavigation.setLayoutMode(nextMode)
            }
            .onChange(of: scenePhase) { _, nextPhase in
                conversationStore.setSceneActive(nextPhase == .active)
            }
        }
        .observeIMWindowSize { windowSize = $0 }
        .environment(\.imWindowSize, windowSize)
        .environment(\.isCompactHeightWindow, isCompactHeightWindow)
        .task(id: InvitationPresentationKey(url: pendingGroupInvitationURL, isActive: scenePhase == .active)) {
            guard scenePhase == .active,
                  let url = pendingGroupInvitationURL, let invitations = groupInvitationStore else { return }
            // The signed-in presentation owns this work. Cold-start URLs
            // remain pending until its shared invitation sheet host is mounted.
            rootNavigation.select(.conversations)
            rootNavigation.ensureSplitSidebarVisible()
            Logger(subsystem: "com.stskcxfz.imapp", category: "GroupInvitationRouting")
                .info("Opening pending invitation on active signed-in presentation")
            await invitations.open(url.absoluteString)
            Logger(subsystem: "com.stskcxfz.imapp", category: "GroupInvitationRouting")
                .info("Invitation preview returned; cancelled: \(Task.isCancelled, privacy: .public), presenting: \(invitations.isPresentingJoin, privacy: .public)")
            guard !Task.isCancelled, pendingGroupInvitationURL == url else { return }
            pendingGroupInvitationURL = nil
        }
        .task(id: FriendDeepLinkKey(handle: pendingFriendHandle, isActive: scenePhase == .active)) {
            guard scenePhase == .active, let handle = pendingFriendHandle else { return }
            pendingFriendHandle = nil
            openAddFriend(withHandle: handle)
        }
        .task(id: NotificationPresentationKey(route: appStore.pendingNotificationRoute, isActive: scenePhase == .active)) {
            guard !Task.isCancelled, scenePhase == .active, let target = appStore.consumePendingNotificationRoute(for: conversationStore) else { return }
            isPresentingPublicIdentity = false
            rootNavigation.showConversation(target)
        }
        .onDisappear {
            signOutTask?.cancel()
            sheetTransitionTask?.cancel()
        }
        .sheet(item: presentedSheetBinding) { sheet in
            Group {
                switch sheet {
                case .joinGroup:
                    if let groupInvitationStore {
                        GroupJoinSheet(
                            store: groupInvitationStore,
                            onScannedAddFriend: { handle in
                                groupInvitationStore.dismissJoin()
                                openAddFriend(withHandle: handle)
                            }
                        )
                    }
                case .publicIdentity:
                    if let publicIdentitySettingsStore {
                        NavigationStack(path: $publicIdentityPath) {
                            PublicIdentitySettingsView(store: publicIdentitySettingsStore, isModal: true) {
                                isPresentingPublicIdentity = false
                            }
                        }
                    }
                case .myQRCode:
                    MyQRCodeSheet(
                        displayName: publicIdentitySettingsStore?.displayName ?? "我的资料",
                        handle: publicIdentitySettingsStore?.handle ?? "",
                        avatarKey: publicIdentitySettingsStore?.profileUserID.map { .init(userID: $0, context: .relationship) },
                        avatar: publicIdentitySettingsStore?.currentAvatar,
                        onOpenScanner: {
                            scheduleSheet(.qrScanner)
                        }
                    )
                case .qrScanner:
                    UnifiedQRScannerSheet(
                        onDetectedCode: { raw in
                            handleScannedQRCode(raw)
                        },
                        onOpenMyQRCode: (publicIdentitySettingsStore?.handle.isEmpty == false)
                            ? { scheduleSheet(.myQRCode) }
                            : nil
                    )
                }
            }
            .platformSheetSize(.standard)
        }
            .task { await publicIdentitySettingsStore?.load() }
            .task(id: ObjectIdentifier(contactsStore)) { await contactsStore.observeProjectionChanges() }
            .task { await conversationStore.observeGroupCreation() }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await conversationStore.observeUnreadBadge { count in
                    guard !Task.isCancelled, appStore.conversationStore === conversationStore else { return }
                    try? await UNUserNotificationCenter.current().setBadgeCount(count)
                }
            }
            .authorPresentationPage(context: .list(signedInProfilePageID))
            .environment(\.userInteractionContext, .init(contacts: contactsStore, conversations: conversationStore, navigation: rootNavigation))
    }

    private var compactShell: some View {
        NavigationStack(path: rootNavigation.pathBinding) {
            #if os(macOS)
            ZStack(alignment: .bottom) {
                splitSidebarContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaPadding(.bottom, 72)

                SidebarBottomTabBar(
                    selectedTab: rootNavigation.selectedTab,
                    unreadConversationCount: conversationStore.unmutedUnreadBadgeCount,
                    incomingFriendRequestCount: contactsStore.incomingRequestCount,
                    onSelectTab: { tab in
                        rootNavigation.select(tab)
                    }
                )
            }
            .navigationTitle("")
            .conversationDestinations(conversationNavigationDependencies)
            .navigationDestination(for: ContactsRoute.self) { contactsDestination($0) }
            .navigationDestination(for: AccountRoute.self) { accountDestination($0) }
            .navigationDestination(for: AccountResourceRoute.self) { accountResourceDestination($0) }
            #else
            TabView(selection: rootNavigation.tabBinding) {
                ConversationListView(
                    store: conversationStore,
                    localE2EConversationLaunchFixture: localE2EConversationLaunchFixture,
                    rootNavigation: rootNavigation
                )
                .tabItem { Label("消息", systemImage: "message") }
                .tag(RootNavigationStore.Tab.conversations)

                ContactsRootView(store: contactsStore, rootNavigation: rootNavigation)
                    .tabItem { Label("联系人", systemImage: "person.2") }
                    .badge(contactsStore.incomingRequestCount)
                    .tag(RootNavigationStore.Tab.contacts)

                accountHomeView
                    .tabItem { Label("我的", systemImage: "person.crop.circle") }
                    .tag(RootNavigationStore.Tab.account)
            }
            .navigationTitle(currentSidebarTitle)
            .platformInlineNavigationTitle()
            .duoRootVerticalBarCompression()
            .toolbar { primaryToolbarContent(isSplit: false) }
            .conversationDestinations(conversationNavigationDependencies)
            .navigationDestination(for: ContactsRoute.self) { contactsDestination($0) }
            .navigationDestination(for: AccountRoute.self) { accountDestination($0) }
            .navigationDestination(for: AccountResourceRoute.self) { accountResourceDestination($0) }
            #endif
        }
    }

    private var splitShell: some View {
        let sidebarWidths = DuoLayoutMetrics.splitSidebarWidths(for: windowSize.width)
        return IsolatedSplitContainer(rootNavigation: rootNavigation) {
            ZStack(alignment: .bottom) {
                splitSidebarContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaPadding(.bottom, 72)

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    SidebarBottomTabBar(
                        selectedTab: rootNavigation.selectedTab,
                        unreadConversationCount: conversationStore.unmutedUnreadBadgeCount,
                        incomingFriendRequestCount: contactsStore.incomingRequestCount,
                        onSelectTab: { tab in
                            rootNavigation.select(tab)
                            rootNavigation.ensureSplitSidebarVisible()
                        }
                    )
                }
                #if os(iOS)
                .ignoresSafeArea(.keyboard, edges: .bottom)
                #endif
            }
            #if os(macOS)
            .navigationTitle("")
            #else
            .navigationTitle(currentSidebarTitle)
            .platformInlineNavigationTitle()
            .toolbar { primaryToolbarContent(isSplit: true) }
            #endif
            .navigationSplitViewColumnWidth(
                min: sidebarWidths.min,
                ideal: sidebarWidths.ideal,
                max: sidebarWidths.max
            )
        } detail: {
            splitDetailContent
        }
    }

    @ViewBuilder
    private var splitSidebarContent: some View {
        switch rootNavigation.selectedTab {
        case .conversations:
            ConversationListView(
                store: conversationStore,
                localE2EConversationLaunchFixture: localE2EConversationLaunchFixture,
                rootNavigation: rootNavigation
            ) {
                macConversationSearchTrailing
            }
        case .contacts:
            ContactsRootView(
                store: contactsStore,
                rootNavigation: rootNavigation
            ) {
                macContactsSearchTrailing
            }
        case .account:
            accountHomeView
        }
    }

    @ViewBuilder
    private var splitDetailContent: some View {
        switch rootNavigation.selectedTab {
        case .conversations:
            NavigationStack(path: rootNavigation.conversationDetailPathBinding) {
                conversationSplitDetailRoot
                    .conversationDestinations(conversationNavigationDependencies)
                    .navigationDestination(for: ContactsRoute.self) { contactsDestination($0) }
                    .navigationDestination(for: AccountRoute.self) { accountDestination($0) }
                    .navigationDestination(for: AccountResourceRoute.self) { accountResourceDestination($0) }
            }
            .id(rootNavigation.conversationDetailResetToken)
        case .contacts:
            NavigationStack(path: rootNavigation.contactsDetailPathBinding) {
                contactsSplitDetailRoot
                    .conversationDestinations(conversationNavigationDependencies)
                    .navigationDestination(for: ContactsRoute.self) { contactsDestination($0) }
                    .navigationDestination(for: AccountRoute.self) { accountDestination($0) }
                    .navigationDestination(for: AccountResourceRoute.self) { accountResourceDestination($0) }
            }
            .id(rootNavigation.contactsDetailResetToken)
        case .account:
            NavigationStack(path: rootNavigation.accountDetailPathBinding) {
                accountSplitDetailRoot
                    .conversationDestinations(conversationNavigationDependencies)
                    .navigationDestination(for: ContactsRoute.self) { contactsDestination($0) }
                    .navigationDestination(for: AccountRoute.self) { accountDestination($0) }
                    .navigationDestination(for: AccountResourceRoute.self) { accountResourceDestination($0) }
            }
            .id(rootNavigation.accountDetailResetToken)
        }
    }

    @ViewBuilder
    private var conversationSplitDetailRoot: some View {
        switch rootNavigation.conversationSelection {
        case let .room(route):
            HostedConversationDetailView(dependencies: conversationNavigationDependencies, route: route)
                .id(route.roomID)
        case let .localDirect(route):
            if let service = conversationStore.localDirectConversationService,
               let operationID = route.operationID.uuidValue {
                HostedLocalDirectConversationView(
                    dependencies: conversationNavigationDependencies,
                    operationID: operationID,
                    service: service
                )
            } else {
                SplitDetailPlaceholderView(tab: .conversations)
            }
        case let .roomMessageSearch(route):
            HostedConversationRoomMessageSearchView(dependencies: conversationNavigationDependencies, route: route)
        case nil:
            SplitDetailPlaceholderView(tab: .conversations)
        }
    }

    @ViewBuilder
    private var contactsSplitDetailRoot: some View {
        if let route = rootNavigation.contactsSelection {
            contactsDestination(route)
        } else {
            SplitDetailPlaceholderView(tab: .contacts)
        }
    }

    @ViewBuilder
    private var accountSplitDetailRoot: some View {
        if let route = rootNavigation.accountSelection {
            accountDestination(route)
        } else {
            SplitDetailPlaceholderView(tab: .account)
        }
    }

    private var accountHomeView: some View {
        AccountHomeView(
            displayName: publicIdentitySettingsStore?.displayName ?? "我的资料",
            handle: publicIdentitySettingsStore?.handle ?? "",
            avatarKey: publicIdentitySettingsStore?.profileUserID.map { .init(userID: $0, context: .relationship) },
            avatar: publicIdentitySettingsStore?.currentAvatar,
            selectedRoute: rootNavigation.highlightedAccountRoute,
            canOpenPublicIdentity: publicIdentitySettingsStore != nil,
            canOpenDevices: deviceSessionsStore != nil,
            canOpenSecurity: passwordLifecycleClient != nil,
            openPublicIdentity: { isPresentingPublicIdentity = true },
            openMyQRCode: (publicIdentitySettingsStore?.handle.isEmpty == false)
                ? { isPresentingMyQRCode = true }
                : nil,
            openDevices: { rootNavigation.push(AccountRoute.deviceSessions) },
            openPrivacy: { rootNavigation.push(AccountRoute.privacy) },
            openSecurity: { rootNavigation.push(AccountRoute.accountSecurity) },
            openFavorites: { rootNavigation.push(AccountRoute.favorites) },
            openStickers: { rootNavigation.push(AccountRoute.stickers) },
            openResources: { rootNavigation.push(AccountRoute.resources) },
            openSettings: { rootNavigation.push(AccountRoute.settings) }
        )
    }

    @ViewBuilder
    private var macConversationSearchTrailing: some View {
        #if os(macOS)
        HStack(spacing: 2) {
            ConnectionStatusButton(
                presentation: .init(
                    coverage: appStore.realtimeCoverage,
                    accountWorkPaused: appStore.accountWorkPaused,
                    isResumingAccountWork: appStore.isResumingAccountWork
                ),
                navigationTitle: nil,
                onResume: { Task { await appStore.resumeAccountWork() } }
            )
            conversationToolsMenu
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
        }
        .padding(.horizontal, 6)
        .frame(height: 36)
        .modifier(MacSearchBarCapsuleSurface())
        #endif
    }

    @ViewBuilder
    private var macContactsSearchTrailing: some View {
        #if os(macOS)
        Button {
            rootNavigation.pushDetail(ContactsRoute.addFriend)
        } label: {
            Image(systemName: "person.badge.plus")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(MacSearchBarCapsuleSurface())
        .help("添加好友")
        .accessibilityLabel("添加好友")
        .accessibilityIdentifier("im.contacts.add")
        #endif
    }

    private var currentSidebarTitle: String {
        switch rootNavigation.selectedTab {
        case .conversations: conversationStore.isShowingArchived ? "隐藏的聊天" : "消息"
        case .contacts: "联系人"
        case .account: "我的"
        }
    }

    private var connectionStatusNavigationTitle: String? {
        #if os(macOS)
        nil
        #else
        conversationStore.isShowingArchived ? "隐藏的聊天" : "消息"
        #endif
    }

    @ToolbarContentBuilder
    private func primaryToolbarContent(isSplit: Bool) -> some ToolbarContent {
        let actionPlacement: ToolbarItemPlacement = isSplit ? .platformTopBarLeading : .platformTopBarTrailing
        if rootNavigation.selectedTab == .conversations {
            ToolbarItem(placement: .principal) {
                ConnectionStatusButton(
                    presentation: .init(
                        coverage: appStore.realtimeCoverage,
                        accountWorkPaused: appStore.accountWorkPaused,
                        isResumingAccountWork: appStore.isResumingAccountWork
                    ),
                    navigationTitle: connectionStatusNavigationTitle,
                    onResume: { Task { await appStore.resumeAccountWork() } }
                )
                #if os(iOS)
                .environment(\.dynamicTypeSize, contentTypeSize)
                .accessibilityShowsLargeContentViewer { Text(connectionStatusNavigationTitle ?? "连接与同步状态") }
                #endif
            }
            .duoHorizontalOnlyAxis()
            ToolbarItem(placement: actionPlacement) {
                conversationToolsMenu
            }
            .duoVerticalPreferredAxis()
        } else if rootNavigation.selectedTab == .contacts {
            ToolbarItem(placement: actionPlacement) {
                Button {
                    rootNavigation.pushDetail(ContactsRoute.addFriend)
                } label: {
                    Label("添加好友", systemImage: "person.badge.plus")
                }
                .accessibilityIdentifier("im.contacts.add")
            }
            .duoVerticalPreferredAxis()
        }
    }

    @ViewBuilder
    private func contactsDestination(_ route: ContactsRoute) -> some View {
        switch route {
        case .groups:
            GroupDirectoryView(
                store: conversationStore.makeGroupDirectoryStore(),
                conversations: conversationStore,
                navigation: rootNavigation,
                invitations: groupInvitationStore
            )
        case .requests:
            FriendRequestsView(store: contactsStore)
        case .addFriend:
            AddFriendView(
                store: contactsStore,
                myHandle: publicIdentitySettingsStore?.handle,
                onOpenScanner: { isPresentingQRScanner = true },
                onOpenMyQRCode: (publicIdentitySettingsStore?.handle.isEmpty == false)
                    ? { isPresentingMyQRCode = true }
                    : nil
            )
        case let .contact(userID):
            UserProfileSheet(key: .init(userID: userID, context: .relationship), usesNavigationStack: false)
                .id(userID)
        }
    }

    @ViewBuilder
    private func accountDestination(_ route: AccountRoute) -> some View {
        switch route {
        case .resources:
            if let library = appStore.resourceLibrary {
                AccountResourceHome(library: library)
            } else {
                ContentUnavailableView("文件与存储暂不可用", systemImage: "folder.badge.questionmark")
            }
        case .favorites:
            FavoriteMessagesSheet(store: conversationStore, usesNavigationStack: false) { favoriteID in
                rootNavigation.push(AccountRoute.favoriteDetail(favoriteID))
            }
        case .stickers:
            if let stickerStore = appStore.stickerStore {
                AccountStickersManagementView(store: stickerStore)
            } else {
                ContentUnavailableView("表情包暂不可用", systemImage: "face.smiling")
            }
        case let .favoriteDetail(id):
            FavoriteDetailPage(id: id, store: conversationStore)
        case .privacy:
            PrivacySettingsView(
                store: privacySettingsStore,
                userBlockSettingsStore: userBlockSettingsStore
            )
        case .deviceSessions:
            if let deviceSessionsStore {
                DeviceSessionsView(
                    store: deviceSessionsStore,
                    exitConfirmation: appStore.deviceRevocationPresentation,
                    retryExitConfirmation: { await appStore.retryDeviceRevocation() }
                )
            }
        case .accountSecurity:
            if let passwordLifecycleClient {
                AccountSecurityView(
                    client: passwordLifecycleClient,
                    isModal: false,
                    passwordChanged: signOut
                )
            }
        case .settings:
            AccountSettingsView(isSigningOut: signOutTask != nil) {
                guard signOutTask == nil else { return }
                signOutTask = Task {
                    await signOut()
                    guard !Task.isCancelled else { return }
                    signOutTask = nil
                }
            }
        }
    }

    @ViewBuilder
    private func accountResourceDestination(_ route: AccountResourceRoute) -> some View {
        if let library = appStore.resourceLibrary {
            switch route {
            case let .directory(room):
                AccountResourceDirectory(library: library, room: room)
            case .transfers:
                AccountResourceTransfers(center: library.center)
            case .storage:
                ResourceStorageSettings(center: library.center)
            case .network:
                ResourceNetworkSettings(center: library.center)
            case let .detail(key):
                AccountResourceDetail(library: library, key: key)
            }
        } else {
            ContentUnavailableView("文件与存储暂不可用", systemImage: "folder.badge.questionmark")
        }
    }

    private func handleScannedQRCode(_ rawValue: String) -> String? {
        guard let payload = IMQRCodePayload.parse(rawValue) else {
            return "未识别到有效的 iIM 好友名片或群邀请二维码。"
        }
        switch payload {
        case .addFriend(let handle):
            isPresentingQRScanner = false
            openAddFriend(withHandle: handle)
            return nil
        case .groupInvite(let raw):
            guard let groupInvitationStore else {
                return "当前无法处理群聊邀请。"
            }
            isPresentingQRScanner = false
            sheetTransitionTask?.cancel()
            sheetTransitionTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                await groupInvitationStore.open(raw)
            }
            return nil
        }
    }

    private func openAddFriend(withHandle handle: String) {
        let formatted = handle.hasPrefix("@") ? handle : "@\(handle)"
        isPresentingPublicIdentity = false
        isPresentingMyQRCode = false
        isPresentingQRScanner = false
        rootNavigation.select(.contacts)
        rootNavigation.ensureSplitSidebarVisible()
        rootNavigation.pushDetail(ContactsRoute.addFriend)
        Task { @MainActor in
            contactsStore.addFriendHandle = formatted
            await contactsStore.resolveAddFriend()
        }
    }

    private func scheduleSheet(_ target: PresentedSheet) {
        sheetTransitionTask?.cancel()
        sheetTransitionTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled else { return }
            switch target {
            case .myQRCode:
                isPresentingMyQRCode = true
            case .qrScanner:
                isPresentingQRScanner = true
            case .publicIdentity:
                isPresentingPublicIdentity = true
            case .joinGroup:
                groupInvitationStore?.isPresentingJoin = true
            }
        }
    }
}

/// 隔离 `NavigationSplitView` 折叠态状态订阅，避免点击展开/收起侧边栏时在动画中途触发整个 `SignedInRootView` 重绘。
private struct IsolatedSplitContainer<Sidebar: View, Detail: View>: View {
    let rootNavigation: RootNavigationStore
    let sidebar: Sidebar
    let detail: Detail

    @State private var localVisibility: NavigationSplitViewVisibility = .all

    init(
        rootNavigation: RootNavigationStore,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) {
        self.rootNavigation = rootNavigation
        self.sidebar = sidebar()
        self.detail = detail()
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $localVisibility) {
            sidebar
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .onAppear {
            if localVisibility != rootNavigation.splitColumnVisibility {
                localVisibility = rootNavigation.splitColumnVisibility
            }
        }
        .onChange(of: localVisibility) { _, next in
            rootNavigation.setSplitColumnVisibility(next)
        }
        .onChange(of: rootNavigation.splitColumnVisibility) { _, next in
            if localVisibility != next {
                localVisibility = next
            }
        }
    }
}
