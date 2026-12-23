import IMClientKit
import IMCore
import Observation
import SwiftUI

/// 群邀请管理与入群申请的界面状态容器。
///
/// 它同时承载「管理端」的邀请列表/待处理申请，以及「申请人端」的扫码预览与提交状态；
/// 每个操作标识都会在本地缓存以复用，使重试保持幂等。
@MainActor
@Observable
final class GroupInvitationStore {
    private let client: any ClientGroupInvitationManaging
    private let operations:GroupInvitationService
    private(set) var pending:[InvitationPending]=[]
    private var managementBaseline:GroupInvitationOperationBaseline?
    private var baselineDeadline:ContinuousClock.Instant?
    private(set) var links: [GroupInviteLink] = []
    private(set) var requests: [ClientGroupJoinRequest] = []
    private(set) var nextRequestCursor: String?
    private(set) var hasEarlierRequests = false
    private var managementRoomID: RoomID?
    private var minimumMembershipRevision: UInt64 = 0
    private var managementGeneration = UUID()
    private var managementTask: Task<Void, Error>?
    /// 已成功预览、可以与提交动作配对的邀请。
    ///
    /// 令牌只有先经过一次成功且匹配的预览，才可能进入提交阶段。
    private struct PreviewedInvitation {
        let secret: GroupInviteSecret
        let preview: GroupInvitePreview
    }
    private enum JoinState {
        case idle
        case loading
        case ready(PreviewedInvitation)
        case submitting(PreviewedInvitation)
        case cancelling(PreviewedInvitation)
        case retryable(PreviewedInvitation, String)
        case completed(PreviewedInvitation, String)
        case failed(String)
    }
    private var joinState: JoinState = .idle
    @ObservationIgnored private var joinGeneration = UUID()
    @ObservationIgnored private var previewTask: Task<GroupInvitePreview, any Error>?
    @ObservationIgnored private var isInvalidated = false

    private var previewedInvitation: PreviewedInvitation? {
        switch joinState {
        case .ready(let value), .submitting(let value), .cancelling(let value), .retryable(let value, _), .completed(let value, _): value
        case .idle, .loading, .failed: nil
        }
    }
    /// 当前预览到的邀请信息；未处于可预览状态时为 `nil`。
    var preview: GroupInvitePreview? { previewedInvitation?.preview }
    /// 当前是否处于预览加载或提交过程中。
    var isJoining: Bool {
        switch joinState { case .loading, .submitting, .cancelling: true; default: false }
    }
    /// 当前是否可以提交入群申请。
    ///
    /// 仅无申请或已取消的邀请允许提交；已失效、已是成员或正在处理时返回 `false`。
    var canSubmit: Bool {
        guard !isInvalidated, !pending.contains(where: { $0.intent.roomID == previewedInvitation?.preview.roomID && $0.preparationState != .cancelled && $0.work?.scheduling != .finished }) else { return false }
        switch joinState {
        case .ready(let value), .retryable(let value, _):
            return !value.preview.isAlreadyMember && (value.preview.requestState == nil || value.preview.requestState == .cancelled)
        case .completed(let value, _):
            return !value.preview.isAlreadyMember && value.preview.requestState == .cancelled
        default: return false
        }
    }
    var canCancelRequest: Bool {
        !isInvalidated && !isJoining && preview?.requestState == .pending && !pending.contains(where: {$0.intent.roomID == preview?.roomID && $0.work?.scheduling != .finished})
    }
    /// 面向用户的加入流程反馈文案；无反馈时为 `nil`。
    var joinFeedback: String? {
        switch joinState {
        case .failed(let message), .retryable(_, let message), .completed(_, let message): message
        default: nil
        }
    }
    private(set) var feedback: String?
    private(set) var isWorking = false
    var isPresentingJoin = false
    var isPresentingScanner = false

    init(client: any ClientGroupInvitationManaging, operations: GroupInvitationService) { self.client = client; self.operations = operations }
    init(client: any ClientGroupInvitationManaging, operations: InvitationOperationService) { self.client = client; self.operations = .init(service: operations) }

