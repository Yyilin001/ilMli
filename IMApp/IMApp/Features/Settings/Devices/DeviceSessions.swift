import IMClientKit
import IMCore
import Observation
import SwiftUI

/// 「登录设备」页面的状态容器。
///
/// 它持有设备会话分页状态、加载进度与用户反馈文案，
/// 所有网络调用都在 MainActor 上发起，并通过代次校验丢弃过期响应。
@MainActor
@Observable
final class DeviceSessionsStore {
    /// 页面级加载状态。
    enum State: Equatable {
        /// 正在读取第一页。
        case loading
        /// 已成功加载至少一页。
        case loaded
        /// 读取失败，且当前没有可展示的数据。
        case failed
    }

    private let manager: any ClientDeviceSessionManaging
    private let operations: RemoteDeviceRevocationService
    private var active = true
    private var appliedReceipts: Set<UUID> = []
    private var baseline: RemoteDeviceRevocationBaseline?
    private(set) var revocations: [RemoteDeviceRevocationRecord] = []
    private let makeUUID: @Sendable () -> UUID
    private(set) var state: State = .loading
    private(set) var sessions: [ClientDeviceSession] = []
    private(set) var feedback: String?
    private(set) var isMutating = false
    private(set) var canManageSessions = false
    private(set) var isLoadingMore = false
    private(set) var nextCursor: String?
    private var hasLoadedSnapshot = false
    private var refreshGeneration = 0
    private var loadMoreGeneration = 0
    private let pageSize = 50

    init(manager: any ClientDeviceSessionManaging, operations: RemoteDeviceRevocationService, makeUUID: @escaping @Sendable () -> UUID = { UUID() }) {
        self.manager = manager
        self.operations = operations
        self.makeUUID = makeUUID
    }

    /// 重新读取第一页设备会话。
    ///
    /// 会立即使更早的「加载更多」请求失效：即便其传输层已经在途且无法被取消，
    /// 代次校验也会阻止它写回结果。
    func refresh() async {
        guard active, !isMutating else { return }
        refreshGeneration &+= 1
        let generation = refreshGeneration
        baseline = nil
        canManageSessions = false
        // Invalidate an older page request immediately. Its cancellation may
        // not stop a transport that has already received a response.
        loadMoreGeneration &+= 1
        isLoadingMore = false
        state = hasLoadedSnapshot ? .loaded : .loading
        do {
            let page = try await manager.list(cursor: nil, pageSize: pageSize)
            try Task.checkCancellation()
            guard generation == refreshGeneration else { return }
            sessions = page.sessions
            hasLoadedSnapshot = true
            nextCursor = page.nextCursor
            state = .loaded
            feedback = nil
            do {
                let fresh = try await operations.readBaseline()
                try Task.checkCancellation()
                guard generation == refreshGeneration else { return }
                baseline = fresh; canManageSessions = true
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, generation == refreshGeneration else { return }
                if revokeAuthorityIfNeeded(error) { return }
                feedback = "设备列表可查看；请重新读取有效确认范围后再退出设备。"
            }
        } catch is CancellationError {
        } catch {
            guard generation == refreshGeneration else { return }
            if revokeAuthorityIfNeeded(error) { return }
            state = hasLoadedSnapshot ? .loaded : .failed
            feedback = "无法读取登录设备，请稍后重试。"
        }
    }

    /// 按游标继续读取下一页设备会话。
    ///
    /// 仅当状态为已加载、当前无在途加载且存在下一页游标时才会执行；
    /// 结果按设备标识去重后追加。
    func loadMore() async {
        guard active, let cursor = nextCursor, !isMutating, !isLoadingMore, state == .loaded else { return }
        let refreshGeneration = self.refreshGeneration
        loadMoreGeneration &+= 1
        let loadMoreGeneration = self.loadMoreGeneration
        isLoadingMore = true
        defer {
            if loadMoreGeneration == self.loadMoreGeneration {
                isLoadingMore = false
            }
        }
        do {
            let page = try await manager.list(cursor: cursor, pageSize: pageSize)
            try Task.checkCancellation()
            guard refreshGeneration == self.refreshGeneration,
                  loadMoreGeneration == self.loadMoreGeneration,
                  cursor == nextCursor
            else { return }
            var existing = Set(sessions.map(\.deviceID))
            sessions.append(contentsOf: page.sessions.filter {
                existing.insert($0.deviceID).inserted
            })
            nextCursor = page.nextCursor
        } catch is CancellationError {
        } catch {
            guard refreshGeneration == self.refreshGeneration,
                  loadMoreGeneration == self.loadMoreGeneration, cursor == nextCursor else { return }
            if revokeAuthorityIfNeeded(error) { return }
            feedback = "无法继续读取登录设备，请稍后重试。"
        }
    }

