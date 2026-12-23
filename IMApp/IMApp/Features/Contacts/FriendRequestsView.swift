import Foundation
import IMClientKit
import IMCore
import Observation
import SwiftUI

struct FriendRequestsView: View {
    @Bindable var store: ContactsStore
    @Environment(\.userInteractionContext) private var userContext
    @Environment(\.colorScheme) private var colorScheme
    @State private var actionTask: Task<Void, Never>?
    @State private var profilePageID = UUID()
    @State private var userProfile: UserProfileTarget?

    private var hasAnyRequests: Bool {
        !store.incomingRequests.isEmpty || !store.outgoingRequests.isEmpty
    }

    var body: some View {
        Group {
            if !hasAnyRequests && store.feedback == nil {
                emptyStateView
            } else {
                List {
                    if let feedback = store.feedback {
                        feedbackBanner(feedback)
                            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 4, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }

                    if !store.incomingRequests.isEmpty {
                        Section {
                            ForEach(store.incomingRequests) { item in
                                incomingRequestCard(item)
                                    .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .modifier(ListViewportRow(
                                        viewport: store.requestsViewport,
                                        itemID: item.id,
                                        coordinateSpace: "im.contacts.requests.viewport"
                                    ))
                            }
                        } header: {
                            sectionHeader(
                                title: "收到的申请",
                                count: store.incomingRequests.count,
                                tint: .orange
                            )
                        }
                    }

                    if !store.outgoingRequests.isEmpty {
                        Section {
                            ForEach(store.outgoingRequests) { item in
                                outgoingRequestCard(item)
                                    .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .modifier(ListViewportRow(
                                        viewport: store.requestsViewport,
                                        itemID: item.id,
                                        coordinateSpace: "im.contacts.requests.viewport"
                                    ))
                            }
                        } header: {
                            sectionHeader(
                                title: "已发出的申请",
                                count: store.outgoingRequests.count,
                                tint: VisualStyle.AccountIcon.devices
                            )
                        }
                    }
                }
                .modifier(ListViewportContainer(
                    viewport: store.requestsViewport,
                    coordinateSpace: "im.contacts.requests.viewport"
                ))
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(PlatformSystemColors.systemGroupedBackground)
            }
        }
        .background(PlatformSystemColors.systemGroupedBackground.ignoresSafeArea())
        .navigationTitle("新的朋友")
        .platformInlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .platformTopBarTrailing) {
                addFriendToolbarButton
            }
        }
        .authorPresentationPage(context: .list(profilePageID))
        .userProfileSheet(item: $userProfile)
        .onAppear { store.clearPendingFeedback() }
        .onDisappear { actionTask?.cancel() }
    }

    // MARK: - Toolbar & Empty State

    @ViewBuilder
    private var addFriendToolbarButton: some View {
        if let navigation = userContext?.navigation {
            Button {
                navigation.pushDetail(ContactsRoute.addFriend)
            } label: {
                Label("添加好友", systemImage: "person.badge.plus")
            }
        } else {
            NavigationLink(value: ContactsRoute.addFriend) {
                Label("添加好友", systemImage: "person.badge.plus")
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 72, height: 72)
                .background(
                    Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.11),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("暂无好友申请")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("收到和发出的好友申请都会显示在这里。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Group {
                if let navigation = userContext?.navigation {
                    Button {
                        navigation.pushDetail(ContactsRoute.addFriend)
                    } label: {
                        Label("添加好友", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else {
                    NavigationLink(value: ContactsRoute.addFriend) {
                        Label("添加好友", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            .frame(maxWidth: 220)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Section Header & Feedback

    private func sectionHeader(title: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.12), in: Capsule())
            Spacer(minLength: 0)
        }
        .textCase(nil)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private func feedbackBanner(_ message: String) -> some View {
        let isProcessing = message.contains("正在")
        let tint: Color = isProcessing ? VisualStyle.AccountIcon.devices : .orange
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 10) {
            if isProcessing {
                ProgressView()
                    .controlSize(.small)
                    .tint(tint)
            } else {
                Image(systemName: "info.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
            }
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(tint.opacity(colorScheme == .dark ? 0.16 : 0.08), in: shape)
        .overlay {
            shape
                .strokeBorder(tint.opacity(colorScheme == .dark ? 0.28 : 0.18), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Request Cards

    private func incomingRequestCard(_ item: ContactListItem) -> some View {
        let updating = store.isUpdating(item)
        let cardShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return VStack(alignment: .leading, spacing: 14) {
            requestProfileHeader(item: item, subtitleBadge: "请求添加你为好友")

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
                                .font(.caption.weight(.bold))
                        }
                        Text("接受")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(
                        updating ? Color.secondary.opacity(0.32) : VisualStyle.outgoing,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(updating)
                .accessibilityIdentifier("im.contacts.request.accept.\(item.id)")

                Button(role: .destructive) {
                    run { await store.reject(item) }
                } label: {
                    HStack(spacing: 6) {
                        if updating {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.red)
                        }
                        Text("拒绝")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(
                        Color.red.opacity(colorScheme == .dark ? 0.15 : 0.08),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(updating)
                .accessibilityIdentifier("im.contacts.request.reject.\(item.id)")
            }
        }
        .padding(14)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private func outgoingRequestCard(_ item: ContactListItem) -> some View {
        let updating = store.isUpdating(item)
        let cardShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return VStack(alignment: .leading, spacing: 12) {
            requestProfileHeader(item: item, subtitleBadge: nil)

            Divider()
                .overlay(VisualStyle.separator)

            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: "clock")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    Text("等待对方验证")
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(PlatformSystemColors.secondarySystemBackground, in: Capsule())

                Spacer(minLength: 8)

                Button(role: .destructive) {
                    run { await store.remove(item) }
                } label: {
                    HStack(spacing: 5) {
                        if updating {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.orange)
                        }
                        Text("撤销申请")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 34)
                    .background(
                        Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.10),
                        in: Capsule()
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(updating)
                .accessibilityIdentifier("im.contacts.request.cancel.\(item.id)")
            }
        }
        .padding(14)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private func requestProfileHeader(item: ContactListItem, subtitleBadge: String?) -> some View {
        let key = ProfileViewLookupKey(userID: item.userID, context: .relationship)
        return Button {
            userProfile = .init(key: key)
        } label: {
            ProfilePresentationView(key: key, size: 48) { profile in
                HStack(spacing: 12) {
                    ProfileAvatar(user: profile, size: 48)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(profile.name ?? item.displayName)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            Text(relativeTimeText(for: item.updatedAt))
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }

                        if let handle = profile.identity?.handle.description ?? item.handle {
                            Text(verbatim: handle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        if let subtitleBadge {
                            Text(subtitleBadge)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }

    private func relativeTimeText(for date: Date) -> String {
        let elapsed = Date().timeIntervalSince(date)
        if elapsed < 60 {
            return "刚刚"
        } else if elapsed < 3600 {
            return "\(Int(elapsed / 60)) 分钟前"
        } else if Calendar.current.isDateInToday(date) {
            return date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        } else if Calendar.current.isDateInYesterday(date) {
            return "昨天"
        } else {
            return date.formatted(.dateTime.month().day())
        }
    }

    private func run(_ operation: @escaping @MainActor @Sendable () async -> Void) {
        actionTask?.cancel()
        actionTask = Task { await operation() }
    }
}