    var canManage:Bool {!isInvalidated && managementRoomID != nil && managementBaseline != nil && (baselineDeadline.map {$0 > .now} ?? false)}
    func observePending(roomID:String) async {
        guard let room=try? RoomID(roomID) else {return}
        do {
            for try await value in await operations.updates(roomID:room) {
                try Task.checkCancellation()
                guard !isInvalidated else {return}
                let prior=Set(pending.compactMap {$0.work?.scheduling == .finished ? $0.work?.id:nil})
                let completed=value.contains {$0.work?.scheduling == .finished && !prior.contains($0.work!.id)}
                pending=value
                if completed,managementRoomID==room {await loadManagement(roomID:room.rawValue)}
                if completed,let invitation=previewedInvitation,invitation.preview.roomID==room {
                    let generation=joinGeneration
                    do {
                        let updated=try await client.preview(secret:invitation.secret)
                        try Task.checkCancellation()
                        guard generation==joinGeneration,!isInvalidated,updated.inviteID==invitation.preview.inviteID,updated.roomID==room else {continue}
                        joinState = .completed(.init(secret:invitation.secret,preview:updated),"已收到原操作结果，申请状态已更新。")
                    } catch is CancellationError {throw CancellationError()}
                    catch {guard generation==joinGeneration,!isInvalidated else {continue};joinState = .retryable(invitation,"原操作已有结果，当前邀请状态暂无法读取。")}
                }
            }
        }
        catch is CancellationError {}
        catch {feedback="本地邀请任务读取暂停。"}
    }
    func resume(_ value:InvitationPending) async {
        guard !isInvalidated else {return}
        do {if value.work != nil {try await operations.resume(id:value.id)} else {try await operations.closeOriginal(id:value.id)}}
        catch {feedback="原操作核对暂不可用。"}
    }
    func discard(_ value:InvitationPending) async {guard !isInvalidated else {return};do {try await operations.discard(id:value.id)} catch {feedback="无法移除草稿。"}}
    func reconfirm(_ value:InvitationPending) async {
        guard !isInvalidated else {return}
        do {
            let action:GroupInvitationOperationAction
            switch value.intent.action {
            case .create(let life,let uses,_):guard canManage,let baseline=managementBaseline else {throw InvitationPreparationError.confirmationRequired};action = .create(lifetimeSeconds:life,maximumApprovedUses:uses,expectedMembershipRevision:baseline.membershipRevision)
            case .revoke(let invite,_):guard canManage,let baseline=managementBaseline else {throw InvitationPreparationError.confirmationRequired};action = .revoke(inviteID:invite,expectedMembershipRevision:baseline.membershipRevision)
            case .decide(let request,let decision,_):guard canManage,let baseline=managementBaseline else {throw InvitationPreparationError.confirmationRequired};action = .decide(requestID:request,decision:decision,expectedMembershipRevision:baseline.membershipRevision)
            default:action=value.intent.action
            }
            let confirmation=try await operations.confirmation(roomID:value.intent.roomID,action:action)
            _ = try await operations.reconfirm(id:value.id,confirmation:confirmation)
            feedback="已明确重新确认原提案。"
        } catch {feedback="请刷新管理版本后重新确认。"}
    }

    /// 权限变化先清除旧链接和申请。没有邀请权限时不再读取管理数据。
    func updateManagementAccess(roomID: String, membershipRevision: UInt64?) async {
        guard !Task.isCancelled else { return }
        endManagement()
        guard let membershipRevision, let room = try? RoomID(roomID), !isInvalidated else { return }
        managementRoomID = room
        minimumMembershipRevision = membershipRevision
        await loadManagement(roomID: roomID)
    }

    func loadManagement(roomID: String) async {
        guard let room = try? RoomID(roomID) else { feedback = "群聊标识无效。"; return }
        guard !isInvalidated else { return }
        if managementRoomID != room {
            endManagement()
            managementRoomID = room
        }
        // A refresh owns a new publication generation even within the same room.
        // Await cancellation without allowing the old wrapper to publish its error.
        managementGeneration = UUID()
        let generation = managementGeneration
        if let prior = managementTask {
            prior.cancel()
            _ = await prior.result
        }
        guard generation == managementGeneration, !isInvalidated, !Task.isCancelled else { return }
        await perform { [self] in try await refreshManagement(room: room) }
    }

    func endManagement() {
        managementGeneration = UUID()
        managementRoomID = nil
        minimumMembershipRevision = 0
        managementBaseline=nil;baselineDeadline=nil
        managementTask?.cancel()
        links = []; requests = []; nextRequestCursor = nil; hasEarlierRequests = false; feedback = nil
    }

    /// 创建一条群邀请。
    ///
    /// - Parameters:
    ///   - roomID: 目标群组房间标识。
    ///   - lifetimeSeconds: 邀请有效期秒数，默认 7 天。
    ///   - maximumUses: 最多可被批准使用的次数，默认 100。
    func create(roomID: String, lifetimeSeconds: Int = 7 * 86_400, maximumUses: Int = 100) async {
        guard let room = try? RoomID(roomID) else { feedback = "群聊标识无效。"; return }
        guard managementRoomID == room else { return }
        guard canManage,let baseline=managementBaseline else {feedback="请先刷新管理权限与成员版本。";return}
        await perform { [self] in
            let confirmation=try await operations.confirmation(roomID:room,action:.create(lifetimeSeconds:UInt64(lifetimeSeconds),maximumApprovedUses:maximumUses,expectedMembershipRevision:baseline.membershipRevision))
            _ = try await operations.enqueue(confirmation);feedback="邀请创建意图已保存，等待权威结果。"
        }
    }

