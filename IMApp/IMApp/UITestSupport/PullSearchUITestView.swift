#if DEBUG
import Foundation
import IMClientKit
import IMCore
import SwiftUI
import notify

/// 在隔离的本地数据上运行实际的会话、联系人列表和搜索结果页。
struct PullSearchUITestView: View {
    @State private var navigation = RootNavigationStore()
    @State private var conversations: ConversationListStore
    @State private var contacts: ContactsStore

    init(fixture: AppLaunchConfiguration.PullSearchFixture) {
        let source = SearchDirectory(count: fixture == .populated ? 32 : 0)
        let user = UserID(uuid: UUID())
        let chat = SampleChat.shared
        let editor: any MessageEditing = ProcessInfo.processInfo.arguments.contains("ui-testing-queued-conflict")
            ? SampleConflictEditor(user: user) : chat
        _conversations = State(initialValue: ConversationListStore(environment: .init(
            userID: user.rawValue,
            projections: .init(dataSource: source, messageSearcher: source, groupAnnouncementReader: chat, groupRolePolicyReader: chat),
            messages: .init(withdrawer: chat, editor: editor),
            groups: .init(announcementManager: chat, memberDirectory: chat),
            runtime: .init(projectionChangeNotifier: chat.changes)
        )))
        _contacts = State(initialValue: ContactsStore(
            dataSource: source, identityResolver: source, socialOperations: source,
            directConversationOpener: source, currentUserID: user
        ))
    }

    var body: some View {
        NavigationStack(path: navigation.pathBinding) {
            TabView(selection: navigation.tabBinding) {
                ConversationListView(store: conversations, rootNavigation: navigation)
                    .tabItem { Label("消息", systemImage: "message") }
                    .tag(RootNavigationStore.Tab.conversations)
                ContactsRootView(store: contacts, rootNavigation: navigation)
                    .tabItem { Label("联系人", systemImage: "person.2") }
                    .tag(RootNavigationStore.Tab.contacts)
            }
            .navigationTitle(navigation.selectedTab == .conversations ? "消息" : "联系人")
            .platformInlineNavigationTitle()
            .conversationDestinations(.init(conversationStore: conversations, groupInvitationStore: nil, navigation: navigation))
        }
        .environment(\.userInteractionContext, .init(contacts: contacts, conversations: conversations, navigation: navigation))
        .task { await contacts.loadInitialLocalContent() }
        .task {
            guard ProcessInfo.processInfo.arguments.contains("ui-testing-external-edits") else { return }
            // The UI test runs in another process and signals only after it can see the draft.
            let events = AsyncStream<String> { continuation in
                let tokens = ["edit", "withdraw", "deny", "grant", "unavailable"].compactMap { action -> Int32? in
                    var token: Int32 = 0
                    let status = notify_register_dispatch("im.local.sample.\(action)", &token, .main) { _ in
                        continuation.yield(action)
                    }
                    return status == NOTIFY_STATUS_OK ? token : nil
                }
                continuation.onTermination = { _ in for token in tokens { notify_cancel(token) } }
            }
            for await action in events {
                let chat = SampleChat.shared
                if action == "withdraw" {
                    _ = try? await chat.withdraw(messageID: "weekend", in: "sample-100", expectedMessageRevision: 3)
                } else if action == "edit" {
                    _ = try? await chat.edit(messageID: "weekend", in: "sample-100", expectedMessageRevision: 1, text: "周日见")
                } else {
                    await chat.changeAnnouncementAccess(action)
                }
            }
        }
    }
}

