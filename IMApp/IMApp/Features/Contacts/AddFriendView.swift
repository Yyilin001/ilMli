import Foundation
import IMClientKit
import IMCore
import Observation
import SwiftUI

struct AddFriendView: View {
    @Bindable var store: ContactsStore
    var myHandle: String? = nil
    var onOpenScanner: (() -> Void)? = nil
    var onOpenMyQRCode: (() -> Void)? = nil

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.userInteractionContext) private var userContext
    @FocusState private var isSearchFocused: Bool

    @State private var actionTask: Task<Void, Never>?
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var didCopyHandle = false
    @State private var isSubmittingRequest = false
    @State private var profilePageID = UUID()
    @State private var userProfile: UserProfileTarget?

    private var trimmedHandle: String {
        store.addFriendHandle.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSearch: Bool {
        !trimmedHandle.isEmpty && store.addFriendState != .resolving
    }

    private var showsSplitRootBackButton: Bool {
        guard let navigation = userContext?.navigation else { return false }
        return navigation.layoutMode == .split
            && navigation.contactsSelection == .addFriend
            && navigation.contactsDetailPath.isEmpty
    }
    private var formattedMyHandle: String? {
        guard let raw = myHandle?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return raw.hasPrefix("@") ? raw : "@\(raw)"
    }

    private func search() {
        guard canSearch else { return }
        isSearchFocused = false
        run { await store.resolveAddFriend() }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                searchHeroCard

                if let feedback = store.feedback {
                    feedbackBanner(feedback)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if store.addFriendState == .resolving {
                    resolvingCard
                        .transition(.opacity)
                } else if scenePhase == .active, let snapshot = store.resolvedAddFriend {
                    resolvedUserCard(snapshot: snapshot)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                if let handle = formattedMyHandle {
                    myHandleCard(handle: handle)
                }

                if let onOpenScanner {
                    scanQRCard(action: onOpenScanner)
                }

                if store.incomingRequestCount > 0 {
                    incomingRequestsBanner
                }

                if store.resolvedAddFriend == nil && store.addFriendState != .resolving {
                    discoveryTipsCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .animation(.snappy(duration: 0.24), value: store.addFriendState)
            .animation(.snappy(duration: 0.22), value: store.feedback)
        }
        .background(PlatformSystemColors.systemGroupedBackground.ignoresSafeArea())
        .platformScrollDismissesKeyboardImmediately()
        .navigationTitle("添加好友")
        .platformInlineNavigationTitle()
        .toolbar {
            if showsSplitRootBackButton, let navigation = userContext?.navigation {
                #if os(macOS)
                ToolbarItem(placement: .navigation) {
                    Button {
                        navigation.popOrClearContactsDetail()
                    } label: {
                        Label("返回", systemImage: "chevron.backward")
                    }
                    .help("返回")
                }
                #else
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        navigation.popOrClearContactsDetail()
                    } label: {
                        Label("返回", systemImage: "chevron.backward")
                    }
                }
                #endif
            }
        }
        .authorPresentationPage(context: .list(profilePageID))
        .userProfileSheet(item: $userProfile)
        .task(id: store.addFriendExpiration) {
            guard let deadline = store.addFriendExpiration else { return }
            do { try await ContinuousClock().sleep(until: deadline) } catch { return }
            store.expireAddFriendResolution()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                actionTask?.cancel()
                store.invalidateAddFriendResolution()
            }
        }
        .onDisappear {
            actionTask?.cancel()
            copyFeedbackTask?.cancel()
            store.resetAddFriend()
        }
    }

    // MARK: - Search Card

    private var searchHeroCard: some View {
        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let fieldShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.badge.plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        VisualStyle.AccountIcon.privacy.gradient,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("通过公开账号查找")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("输入对方的完整公开 ID（例如 @alice）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "at")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSearchFocused ? VisualStyle.accent : .secondary)
                        .frame(width: 18)
                        .accessibilityHidden(true)

                    TextField("搜索公开账号", text: $store.addFriendHandle)
                        .textFieldStyle(.plain)
                        .platformAutocapitalizationDisabled()
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($isSearchFocused)
                        .onSubmit(search)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !store.addFriendHandle.isEmpty {
                        Button {
                            store.addFriendHandle = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.tertiary)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清除输入")
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, store.addFriendHandle.isEmpty ? 12 : 6)
                .frame(minHeight: 46)
                .background(
                    colorScheme == .dark
                        ? Color.white.opacity(isSearchFocused ? 0.10 : 0.06)
                        : (isSearchFocused ? Color.white : PlatformSystemColors.secondarySystemBackground),
                    in: fieldShape
                )
                .overlay {
                    fieldShape
                        .strokeBorder(
                            isSearchFocused
                                ? VisualStyle.accent.opacity(colorScheme == .dark ? 0.55 : 0.45)
                                : VisualStyle.separator,
                            lineWidth: isSearchFocused ? 1.25 : 0.5
                        )
                        .allowsHitTesting(false)
                }

                Button(action: search) {
                    Group {
                        if store.addFriendState == .resolving {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Text("查找")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .foregroundStyle(canSearch ? Color.white : Color.secondary)
                    .frame(minWidth: 64, minHeight: 46)
                    .padding(.horizontal, 6)
                    .background(
                        canSearch ? VisualStyle.outgoing : PlatformSystemColors.secondarySystemBackground,
                        in: fieldShape
                    )
                    .overlay {
                        if !canSearch {
                            fieldShape
                                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                                .allowsHitTesting(false)
                        }
                    }
                    .contentShape(fieldShape)
                }
                .buttonStyle(.plain)
                .disabled(!canSearch)
                .accessibilityIdentifier("im.contacts.add.resolve")
            }
        }
        .padding(18)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.04), radius: 12, y: 4)
    }

    // MARK: - Feedback & Loading

    private func feedbackBanner(_ message: String) -> some View {
        let isError = store.addFriendState == .failed
            || message.contains("无法")
            || message.contains("失败")
            || message.contains("无效")
            || message.contains("不能")
            || message.contains("过期")
        let isProcessing = message.contains("正在")
        let tint: Color = isError ? .red : (isProcessing ? VisualStyle.AccountIcon.devices : .orange)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        return HStack(spacing: 10) {
            if isProcessing {
                ProgressView()
                    .controlSize(.small)
                    .tint(tint)
            } else {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
            }
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(isError ? tint : .primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(tint.opacity(colorScheme == .dark ? 0.16 : 0.08), in: shape)
        .overlay {
            shape
                .strokeBorder(tint.opacity(colorScheme == .dark ? 0.28 : 0.18), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
    }

    private var resolvingCard: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return HStack(spacing: 12) {
            ProgressView()
                .controlSize(.regular)
            VStack(alignment: .leading, spacing: 2) {
                Text("正在查找公开账号…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text(trimmedHandle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Resolved User Card

    @ViewBuilder
    private func resolvedUserCard(snapshot: PublicIdentityLookupSnapshot) -> some View {
        let existingItem = store.item(userID: snapshot.identity.userID.rawValue)
        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                if let existingItem {
                    let key = ProfileViewLookupKey(userID: existingItem.userID, context: .relationship)
                    ProfilePresentationView(key: key, size: 58) { profile in
                        ProfileAvatar(user: profile, size: 58)
                    }
                } else {
                    AvatarPlaceholder(title: snapshot.identity.displayName, size: 58)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(snapshot.identity.displayName)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let existingItem {
                            relationshipBadge(existingItem.relationship)
                        }
                    }

                    Text(verbatim: snapshot.identity.handle.description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            Divider()
                .overlay(VisualStyle.separator)

            if let item = existingItem {
                existingRelationshipActions(for: item)
            } else {
                VStack(spacing: 10) {
                    Button {
                        isSubmittingRequest = true
                        run {
                            await store.sendFriendRequest()
                            isSubmittingRequest = false
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isSubmittingRequest {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                                Text("正在发送…")
                            } else {
                                Image(systemName: "person.badge.plus")
                                    .font(.subheadline.weight(.semibold))
                                Text("发送好友申请")
                            }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isSubmittingRequest)
                    .accessibilityIdentifier("im.contacts.add.submit")

                    Text("发送申请后，需等待对方确认通过。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .padding(18)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.24 : 0.05), radius: 14, y: 6)
    }

    private func relationshipBadge(_ relationship: ContactListItem.Relationship) -> some View {
        let (label, tint): (String, Color) = switch relationship {
        case .friend: ("已是好友", VisualStyle.AccountIcon.security)
        case .incomingRequest: ("待你处理", .orange)
        case .outgoingRequest: ("已发送", VisualStyle.AccountIcon.devices)
        }
        return Text(label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.12), in: Capsule())
    }

    @ViewBuilder
    private func existingRelationshipActions(for item: ContactListItem) -> some View {
        let updating = store.isUpdating(item)
        switch item.relationship {
        case .friend:
            Button {
                openProfile(for: item)
            } label: {
                Label("查看资料", systemImage: "person.text.rectangle")
            }
            .buttonStyle(PrimaryButtonStyle())

        case .incomingRequest:
            HStack(spacing: 10) {
                Button {
                    run { await store.accept(item) }
                } label: {
                    HStack(spacing: 6) {
                        if updating {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.semibold))
                        }
                        Text("接受好友申请")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(updating)

                Button(role: .destructive) {
                    run { await store.reject(item) }
                } label: {
                    Text("拒绝")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.red)
                        .frame(minWidth: 76, minHeight: 50)
                        .background(
                            Color.red.opacity(colorScheme == .dark ? 0.16 : 0.09),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(updating)
            }

        case .outgoingRequest:
            HStack(spacing: 10) {
                Button {
                    openProfile(for: item)
                } label: {
                    Text("查看资料")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            PlatformSystemColors.secondarySystemBackground,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    run { await store.remove(item) }
                } label: {
                    HStack(spacing: 6) {
                        if updating {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.orange)
                        }
                        Text("撤销好友申请")
                    }
                    .font(.body.weight(.medium))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.10),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(updating)
            }
        }
    }

    // MARK: - Auxiliary Cards

    private func myHandleCard(handle: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(spacing: 12) {
            Image(systemName: "person.crop.rectangle")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(VisualStyle.AccountIcon.devices)
                .frame(width: 34, height: 34)
                .background(
                    VisualStyle.AccountIcon.devices.opacity(colorScheme == .dark ? 0.16 : 0.11),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("我的公开账号")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(verbatim: handle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                if let onOpenMyQRCode {
                    Button(action: onOpenMyQRCode) {
                        HStack(spacing: 5) {
                            Image(systemName: "qrcode")
                                .font(.caption.weight(.semibold))
                            Text("二维码")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 11)
                        .frame(minHeight: 34)
                        .background(PlatformSystemColors.secondarySystemBackground, in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看我的名片二维码")
                    .accessibilityIdentifier("im.contacts.add.my-qr")
                }

                Button {
                    PlatformClipboard.copy(handle)
                    withAnimation(.snappy(duration: 0.2)) {
                        didCopyHandle = true
                    }
                    copyFeedbackTask?.cancel()
                    copyFeedbackTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.8))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeOut(duration: 0.2)) {
                            didCopyHandle = false
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: didCopyHandle ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .contentTransition(.symbolEffect(.replace))
                        Text(didCopyHandle ? "已复制" : "复制")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(didCopyHandle ? VisualStyle.AccountIcon.security : .primary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .background(
                        didCopyHandle
                            ? VisualStyle.AccountIcon.security.opacity(colorScheme == .dark ? 0.18 : 0.12)
                            : PlatformSystemColors.secondarySystemBackground,
                        in: Capsule()
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(didCopyHandle ? "已复制我的公开账号" : "复制我的公开账号")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private func scanQRCard(action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(
                        VisualStyle.AccountIcon.privacy.gradient,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("扫一扫")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("扫描好友名片或群邀请二维码，支持相册识图")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(VisualStyle.surface, in: shape)
            .overlay {
                shape
                    .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("im.contacts.add.scan")
    }

    private var incomingRequestsBanner: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            if let navigation = userContext?.navigation {
                navigation.pushDetail(ContactsRoute.requests)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "bell.badge.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 34, height: 34)
                    .background(
                        Color.orange.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("有 \(store.incomingRequestCount) 条待处理的好友申请")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("前往「新的朋友」查看并处理")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(VisualStyle.surface, in: shape)
            .overlay {
                shape
                    .strokeBorder(Color.orange.opacity(colorScheme == .dark ? 0.28 : 0.22), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private var discoveryTipsCard: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            tipRow(
                symbol: "magnifyingglass",
                tint: VisualStyle.AccountIcon.devices,
                title: "精确匹配公开 ID",
                detail: "支持带或不带 @ 前缀输入，不区分大小写。"
            )
            Divider()
                .overlay(VisualStyle.separator)
                .padding(.leading, 38)
            tipRow(
                symbol: "lock.shield",
                tint: VisualStyle.AccountIcon.security,
                title: "隐私保护边界",
                detail: "仅当对方开启「允许被添加好友」时，才可被查找到并接收申请。"
            )
        }
        .padding(16)
        .background(VisualStyle.surface.opacity(colorScheme == .dark ? 0.75 : 0.85), in: shape)
        .overlay {
            shape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private func tipRow(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(
                    tint.opacity(colorScheme == .dark ? 0.16 : 0.11),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Helpers

    private func openProfile(for item: ContactListItem) {
        if let navigation = userContext?.navigation {
            navigation.pushDetail(ContactsRoute.contact(item.userID))
        } else {
            userProfile = .init(key: .init(userID: item.userID, context: .relationship))
        }
    }

    private func run(_ operation: @escaping @MainActor @Sendable () async -> Void) {
        actionTask?.cancel()
        actionTask = Task { await operation() }
    }
}