    /// 撤销一条群邀请。
    ///
    /// - Parameter link: 待撤销的邀请链接。
    func revoke(_ link: GroupInviteLink) async {
        guard managementRoomID == link.roomID else { return }
        guard canManage,let baseline=managementBaseline else {feedback="请先刷新管理权限与成员版本。";return}
        await perform { [self] in
            let confirmation=try await operations.confirmation(roomID:link.roomID,action:.revoke(inviteID:link.inviteID,expectedMembershipRevision:baseline.membershipRevision))
            _ = try await operations.enqueue(confirmation);feedback="撤销意图已保存，等待权威结果。"
        }
    }

    /// 批准或拒绝一条入群申请。
    ///
    /// - Parameters:
    ///   - request: 待处理的入群申请。
    ///   - decision: 批准或拒绝。
    func decide(_ request: ClientGroupJoinRequest, decision: GroupJoinDecision) async {
        guard managementRoomID == request.roomID, requests.contains(where: { $0.requestID == request.requestID }) else { return }
        guard canManage,let baseline=managementBaseline else {feedback="请先刷新管理权限与成员版本。";return}
        await perform { [self] in
            if let operation=request.resumableDecisionOperationID?.uuidValue,let original=pending.first(where: {$0.intent.identity.operation.rawOperationID==operation.uuidString}) {try await operations.resume(id:original.id);return}
            guard request.resumableDecisionOperationID == nil else {feedback="缺少原审批意图，请刷新原操作状态；不会另建审批身份。";return}
            let confirmation=try await operations.confirmation(roomID:request.roomID,action:.decide(requestID:request.requestID,decision:decision,expectedMembershipRevision:baseline.membershipRevision),operationID:UUID())
            _ = try await operations.enqueue(confirmation);feedback="审批意图已保存，等待权威结果。"
        }
    }

    /// 按游标继续读取待处理入群申请。
    ///
    /// - Parameter roomID: 目标群组房间标识。
    func loadMoreRequests(roomID: String) async {
        guard let room = try? RoomID(roomID), managementRoomID == room, let cursor = nextRequestCursor else { return }
        let generation = managementGeneration
        await perform { [self] in
            let page = try await client.pendingRequests(roomID: room, cursor: cursor, pageSize: 100)
            try Task.checkCancellation()
            guard managementGeneration == generation, managementRoomID == room else { return }
            try validate(page, room: room, cursor: cursor)
            let existing = Set(requests.map(\.requestID))
            requests.append(contentsOf: page.requests.filter { !existing.contains($0.requestID) })
            if requests.count > 1_000 {
                requests.removeFirst(requests.count - 1_000)
                hasEarlierRequests = true
            }
            nextRequestCursor = page.nextCursor
        }
    }

    /// 解析用户提供的邀请链接或二维码内容并进入预览流程。
    ///
    /// 只有预览成功且回传的秘密值与输入匹配时，后续才允许提交。
    ///
    /// - Parameter value: 邀请链接或扫码得到的原始文本。
    func open(_ value: String) async {
        guard !isInvalidated else { return }
        let secret = Self.secret(from: value)
        // Reopening the same ready invitation is a no-op. A different or
        // invalid token always removes the old submit capability first.
        if let secret, secret == previewedInvitation?.secret, !isJoining { return }
        cancelJoinWork()
        let generation = joinGeneration
        isPresentingJoin = true
        guard let secret else {
            joinState = .failed("邀请链接或二维码无效。")
            return
        }
        joinState = .loading
        let client = client
        // Store-owned work can be cancelled by a new link, dismissal or logout.
        let task = Task { try await client.preview(secret: secret) }
        previewTask = task
        do {
            let result = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: { task.cancel() }
            try Task.checkCancellation()
            guard generation == joinGeneration, !isInvalidated else { return }
            previewTask = nil
            joinState = .ready(.init(secret: secret, preview: result))
        } catch {
            guard generation == joinGeneration, !isInvalidated else { return }
            previewTask = nil
            joinState = error is CancellationError ? .idle : .failed(Self.errorMessage(error))
        }
    }

    /// 提交入群申请。
    ///
    /// - Parameter note: 可选的申请附言。
    func submit(note: String?) async {
        guard canSubmit, let invitation = previewedInvitation else { return }
        let generation=joinGeneration
        joinState = .submitting(invitation)
        do {
            let authorization=GroupInvitationSecretAuthorization(secret:invitation.secret)
            let confirmation=try await operations.confirmation(roomID:invitation.preview.roomID,action:.submit(inviteID:invitation.preview.inviteID,tokenDigest:authorization.tokenDigest,note:note))
            _ = try await operations.enqueue(confirmation,authorization:authorization)
            guard generation==joinGeneration,!isInvalidated else {return}
            joinState = .completed(invitation,"申请意图已安全保存，等待原操作结果。")
        } catch {
            guard generation==joinGeneration,!isInvalidated else {return}
            joinState = .retryable(invitation,Self.errorMessage(error))
        }
    }