/// The first submission loses to another device. Reopening the real edit sheet
/// reads its frozen payload from the same operation journal used in production.
private actor SampleConflictEditor: MessageEditing, MessageMutationManaging {
    private let user: UserID
    private var service: MessageMutationOperationService?

    init(user: UserID) { self.user = user }

    func edit(messageID: String, in roomID: String, expectedMessageRevision: UInt64, text: String) async throws -> MessageEditOutcome {
        let chat = SampleChat.shared
        if expectedMessageRevision != 1 {
            return try await chat.edit(messageID: messageID, in: roomID, expectedMessageRevision: expectedMessageRevision, text: text)
        }
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "edits.sqlite")
        let journal = try await LocalStoreBootstrapper(bindingStore: Binding()).open(databaseURL: url, userID: user)
        let queue = MessageMutationOperationService(accountID: user, store: journal, client: Conflict())
        let id = try await queue.enqueueEdit(roomID: RoomID(roomID), messageID: MessageID(messageID), expectedRevision: 1, text: text)
        guard let work = try await journal.operationWork(id: id),
              case .claimed(let claim) = try await journal.claimOperationWork(id: id, ownerID: UUID(), action: .submit, now: work.nextActionAt),
              try await chat.edit(messageID: messageID, in: roomID, expectedMessageRevision: 1, text: "周日见") == .accepted
        else { throw OperationWorkError.invalidTransition }
        try await queue.execute(claim)
        service = queue
        return .queuedForRetry
    }

    func mutationUpdates(roomID: String) async throws -> AsyncThrowingStream<[MessageMutationSnapshot], any Error> {
        guard let service else { return .init { $0.finish() } }
        return try await service.updates(roomID: RoomID(roomID))
    }

    func resumeMutationConfirmation(workID: UUID) async throws { throw OperationWorkError.invalidTransition }

    private struct Binding: InstallationBindingStore {
        func load() -> LocalInstallationBinding? { nil }
        func save(_ binding: LocalInstallationBinding) {}
        func delete() {}
    }

    private struct Conflict: MessageMutationOperationClient {
        func submit(_ payload: MessageMutationPayload) async throws -> MessageMutationRecoveryResult {
            .receipt(try .init(identity: payload.identity, fingerprint: payload.fingerprint,
                               outcome: .rejected(.revisionConflict(current: 2)),
                               resolvedAtMilliseconds: UInt64(Date().timeIntervalSince1970 * 1000)))
        }
        func recover(_ request: MessageMutationRecoveryRequest) async throws -> MessageMutationRecoveryResult {
            throw OperationWorkError.invalidTransition
        }
    }
}

/// 同一测试进程的多个窗口共享消息、公告，重启后恢复初始样例。
private actor SampleChat: GroupAnnouncementReading, GroupAnnouncementManaging, MessageEditing, MessageWithdrawing,
    GroupMemberDirectoryReading, GroupRolePolicyAccessing {
    private var permissionRevision: UInt64 = 1
    private var announcementAccess = "grant"

    func changeAnnouncementAccess(_ access: String) async {
        permissionRevision += 1
        announcementAccess = access
        await changes.publish(.init(scopes: .conversationMetadata, requiresImmediateRefresh: true, roomIDs: ["sample-100"]))
    }

    func members(in roomID: String, cursor: String?) async throws -> GroupMemberPage {
        .init(membershipRevision: 1, actorRole: "成员", members: [], nextCursor: nil)
    }

    func groupRolePolicyState(in roomID: String) async throws -> ClientGroupRolePolicyState {
        let permissions: Set<GroupPermission> = announcementAccess == "grant"
            ? [.sendMessages, .manageAnnouncements] : [.sendMessages]
        return .init(policies: [.init(roomID: try RoomID(roomID), role: .member,
            permissions: permissions, revision: permissionRevision)],
            recovery: announcementAccess == "unavailable" ? .unavailable : .ready)
    }

    func retryGroupRolePolicyRecovery(in roomID: String) async throws -> ClientGroupRolePolicyState {
        try await groupRolePolicyState(in: roomID)
    }

    static let shared = SampleChat()
    let changes = ProjectionChangeNotifier()
    private var boards: [String: ClientGroupAnnouncement] = [:]

    private var messages: [String: ConversationMessageItem] = [:]

    func message(in roomID: String) -> ConversationMessageItem {
        if let message = messages[roomID] { return message }
        let initial = ConversationMessageItem(id: "weekend", revision: 1, text: "周末见",
            createdAt: .now, isOutgoing: true, isWithdrawn: false)
        messages[roomID] = initial
        return initial
    }

    private func update(_ id: String, in roomID: String, revision: UInt64, text: String?) async -> Bool {
        let previous = message(in: roomID)
        guard previous.id == id, previous.revision == revision, !previous.isWithdrawn else { return false }
        messages[roomID] = .init(id: id, revision: revision + 1, text: text ?? "消息已撤回",
            createdAt: previous.createdAt, isOutgoing: true, isWithdrawn: text == nil)
        await changes.publish(.init(scopes: .conversationTimeline, requiresImmediateRefresh: true, roomIDs: [roomID]))
        return true
    }

    func edit(messageID: String, in roomID: String, expectedMessageRevision: UInt64, text: String) async throws -> MessageEditOutcome {
        await update(messageID, in: roomID, revision: expectedMessageRevision, text: text)
            ? .accepted : .rejected(code: "REVISION_CONFLICT")
    }

    func withdraw(messageID: String, in roomID: String, expectedMessageRevision: UInt64) async throws -> MessageWithdrawalOutcome {
        await update(messageID, in: roomID, revision: expectedMessageRevision, text: nil)
            ? .accepted : .rejected(code: "REVISION_CONFLICT")
    }

    private func current(_ roomID: String) throws -> ClientGroupAnnouncement {
        if let saved = boards[roomID] { return saved }
        let initial = try ClientGroupAnnouncement(
            roomID: RoomID(roomID), body: "周六下午两点读书会", revision: 1, updatedAt: .now
        )
        boards[roomID] = initial
        return initial
    }

    func groupAnnouncement(in roomID: String) async throws -> ClientGroupAnnouncement? {
        try current(roomID)
    }

    func setAnnouncement(roomID: String, body: String, expectedRevision: UInt64) async throws -> ConversationCapabilityOutcome {
        let previous = try current(roomID)
        guard previous.revision == expectedRevision else { return .rejected(code: "REVISION_CONFLICT") }
        boards[roomID] = .init(roomID: previous.roomID, body: body, revision: expectedRevision + 1, updatedAt: .now)
        await changes.publish(.init(scopes: .conversationMetadata, requiresImmediateRefresh: true, roomIDs: [roomID]))
        return .accepted
    }
}

