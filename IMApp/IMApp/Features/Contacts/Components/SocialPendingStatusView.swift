import Foundation
import IMClientKit
import IMCore
import SwiftUI

struct SocialPendingStatusView: View {
    let pending: [SocialOperationPending]
    let resume: @MainActor (UUID) async -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var activeItems: [SocialOperationPending] {
        pending.filter { $0.work.execution != .committed }
    }

    var body: some View {
        if !activeItems.isEmpty {
            let cardShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(activeItems, id: \.work.id) { item in
                        let needsAttention = item.work.scheduling == .needsAttention
                        let isWarning = needsAttention
                            || item.work.execution == .conflicted
                            || item.work.execution == .rejected
                            || item.work.execution == .closed
                            || item.work.execution == .expiredUnsubmitted

                        HStack(spacing: 10) {
                            if isWarning {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(.orange)
                                    .accessibilityHidden(true)
                            } else {
                                ProgressView()
                                    .controlSize(.small)
                            }

                            Text(message(item))
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 8)

                            if needsAttention {
                                Button("重试") {
                                    Task { await resume(item.work.id) }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 30)
                                .background(VisualStyle.outgoing, in: Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(VisualStyle.surface, in: cardShape)
                        .overlay {
                            cardShape
                                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                                .allowsHitTesting(false)
                        }
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.06), radius: 8, y: 2)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            .frame(maxHeight: 180)
        }
    }

    private func message(_ item: SocialOperationPending) -> String {
        switch item.work.execution {
        case .conflicted:
            return "联系人状态已变化，请刷新后重新确认操作。"
        case .closed, .expiredUnsubmitted:
            return "原操作已结束，新的操作需要重新确认。"
        case .rejected:
            return "原联系人操作未获准。"
        default:
            return item.work.scheduling == .needsAttention
                ? "暂时无法确认结果，请重试。"
                : "联系人操作处理中…"
        }
    }
}

struct SocialConfirmationProposal {
    let snapshot: SocialOperationSnapshot
    let action: SocialOperationAction
    var proposalID: UUID? = nil
    let expiresAt = ContinuousClock.now.advanced(by: .seconds(30))

    var description: String {
        switch action {
        case .relationship(let action):
            switch action {
            case .request: return "向此用户发送好友申请？"
            case .accept: return "接受此用户的好友申请？"
            case .reject: return "拒绝此用户的好友申请？"
            case .remove: return "删除好友或撤销此申请？"
            }
        case .userBlock(let action):
            return action == .block
                ? "屏蔽后，你们将无法发送新的私聊消息，已有好友关系也会解除。"
                : "解除屏蔽后，将恢复正常的私聊权限判断。"
        }
    }
}

struct AccountPreferencePendingView: View {
    let pending: [AccountPreferencePending]
    let resume: @MainActor (UUID) async -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var activeItems: [AccountPreferencePending] {
        pending.filter { $0.work.execution != .committed }
    }

    var body: some View {
        if !activeItems.isEmpty {
            let cardShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(activeItems, id: \.work.id) { item in
                        let needsAttention = item.work.scheduling == .needsAttention
                        HStack(spacing: 10) {
                            if needsAttention {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(.orange)
                                    .accessibilityHidden(true)
                            } else {
                                ProgressView()
                                    .controlSize(.small)
                            }

                            Text(message(item))
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 8)

                            if needsAttention {
                                Button("重试") {
                                    Task { await resume(item.work.id) }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 30)
                                .background(VisualStyle.outgoing, in: Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(VisualStyle.surface, in: cardShape)
                        .overlay {
                            cardShape
                                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                                .allowsHitTesting(false)
                        }
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.06), radius: 8, y: 2)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            .frame(maxHeight: 180)
        }
    }

    private func message(_ item: AccountPreferencePending) -> String {
        switch item.work.execution {
        case .conflicted:
            return "设置版本已变化，请刷新后重新确认。"
        case .closed, .expiredUnsubmitted:
            return "原设置操作已结束，新的设置需要重新确认。"
        case .rejected:
            return "原设置操作未获准。"
        default:
            return item.work.scheduling == .needsAttention
                ? "原设置结果尚未确认，同步已暂停。"
                : "设置正在同步…"
        }
    }
}

private extension Optional where Wrapped == Bool {
    var preferenceDescription: String {
        switch self {
        case .some(true): "允许"
        case .some(false): "不允许"
        case .none: "保留当前设置"
        }
    }
}

extension AccountPreferencePatch {
    var confirmationDescription: String {
        switch self {
        case .strangerMessage(let value):
            return value == .allow ? "允许陌生人消息" : "不允许陌生人消息"
        case .userAdd(let value):
            return value == .allow ? "允许被添加好友" : "不允许被添加好友"
        case .readReceipt(let direct, let group):
            return "私聊已读：\(direct.preferenceDescription)；群聊已读：\(group.preferenceDescription)"
        case .liveActivity(let online, let typing):
            return "在线状态：\(online.preferenceDescription)；输入状态：\(typing.preferenceDescription)"
        }
    }
}

struct SocialProposalList: View {
    let proposals: [SocialOperationProposal]
    let prepare: @MainActor (SocialOperationProposal) async -> Void
    let discard: @MainActor (UUID) async -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if !proposals.isEmpty {
            let cardShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(proposals, id: \.id) { proposal in
                        HStack(spacing: 10) {
                            Image(systemName: "person.badge.clock.fill")
                                .font(.subheadline)
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)

                            Text("有一项联系人操作需要确认")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 6)

                            Button("查看并确认") {
                                Task { await prepare(proposal) }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .frame(minHeight: 30)
                            .background(VisualStyle.outgoing, in: Capsule())
                            .buttonStyle(.plain)

                            Button("取消") {
                                Task { await discard(proposal.id) }
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 30)
                            .background(PlatformSystemColors.secondarySystemBackground, in: Capsule())
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(VisualStyle.surface, in: cardShape)
                        .overlay {
                            cardShape
                                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                                .allowsHitTesting(false)
                        }
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.06), radius: 8, y: 2)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            .frame(maxHeight: 160)
        }
    }
}