    func cancelRequest() async {
        guard canCancelRequest,let invitation=previewedInvitation,let request=invitation.preview.requestID else {return}
        let generation=joinGeneration;joinState = .cancelling(invitation)
        do {
            let confirmation=try await operations.confirmation(roomID:invitation.preview.roomID,action:.cancel(requestID:request))
            _ = try await operations.enqueue(confirmation)
            guard generation==joinGeneration,!isInvalidated else {return}
            joinState = .completed(invitation,"取消意图已保存，等待权威结果。")
        } catch {guard generation==joinGeneration,!isInvalidated else {return};joinState = .retryable(invitation,Self.errorMessage(error))}
    }

    /// 结束当前加入流程并清空预览状态。
    func dismissJoin() {
        cancelJoinWork()
        isPresentingJoin = false
        isPresentingScanner = false
        joinState = .idle
    }

    /// 使整个容器失效；失效后不再接受新的提交动作。
    func invalidate() {
        isInvalidated = true
        endManagement()
        dismissJoin()
    }

    private func cancelJoinWork() {
        joinGeneration = UUID()
        previewTask?.cancel()
        previewTask = nil
    }

    static func inviteURL(for secret: GroupInviteSecret) -> URL {
        var components = URLComponents(); components.scheme = "iim"; components.host = "group-invite"; components.queryItems = [.init(name: "token", value: secret.rawValue)]
        return components.url!
    }

    private static func secret(from value: String) -> GroupInviteSecret? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let direct = try? GroupInviteSecret(trimmed) { return direct }
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "iim", url.host == "group-invite",
              let token = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "token" })?.value
        else { return nil }
        return try? .init(token)
    }

    private static func updatedPreview(_ current: GroupInvitePreview, request: ClientGroupJoinRequest) throws -> GroupInvitePreview {
        guard request.inviteID == current.inviteID, request.roomID == current.roomID else {
            throw ClientGroupInvitationError.invalidResponse
        }
        return try .init(
            inviteID: current.inviteID, roomID: current.roomID, roomTitle: current.roomTitle,
            expiresAt: current.expiresAt, requestState: request.state,
            requestID: request.requestID, isAlreadyMember: false
        )
    }
    private static func errorMessage(_ error: any Error) -> String {
        guard let error = error as? ClientGroupInvitationError else {
            return "邀请服务暂不可用，请检查网络后重试。"
        }
        return switch error {
        case .authorizationDenied: "没有管理该群邀请的权限。"
        case .unavailable: "邀请不存在、已撤销、已过期或次数已用完。"
        case .memberLimitReached: "群成员已达上限。"
        case .rateLimited: "操作过于频繁，请稍后重试。"
        case .conflict: "状态已变化，请刷新后重试。"
        default: "邀请服务暂不可用，请检查网络后重试。"
        }
    }
    private func refreshManagement(room: RoomID) async throws {
        try Task.checkCancellation()
        guard managementRoomID == room else { return }
        let generation = managementGeneration
        managementBaseline=nil;baselineDeadline=nil
        async let baseline = operations.baseline(roomID:room)
        async let refreshedLinks = client.activeInvites(roomID: room)
        async let refreshedRequests = client.pendingRequests(roomID: room, cursor: nil, pageSize: 100)
        let (newLinks, requestPage, authority) = try await (refreshedLinks, refreshedRequests, baseline)
        try Task.checkCancellation()
        guard generation == managementGeneration, managementRoomID == room, !isInvalidated else { return }
        guard authority.roomID == room, authority.membershipRevision >= minimumMembershipRevision else {
            throw ClientGroupInvitationError.authorizationDenied
        }
        guard newLinks.count <= 100, newLinks.allSatisfy({ $0.roomID == room }),
              Set(newLinks.map(\.inviteID)).count == newLinks.count else { throw ClientGroupInvitationError.invalidResponse }
        try validate(requestPage, room: room, cursor: nil)
        managementBaseline=authority;baselineDeadline = .now.advanced(by:.seconds(30))
        links = newLinks
        requests = requestPage.requests
        nextRequestCursor = requestPage.nextCursor
        hasEarlierRequests = false
        feedback = nil
    }
    private func validate(_ page: ClientGroupJoinRequestPage, room: RoomID, cursor: String?) throws {
        guard page.requests.count <= 100, Set(page.requests.map(\.requestID)).count == page.requests.count,
              page.requests.allSatisfy({ $0.roomID == room && $0.state == .pending }),
              page.nextCursor == nil || (page.nextCursor != cursor && page.nextCursor?.isEmpty == false && page.nextCursor!.utf8.count <= 1_024)
        else { throw ClientGroupInvitationError.invalidResponse }
    }
    private func perform(_ body: @escaping @MainActor () async throws -> Void) async {
        guard !isWorking, !isInvalidated else { return }
        let generation = managementGeneration
        isWorking = true
        let task = Task {
            defer { isWorking = false; managementTask = nil }
            try await body()
        }
        managementTask = task
        do { try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() } }
        catch is CancellationError { return }
        catch let error as ClientGroupInvitationError {
            guard managementGeneration == generation else { return }
            if error == .authorizationDenied {
                managementBaseline = nil; baselineDeadline = nil
                links = []; requests = []; nextRequestCursor = nil; hasEarlierRequests = false
            }
            feedback = switch error { case .authorizationDenied: "没有管理该群邀请的权限。"; case .unavailable: "邀请不存在、已撤销、已过期或次数已用完。"; case .memberLimitReached: "群成员已达上限。"; case .rateLimited: "操作过于频繁，请稍后重试。"; case .conflict: "状态已变化，请刷新后重试。"; default: "邀请服务暂不可用，请检查网络后重试。" }
        } catch {
            guard managementGeneration == generation else { return }
            if (error as? AuthSessionError) == .unauthenticated || (error as? AuthSessionError) == .sessionInvalidated {
                managementBaseline = nil; baselineDeadline = nil
                links = []; requests = []; nextRequestCursor = nil; hasEarlierRequests = false
            }
            feedback = "邀请服务暂不可用，请检查网络后重试。"
        }
    }
}