    func proposal(selection: RemoteDeviceRevocationCommand.Selection) -> RemoteDeviceRevocationCommand? {
        guard active, canManageSessions, !isMutating, let baseline else { return nil }
        let targets: [DeviceID]
        switch selection { case .device(let id): targets = [id]; case .allObservedOthers: targets = baseline.targetDeviceIDs }
        guard !targets.isEmpty, !revocations.contains(where: { $0.receipt == nil && !Set($0.command.targetDeviceIDs).isDisjoint(with: Set(targets)) }) else {
            feedback = "这些设备已有未确认操作，请先继续核对原操作。"; return nil
        }
        guard Date().timeIntervalSince1970 * 1_000 < Double(baseline.expiresAtMilliseconds) else {
            canManageSessions = false; feedback = "确认范围已过期，请刷新后重新确认。"; return nil
        }
        return try? RemoteDeviceRevocationCommand(operationID: makeUUID(), baseline: baseline, selection: selection, firstSubmissionDeadlineMilliseconds: baseline.expiresAtMilliseconds)
    }
    func confirm(_ command: RemoteDeviceRevocationCommand) async {
        guard active, canManageSessions, !isMutating else { return }
        isMutating = true; invalidateReadsForMutation(); defer { isMutating = false }
        do {
            try await operations.enqueue(command)
            try Task.checkCancellation()
            guard active else { return }
            baseline = nil; canManageSessions = false
            feedback = "退出请求已安全保存，正在核对结果。"
        } catch is CancellationError {
            return
        } catch RemoteDeviceRevocationJournalError.conflictingPending {
            guard active, !Task.isCancelled else { return }
            feedback = "已有未确认操作，请继续核对原操作。"
        } catch RemoteDeviceRevocationJournalError.confirmationExpired {
            guard active, !Task.isCancelled else { return }
            canManageSessions = false; feedback = "确认范围已过期，请刷新后重新确认。"
        } catch {
            guard active, !Task.isCancelled else { return }
            feedback = "无法安全保存退出请求，请解锁设备后重试。"
        }
    }
    func observeRevocations() async {
        do {
            for await records in try await operations.updates() {
                try Task.checkCancellation()
                guard active else { return }
                revocations = records
                let newlyResolved = records.filter { $0.receipt != nil && !appliedReceipts.contains($0.id) }
                if !newlyResolved.isEmpty {
                    invalidateReadsForMutation(); baseline = nil; canManageSessions = false
                    appliedReceipts.formUnion(newlyResolved.map(\.id))
                }
                let proofs = records.compactMap { record -> RemoteDeviceRevocationReceipt? in
                    guard let receipt = record.receipt, case .revoked = receipt.outcome else { return nil }; return receipt
                }
                // A later login using the same device identity is outside the original proof.
                sessions.removeAll { session in proofs.contains { proof in
                    proof.targetDeviceIDs.contains(session.deviceID) && session.createdAt.timeIntervalSince1970 * 1_000 <= Double(proof.resolvedAtMilliseconds)
                } }
            }
        } catch is CancellationError {} catch {
            guard active, !Task.isCancelled else { return }
            feedback = "安全记录暂不可读，请解锁后重新打开。"
        }
    }
    func resumeRevocation(_ id: UUID) async {
        guard active else { return }
        do {
            try await operations.resume(id)
            try Task.checkCancellation()
            guard active else { return }
            feedback = "正在核对原退出请求，不会扩展目标设备。"
        } catch is CancellationError {
            return
        } catch {
            guard active, !Task.isCancelled else { return }
            feedback = "无法读取安全记录，请解锁后重试。"
        }
    }
    func targetDescription(_ command: RemoteDeviceRevocationCommand) -> String {
        command.targetDeviceIDs.map { id in sessions.first(where: { $0.deviceID == id })?.deviceName ?? id.rawValue }.joined(separator: "\n")
    }