private struct SearchDirectory: ConversationDataSource, ContactsReading, PublicIdentityPresentationResolving,
    SocialOperationManaging, DirectConversationOpening, ConversationMessageSearching {
    let count: Int

    func conversationSummaryPage(for userID: String, isArchived: Bool, before cursor: ClientConversationListCursor?,
                                 limit: Int) async throws -> ConversationListPage {
        let items = (0..<count).map { index in
            ConversationListItem(id: "sample-\(index + 100)", title: "读书会 \(index + 100)", preview: "周末见",
                                 lastActivity: Date(timeIntervalSince1970: 1_780_000_000 - Double(index)),
                                 isOutgoing: false, kind: .group)
        }
        return .init(items: items, nextCursor: nil)
    }
    func timelinePage(in roomID: String, for userID: String, before cursor: ConversationTimelineCursor?,
                      limit: Int) async throws -> ConversationTimelinePage {
        let message = await SampleChat.shared.message(in: roomID)
        return .init(items: [.message(message, timelineSequence: 1)], olderCursor: nil)
    }
    func searchMessages(_ request: MessageSearchRequest) async throws -> MessageSearchPage {
        .init(hits: [], nextCursor: nil)
    }
    func timelineWindow(in roomID: String, for userID: String, around messageID: String,
                        before: Int, after: Int) async throws -> ConversationTimelineLocation { .unavailable }
    func directory() async throws -> [ContactProjection] {
        try (0..<count).map { index in
            let id = try UserID("sample-\(index + 100)")
            let identity = try PublicIdentity(userID: id, handle: PublicHandle("friend_\(index + 100)"),
                                              displayName: "好友 \(index + 100)", accountKind: .regular)
            return ContactProjection(userID: id, state: .accepted, requestedByUserID: nil,
                                     updatedAt: .now, publicIdentity: identity)
        }
    }
    func socialProposals() async -> AsyncThrowingStream<[SocialOperationProposal], any Error> { .init { $0.finish() } }
    func socialUpdates() async -> AsyncThrowingStream<[SocialOperationPending], any Error> { .init { $0.finish() } }

    private enum Operation: Error { case unsupported }
    func hydrateRelationshipProfiles(for userIDs: [UserID]) async throws { throw Operation.unsupported }
    func resolveForPresentation(handle: String) async throws -> PublicIdentityLookupSnapshot { throw Operation.unsupported }
    func openConversation(with publicIdentity: PublicIdentity) async throws -> String { throw Operation.unsupported }
    func saveSocialProposal(action: SocialOperationAction, target: UserID) async throws -> UUID { throw Operation.unsupported }
    func confirmSocialProposal(id: UUID, snapshot: SocialOperationSnapshot) async throws { throw Operation.unsupported }
    func discardSocialProposal(id: UUID) async throws { throw Operation.unsupported }
    func socialBaseline(target: UserID) async throws -> SocialOperationSnapshot { throw Operation.unsupported }
    func enqueueSocial(action: SocialOperationAction, snapshot: SocialOperationSnapshot) async throws { throw Operation.unsupported }
    func resumeSocialConfirmation(workID: UUID) async throws { throw Operation.unsupported }
}
#endif