/// 群邀请管理页。
///
/// 展示该房间的邀请链接、二维码与待处理入群申请，并提供创建、复制、分享、撤销与审批入口。
struct GroupInvitationManagementSheet: View {
    @State private var invitationManagementPath = NavigationPath()

    @Bindable var store: GroupInvitationStore
    let group: GroupManagementStore
    private var roomID: String { group.roomID }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var profilePageID = UUID()
    @State private var copiedInviteID: String?
    @State private var copyFeedbackTask: Task<Void, Never>?

    var body: some View {
        NavigationStack(path: $invitationManagementPath) {
            ScrollView {
                VStack(spacing: 16) {
                    if let revision = group.invitationManagementRevision {
                        managementContent
                            .id(revision)
                    } else if group.isLoadingGroupMembers {
                        loadingPermissionsCard
                    } else {
                        noPermissionCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 32)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .background(PlatformSystemColors.systemGroupedBackground.ignoresSafeArea())
            .task {
                if group.groupMemberDirectoryIsStale && !group.isLoadingGroupMembers {
                    await group.loadGroupMembers(reset: true)
                }
            }
            .task(id: group.invitationManagementRevision) {
                await store.updateManagementAccess(roomID: roomID, membershipRevision: group.invitationManagementRevision)
            }
            .platformSheetHeader("群邀请与审批") {
                EmptyView()
            } trailing: {
                Button("完成") { dismiss() }
                    .accessibilityIdentifier("im.group-invite.done")
            }
            .task { await store.observePending(roomID: roomID) }
        }
        .authorPresentationPage(context: .list(profilePageID))
        .onDisappear {
            copyFeedbackTask?.cancel()
            store.endManagement()
        }
    }

    private var loadingPermissionsCard: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return HStack(spacing: 12) {
            ProgressView()
            Text("正在核对邀请权限…")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
    }

    private var noPermissionCard: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 56, height: 56)
                .background(PlatformSystemColors.secondarySystemBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)

            Text(group.groupMemberFeedback ?? "当前账号没有邀请管理权限")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("刷新权限") {
                Task { await group.loadGroupMembers(reset: true) }
            }
            .buttonStyle(PrimaryButtonStyle())
            .frame(maxWidth: 180)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var managementContent: some View {
        if let feedback = store.feedback {
            groupFeedbackBanner(feedback)
                .accessibilityIdentifier("im.group-invite.feedback")
        }

        createInviteCard

        if !store.links.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                groupSectionHeader(title: "有效邀请链接", count: store.links.count, tint: VisualStyle.AccountIcon.privacy)
                ForEach(store.links) { link in
                    inviteLinkCard(link)
                        .accessibilityIdentifier("im.group-invite.link.\(link.inviteID.rawValue)")
                }
            }
        }