    func close() async {
        active = false
        feedback = nil
        isMutating = false
        invalidateReadsForMutation()
        baseline = nil
        canManageSessions = false
        sessions = []
        revocations = []
        nextCursor = nil
        hasLoadedSnapshot = false
        state = .failed
        await operations.close()
    }

    private func revokeAuthorityIfNeeded(_ error: Error) -> Bool {
        let sessionEnded = (error as? AuthSessionError) == .unauthenticated
            || (error as? AuthSessionError) == .sessionInvalidated
        guard sessionEnded || (error as? ClientDeviceSessionError) == .authorizationDenied
                || (error as? HTTPFailure)?.statusCode == 403 else { return false }
        refreshGeneration &+= 1
        loadMoreGeneration &+= 1
        canManageSessions = false
        baseline = nil
        sessions = []
        hasLoadedSnapshot = false
        nextCursor = nil
        isLoadingMore = false
        state = .failed
        feedback = "当前无法查看或管理登录设备，请重新读取后再操作。"
        return true
    }

    private func invalidateReadsForMutation() {
        refreshGeneration &+= 1
        loadMoreGeneration &+= 1
        isLoadingMore = false
        if hasLoadedSnapshot { state = .loaded }
    }


}

/// 「登录设备」页面视图。
///
/// 展示当前设备与其他登录设备，并提供单设备退出与全部退出入口。
struct DeviceSessionsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var deviceSessionsPath = NavigationPath()

    @Bindable var store: DeviceSessionsStore
    var exitConfirmation: DeviceRevocationPresentation = .hidden
    var retryExitConfirmation: (@MainActor () async -> Void)? = nil
    @State private var pendingCommand: RemoteDeviceRevocationCommand?
    @State private var actionTask: Task<Void, Never>?
    @State private var isRefreshingManually = false

    private var otherSessions: [ClientDeviceSession] {
        store.sessions.filter { !$0.isCurrentDevice }
    }

    private var shouldShowFullCanvasState: Bool {
        exitConfirmation == .hidden
            && store.revocations.isEmpty
            && store.sessions.isEmpty
            && (store.state == .loading || store.state == .failed)
    }

    var body: some View {
        Group {
            if shouldShowFullCanvasState {
                fullCanvasStateView
            } else {
                groupedContentView
            }
        }
        .groupedPageSurface()
        .navigationTitle("登录设备")
        .platformInlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .platformTopBarTrailing) {
                Button {
                    triggerRefresh()
                } label: {
                    if isRefreshingManually {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(store.isMutating || isRefreshingManually)
                .accessibilityLabel("刷新登录设备")
                .accessibilityIdentifier("im.device-sessions.refresh")
            }
        }
        .task { await store.refresh() }
        .task { await store.observeRevocations() }
        .sheet(isPresented: Binding(get: { pendingCommand != nil }, set: { if !$0 { pendingCommand = nil } })) {
            if let command = pendingCommand {
                revocationConfirmationSheet(for: command)
            }
        }
        .onDisappear { actionTask?.cancel() }
    }

    @ViewBuilder
    private var fullCanvasStateView: some View {
        if store.state == .loading {
            VStack(spacing: 12) {
                ProgressView()
                Text("正在读取登录设备…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label("无法读取登录设备", systemImage: "laptopcomputer.and.iphone")
            } description: {
                Text(store.feedback ?? "请检查网络后重试。")
            } actions: {
                Button("重新加载") {
                    triggerRefresh()
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .disabled(store.isMutating)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                if let feedback = store.feedback {
                    announceAccessibilityAnnouncement(feedback)
                }
            }
        }
    }

    private var groupedContentView: some View {
        PlatformGroupedList {
            if exitConfirmation != .hidden, let retryExitConfirmation {
                Section {
                    DeviceRevocationStatusView(
                        state: exitConfirmation,
                        isEmbeddedInCard: true,
                        retry: retryExitConfirmation
                    )
                } header: {
                    Text("此前的设备退出")
                } footer: {
                    Text("此前会话的退出确认与当前登录状态相互独立。")
                }
            }

            if let feedback = store.feedback {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                            .padding(.top, 1)
                            .accessibilityHidden(true)
                        Text(feedback)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .onAppear { announceAccessibilityAnnouncement(feedback) }
                }
            }

            switch store.state {
            case .loading where store.sessions.isEmpty:
                Section {
                    HStack(spacing: 10) {
                        Spacer()
                        ProgressView()
                            .controlSize(.small)
                        Text("正在读取设备…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
            case .failed where store.sessions.isEmpty:
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "laptopcomputer.and.iphone")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text("无法读取登录设备")
                            .font(.subheadline.weight(.semibold))
                        Button("重新加载") {
                            triggerRefresh()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            default:
                currentDeviceSection
                otherDevicesSection
                if !otherSessions.isEmpty {
                    revokeAllSection
                }
            }

            if !store.revocations.isEmpty {
                revocationsSection
            }
        }
        #if os(iOS)
        .refreshable {
            await store.refresh()
        }
        #endif
    }

    private func triggerRefresh() {
        actionTask?.cancel()
        actionTask = Task {
            isRefreshingManually = true
            defer { isRefreshingManually = false }
            await store.refresh()
        }
    }

    private var currentDeviceSection: some View {
        Section {
            if let session = store.sessions.first(where: \.isCurrentDevice) {
                sessionRow(session)
            } else if store.state == .loaded {
                HStack(spacing: 10) {
                    Image(systemName: "questionmark.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("当前设备信息暂不可用")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("当前设备")
        }
    }

    private var otherDevicesSection: some View {
        let others = otherSessions
        return Section {
            if others.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.body)
                        .foregroundStyle(.green)
                        .frame(width: 34, height: 34)
                        .background(
                            Color.green.opacity(colorScheme == .dark ? 0.18 : 0.10),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("没有其他登录设备")
                            .font(.subheadline.weight(.medium))
                        Text("当前仅本机处于登录状态")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            } else {
                ForEach(others) { session in
                    HStack(spacing: 12) {
                        sessionRow(session)
                        Button(role: .destructive) {
                            pendingCommand = store.proposal(selection: .device(session.deviceID))
                        } label: {
                            Text("退出")
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(DeviceRevokePillButtonStyle())
                        .disabled(store.isMutating || !store.canManageSessions)
                        .accessibilityLabel("退出此设备")
                        .accessibilityIdentifier("im.device-sessions.revoke.\(session.deviceID.rawValue)")
                    }
                }
                if store.nextCursor != nil {
                    Button {
                        actionTask?.cancel()
                        actionTask = Task { await store.loadMore() }
                    } label: {
                        HStack(spacing: 8) {
                            Spacer()
                            if store.isLoadingMore {
                                ProgressView()
                                    .controlSize(.small)
                                Text("正在加载更多…")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("加载更多设备")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.blue)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(PlatformListRowButtonStyle())
                    .disabled(store.isLoadingMore || store.isMutating)
                    .accessibilityIdentifier("im.device-sessions.load-more")
                }
            }
        } header: {
            Text(others.isEmpty ? "其他登录设备" : "其他登录设备（\(others.count)）")
        }
    }

    private var revokeAllSection: some View {
        Section {
            Button(role: .destructive) {
                pendingCommand = store.proposal(selection: .allObservedOthers)
            } label: {
                Text("退出其他所有设备")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 24)
            }
            .buttonStyle(PlatformDestructiveRowButtonStyle())
            .disabled(store.isMutating || !store.canManageSessions)
            .accessibilityIdentifier("im.device-sessions.revoke-others")
        } footer: {
            Text("将退出除当前设备外的所有已观察登录设备，操作前会再次核对目标范围。")
        }
    }

    private var revocationsSection: some View {
        Section("退出请求记录") {
            ForEach(store.revocations) { record in
                revocationRow(record)
            }
        }
    }

    private func revocationRow(_ record: RemoteDeviceRevocationRecord) -> some View {
        HStack(spacing: 12) {
            revocationStatusIcon(for: record)
            VStack(alignment: .leading, spacing: 3) {
                Text("退出 \(record.command.targetDeviceIDs.count) 台设备")
                    .font(.subheadline.weight(.medium))
                Text(revocationStatusText(for: record))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if record.receipt == nil, record.needsAttention {
                Button("继续核对") {
                    actionTask = Task { await store.resumeRevocation(record.id) }
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func revocationStatusIcon(for record: RemoteDeviceRevocationRecord) -> some View {
        if let receipt = record.receipt {
            switch receipt.outcome {
            case .revoked:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .closed:
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.secondary)
            case .rejected:
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
            }
        } else if record.needsAttention {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        } else {
            ProgressView()
                .controlSize(.small)
                .frame(width: 18, height: 18)
        }
    }

    private func revocationStatusText(for record: RemoteDeviceRevocationRecord) -> String {
        if let receipt = record.receipt {
            switch receipt.outcome {
            case .revoked: return "已确认退出"
            case .closed: return "已关闭，未执行"
            case .rejected: return "原请求已被拒绝，请刷新后重新确认"
            }
        }
        return record.needsAttention ? "核对已暂停，结果仍未知" : "正在核对原请求…"
    }

    private func revocationConfirmationSheet(for command: RemoteDeviceRevocationCommand) -> some View {
        NavigationStack(path: $deviceSessionsPath) {
            PlatformGroupedList {
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "exclamationmark.shield.fill")
                            .font(.title3)
                            .foregroundStyle(.red)
                            .padding(.top, 1)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("确认退出 \(command.targetDeviceIDs.count) 台设备")
                                .font(.subheadline.weight(.semibold))
                            Text("仅退出下方列出的已观察设备；此后新登录的设备不会被加入本次请求。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section("目标设备") {
                    ForEach(command.targetDeviceIDs, id: \.self) { id in
                        let matched = store.sessions.first(where: { $0.deviceID == id })
                        HStack(spacing: 10) {
                            deviceIconTile(
                                symbol: matched.map(deviceSymbol(for:)) ?? "desktopcomputer",
                                tint: VisualStyle.AccountIcon.devices
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(matched?.deviceName ?? "未知设备")
                                    .font(.subheadline.weight(.medium))
                                Text(id.rawValue)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section {
                    Button("确认退出列出的设备", role: .destructive) {
                        pendingCommand = nil
                        actionTask = Task { await store.confirm(command) }
                    }
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .buttonStyle(PlatformDestructiveRowButtonStyle())
                }
            }
            .groupedPageSurface()
            .platformSheetHeader("确认退出范围") {
                Button("取消") { pendingCommand = nil }
            } trailing: {
                EmptyView()
            }
        }
        .platformSheetSize(.compact)
    }

    private func sessionRow(_ session: ClientDeviceSession) -> some View {
        HStack(spacing: 12) {
            deviceIconTile(
                symbol: deviceSymbol(for: session),
                tint: session.isCurrentDevice ? .green : VisualStyle.AccountIcon.devices
            )
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(session.deviceName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if session.isCurrentDevice {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 6, height: 6)
                            Text("此设备")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Color.green.opacity(colorScheme == .dark ? 0.20 : 0.12),
                            in: Capsule()
                        )
                    }
                }
                HStack(spacing: 5) {
                    Text(session.platform)
                    Text("·")
                    Text("最近活跃 \(session.lastActiveAt, style: .relative)")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("im.device-sessions.row.\(session.deviceID.rawValue)")
    }

    private func deviceIconTile(symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.body.weight(.medium))
            .foregroundStyle(tint)
            .frame(width: 36, height: 36)
            .background(
                tint.opacity(colorScheme == .dark ? 0.18 : 0.11),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .accessibilityHidden(true)
    }

    private func deviceSymbol(for session: ClientDeviceSession) -> String {
        let combined = "\(session.platform) \(session.deviceName)".lowercased()
        if combined.contains("ipad") { return "ipad" }
        if combined.contains("iphone") || combined.contains("ios") { return "iphone" }
        if combined.contains("imac") || combined.contains("studio") || combined.contains("mini") { return "desktopcomputer" }
        if combined.contains("mac") { return "laptopcomputer" }
        if combined.contains("watch") { return "applewatch" }
        if combined.contains("vision") { return "visionpro" }
        return "laptopcomputer.and.iphone"
    }
}

private struct DeviceRevokePillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        let baseOpacity = colorScheme == .dark ? 0.22 : 0.11
        let hoverOpacity = colorScheme == .dark ? 0.30 : 0.18
        configuration.label
            .foregroundStyle(isEnabled ? Color.red : Color.secondary)
            .background(
                (isEnabled ? Color.red : Color.secondary)
                    .opacity(isHovering && isEnabled ? hoverOpacity : baseOpacity),
                in: Capsule()
            )
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.72 : (isEnabled ? 1 : 0.55))
            .onHover { isHovering = $0 }
    }
}