        VStack(alignment: .leading, spacing: 10) {
            groupSectionHeader(title: "待审批入群申请", count: store.requests.count, tint: .orange)
            if store.requests.isEmpty {
                emptyRequestsCard
            } else {
                ForEach(store.requests) { request in
                    joinRequestCard(request)
                        .accessibilityIdentifier("im.group-join-request.\(request.requestID.rawValue)")
                }
                if store.nextRequestCursor != nil {
                    Button {
                        Task { await store.loadMoreRequests(roomID: roomID) }
                    } label: {
                        Text("加载更多申请")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(VisualStyle.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isWorking)
                    .accessibilityIdentifier("im.group-join-request.load-more")
                }
                if store.hasEarlierRequests {
                    Button {
                        Task { await store.loadManagement(roomID: roomID) }
                    } label: {
                        Text("返回列表开头")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isWorking)
                }
            }
        }

        if !store.pending.isEmpty {
            invitationPendingCard(store: store)
        }
    }

    private var createInviteCard: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "qrcode")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        VisualStyle.AccountIcon.privacy.gradient,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("群邀请二维码与链接")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("默认有效期 7 天、最多批准 100 人，可随时撤销")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                Task { await store.create(roomID: roomID) }
            } label: {
                HStack(spacing: 8) {
                    if store.isWorking {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else {
                        Image(systemName: "link.badge.plus")
                            .font(.subheadline.weight(.semibold))
                    }
                    Text("创建 7 天邀请链接")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(store.isWorking || !store.canManage)
            .accessibilityIdentifier("im.group-invite.create")
        }
        .padding(18)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.04), radius: 12, y: 4)
    }

    private func inviteLinkCard(_ link: GroupInviteLink) -> some View {
        let inviteURL = GroupInvitationStore.inviteURL(for: link.secret)
        let qrImage = IMQRCodeGenerator.generateImage(for: inviteURL.absoluteString, scale: 10)
        let remaining = max(0, link.maximumApprovedUses - link.approvedUseCount)
        let isCopied = copiedInviteID == link.inviteID.rawValue
        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let qrFrameShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return VStack(spacing: 16) {
            HStack(spacing: 8) {
                Text("剩余 \(remaining) 次")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(VisualStyle.AccountIcon.privacy)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        VisualStyle.AccountIcon.privacy.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: Capsule()
                    )

                Text("\(link.expiresAt, format: .dateTime.month().day().hour().minute()) 到期")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)
            }

            if let qrImage {
                Image(platformImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 188, height: 188)
                    .padding(14)
                    .background(Color.white, in: qrFrameShape)
                    .overlay {
                        qrFrameShape
                            .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.75)
                            .allowsHitTesting(false)
                    }
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.30 : 0.04), radius: 10, y: 3)
                    .accessibilityLabel("群邀请二维码")
                    .accessibilityIdentifier("im.group-invite.qr.\(link.inviteID.rawValue)")
            }

            Divider()
                .overlay(VisualStyle.separator)

            HStack(spacing: 10) {
                Button {
                    PlatformClipboard.copy(inviteURL.absoluteString)
                    withAnimation(.snappy(duration: 0.2)) {
                        copiedInviteID = link.inviteID.rawValue
                    }
                    copyFeedbackTask?.cancel()
                    copyFeedbackTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.8))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeOut(duration: 0.2)) {
                            copiedInviteID = nil
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.semibold))
                        Text(isCopied ? "已复制" : "复制链接")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(isCopied ? VisualStyle.AccountIcon.security : .primary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(
                        isCopied
                            ? VisualStyle.AccountIcon.security.opacity(colorScheme == .dark ? 0.18 : 0.12)
                            : PlatformSystemColors.secondarySystemBackground,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)

                ShareLink(item: inviteURL) {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.caption.weight(.semibold))
                        Text("分享")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(
                        PlatformSystemColors.secondarySystemBackground,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("im.group-invite.share.\(link.inviteID.rawValue)")

                Button(role: .destructive) {
                    Task { await store.revoke(link) }
                } label: {
                    Text("撤销")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(
                            Color.red.opacity(colorScheme == .dark ? 0.16 : 0.08),
                            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(store.isWorking || !store.canManage)
                .accessibilityIdentifier("im.group-invite.revoke.\(link.inviteID.rawValue)")
            }
        }
        .padding(18)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.04), radius: 12, y: 4)
    }

    private var emptyRequestsCard: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text("暂无待审批入群申请")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
    }

    private func joinRequestCard(_ request: ClientGroupJoinRequest) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let isDisabled = store.isWorking || !store.canManage
        return VStack(alignment: .leading, spacing: 12) {
            AuthorizedAvatarView(key: request.presentationKey, showsName: true)

            if let note = request.note, !note.isEmpty {
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlatformSystemColors.secondarySystemBackground,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
            }

            HStack(spacing: 10) {
                Button {
                    Task { await store.decide(request, decision: .approve) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                        Text("批准")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(
                        isDisabled ? Color.secondary.opacity(0.32) : VisualStyle.outgoing,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .accessibilityIdentifier("im.group-join-request.approve.\(request.requestID.rawValue)")

                Button(role: .destructive) {
                    Task { await store.decide(request, decision: .reject) }
                } label: {
                    Text("拒绝")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(
                            Color.red.opacity(colorScheme == .dark ? 0.16 : 0.08),
                            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .accessibilityIdentifier("im.group-join-request.reject.\(request.requestID.rawValue)")
            }
        }
        .padding(14)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
    }

    private func groupSectionHeader(title: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            if count > 0 {
                Text("\(count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.12), in: Capsule())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}

/// 入群申请页。
///
/// 支持扫码（摄像头 / 相册 / 拖拽图片）或粘贴链接进入预览，并在预览通过后提交带附言的入群申请。
struct GroupJoinSheet: View {
    @State private var joinGroupPath = NavigationPath()

    @Bindable var store: GroupInvitationStore
    var onScannedAddFriend: ((String) -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var input = ""
    @State private var note = ""

    private var trimmedInput: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack(path: $joinGroupPath) {
            ScrollView {
                VStack(spacing: 16) {
                    if let feedback = store.joinFeedback {
                        groupFeedbackBanner(feedback)
                            .accessibilityIdentifier("im.group-join.feedback")
                    }

                    if let preview = store.preview {
                        previewCard(preview)
                    } else {
                        entryCard
                    }

                    if store.isJoining {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在处理邀请…")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }

                    if !store.pending.isEmpty {
                        invitationPendingCard(store: store)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 32)
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            }
            .background(PlatformSystemColors.systemGroupedBackground.ignoresSafeArea())
            .platformScrollDismissesKeyboardImmediately()
            .task(id: store.preview?.roomID.rawValue) {
                if let room = store.preview?.roomID.rawValue {
                    await store.observePending(roomID: room)
                }
            }
            .platformSheetHeader("加入群聊") {
                Button("关闭") { store.dismissJoin() }
                    .accessibilityIdentifier("im.group-join.close")
            } trailing: {
                EmptyView()
            }
            .sheet(isPresented: $store.isPresentingScanner) {
                UnifiedQRScannerSheet(onDetectedCode: { raw in
                    guard let payload = IMQRCodePayload.parse(raw) else {
                        return "未识别到有效的群邀请或好友名片二维码。"
                    }
                    switch payload {
                    case .groupInvite(let value):
                        store.isPresentingScanner = false
                        Task { await store.open(value) }
                        return nil
                    case .addFriend(let handle):
                        if let onScannedAddFriend {
                            store.isPresentingScanner = false
                            onScannedAddFriend(handle)
                            return nil
                        }
                        return "这是一个好友名片二维码，请在「添加好友」或「扫一扫」中扫描。"
                    }
                })
            }
        }
    }

    private var entryCard: some View {
        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let fieldShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(
                        VisualStyle.AccountIcon.devices.gradient,
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("通过二维码或邀请链接加入")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("扫描群聊邀请二维码（支持相册识图），或直接粘贴邀请链接")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                store.isPresentingScanner = true
            } label: {
                Label("扫描二维码", systemImage: "qrcode.viewfinder")
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("im.group-join.scan")

            HStack(spacing: 10) {
                Rectangle().fill(VisualStyle.separator).frame(height: 0.5)
                Text("或粘贴链接")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Rectangle().fill(VisualStyle.separator).frame(height: 0.5)
            }

            HStack(spacing: 8) {
                TextField("粘贴链接或令牌", text: $input)
                    .textFieldStyle(.plain)
                    .platformAutocapitalizationDisabled()
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit {
                        guard !trimmedInput.isEmpty else { return }
                        Task { await store.open(trimmedInput) }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(PlatformSystemColors.secondarySystemBackground, in: fieldShape)
                    .overlay {
                        fieldShape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
                    }
                    .accessibilityIdentifier("im.group-join.input")

                Button {
                    Task { await store.open(trimmedInput) }
                } label: {
                    Text("读取邀请")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(trimmedInput.isEmpty ? Color.secondary : Color.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .background(
                            trimmedInput.isEmpty ? PlatformSystemColors.secondarySystemBackground : VisualStyle.outgoing,
                            in: fieldShape
                        )
                        .overlay {
                            if trimmedInput.isEmpty {
                                fieldShape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
                            }
                        }
                        .contentShape(fieldShape)
                }
                .buttonStyle(.plain)
                .disabled(trimmedInput.isEmpty)
                .accessibilityIdentifier("im.group-join.preview")
            }
        }
        .padding(18)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.04), radius: 12, y: 4)
    }

    private func previewCard(_ preview: GroupInvitePreview) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let fieldShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let canRequest = !preview.isAlreadyMember && (preview.requestState == nil || preview.requestState == .cancelled)

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                AvatarPlaceholder(symbol: "person.3.fill", title: preview.roomTitle, size: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text(preview.roomTitle)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text("邀请有效期至 \(preview.expiresAt, format: .dateTime.year().month().day().hour().minute())")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            Divider()
                .overlay(VisualStyle.separator)

            if canRequest {
                VStack(alignment: .leading, spacing: 8) {
                    Text("申请说明")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    TextField("可选，最多 500 字节", text: $note, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(2...5)
                        .padding(12)
                        .background(PlatformSystemColors.secondarySystemBackground, in: fieldShape)
                        .overlay {
                            fieldShape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
                        }
                        .accessibilityIdentifier("im.group-join.note")
                }

                Button {
                    Task { await store.submit(note: note) }
                } label: {
                    Label("提交入群申请", systemImage: "paperplane.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!store.canSubmit)
                .accessibilityIdentifier("im.group-join.submit")
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: preview.isAlreadyMember ? "checkmark.circle.fill" : "clock.fill")
                            .foregroundStyle(preview.isAlreadyMember ? VisualStyle.AccountIcon.security : .orange)
                            .accessibilityHidden(true)
                        Text(groupJoinStatus(preview))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .accessibilityIdentifier("im.group-join.status")
                    }

                    if preview.requestState == .pending {
                        Button(role: .destructive) {
                            Task { await store.cancelRequest() }
                        } label: {
                            Text("取消申请")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.orange)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.10),
                                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!store.canCancelRequest)
                        .accessibilityIdentifier("im.group-join.cancel")
                    }
                }
            }
        }
        .padding(18)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.04), radius: 12, y: 4)
    }
}

private func groupFeedbackBanner(_ message: String) -> some View {
    let isError = message.contains("无效") || message.contains("失败") || message.contains("无法") || message.contains("不可用")
    let tint: Color = isError ? .red : VisualStyle.AccountIcon.devices
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    return HStack(spacing: 10) {
        Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
            .font(.subheadline)
            .foregroundStyle(tint)
            .accessibilityHidden(true)
        Text(message)
            .font(.footnote.weight(.medium))
            .foregroundStyle(isError ? tint : .primary)
            .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 11)
    .background(tint.opacity(0.10), in: shape)
    .overlay {
        shape.strokeBorder(tint.opacity(0.22), lineWidth: 0.75).allowsHitTesting(false)
    }
}

private func groupJoinStatus(_ preview: GroupInvitePreview) -> String {
    if preview.isAlreadyMember { return "你已经是该群成员。" }
    return switch preview.requestState {
    case .pending, .approving: "入群申请正在等待审批。"
    case .approved: "入群申请已批准。"
    case .rejected: "入群申请已拒绝。"
    case .cancelled: "入群申请已取消。"
    case nil: "可以提交入群申请。"
    }
}

@MainActor
private func invitationPendingCard(store: GroupInvitationStore) -> some View {
    let cardShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
    return VStack(alignment: .leading, spacing: 10) {
        Text("持久邀请任务")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)

        ForEach(store.pending, id: \.id) { value in
            VStack(alignment: .leading, spacing: 8) {
                Text(invitationProposalDescription(value.intent.action))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)

                Text(value.work.map {
                    $0.scheduling == .finished
                        ? ($0.execution == .committed ? "原操作已有权威结果" : "原操作已关闭或拒绝，未确认新变更")
                        : "原操作结果待确认"
                } ?? "邀请提案待确认")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    if let work = value.work, work.scheduling == .needsAttention {
                        Button("继续核对") { Task { await store.resume(value) } }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(VisualStyle.outgoing, in: Capsule())
                            .buttonStyle(.plain)
                    }
                    if value.work == nil, value.confirmationRequired {
                        Button("重新确认") { Task { await store.reconfirm(value) } }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(VisualStyle.outgoing, in: Capsule())
                            .buttonStyle(.plain)
                        Button("核对并关闭") { Task { await store.resume(value) } }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(PlatformSystemColors.secondarySystemBackground, in: Capsule())
                            .buttonStyle(.plain)
                    }
                    if value.work == nil {
                        Button("移除草稿", role: .destructive) { Task { await store.discard(value) } }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(Color.red.opacity(0.10), in: Capsule())
                            .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(VisualStyle.surface, in: cardShape)
            .overlay {
                cardShape.strokeBorder(VisualStyle.separator, lineWidth: 0.5).allowsHitTesting(false)
            }
        }
    }
}

private func invitationProposalDescription(_ action: GroupInvitationOperationAction) -> String {
    switch action {
    case .create(let seconds, let uses, _): "创建邀请：有效期\(seconds)秒，最多\(uses)次"
    case .revoke(let invite, _): "撤销邀请 \(invite.rawValue)"
    case .submit(_, _, let note): "申请加入：\(note ?? "无附言")"
    case .cancel(let request): "取消申请 \(request.rawValue)"
    case .decide(let request, let decision, _): "审批申请 \(request.rawValue)：\(decision == .approve ? "批准" : "拒绝")"
    }
}
