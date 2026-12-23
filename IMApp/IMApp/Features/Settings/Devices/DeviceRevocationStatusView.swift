import SwiftUI

/// 设备退出确认的展示状态。
///
/// 该状态不含任何账号身份、凭据材料或内部失败码，并且在登出之后依然可用。
enum DeviceRevocationPresentation: Equatable {
    /// 无需展示。
    case hidden
    /// 等待服务器确认。
    case pending
    /// 确认流程已暂停。
    case paused
    /// 服务端已拒绝此前会话的撤销凭据。
    case credentialRejected
    /// 暂时无法读取退出任务。
    case unavailable
    /// 正在重试确认。
    case retrying
}

/// 展示设备退出确认状态的视图。
///
/// 在辅助功能字号下把说明折叠进可展开区域，避免长文挤占屏幕；
/// 可重试状态下提供按钮，并在重试期间禁用、在视图消失时取消在途重试。
struct DeviceRevocationStatusView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    let state: DeviceRevocationPresentation
    var isEmbeddedInCard: Bool = false
    let retry: @MainActor () async -> Void
    @State private var retryTask: Task<Void, Never>?

    /// 渲染视图内容。
    var body: some View {
        if state != .hidden {
            let content = VStack(alignment: .leading, spacing: 10) {
                if typeSize.isAccessibilitySize {
                    DisclosureGroup {
                        explanation
                    } label: {
                        heading
                    }
                    .accessibilityIdentifier("im.revocation.details")
                } else {
                    heading
                    explanation
                }
                if state == .paused || state == .credentialRejected || state == .unavailable || state == .retrying {
                    Button {
                        guard retryTask == nil else { return }
                        retryTask = Task { await retry(); retryTask = nil }
                    } label: {
                        HStack(spacing: 6) {
                            if state == .retrying {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(retryTitle)
                        }
                        #if os(iOS)
                        .frame(minHeight: 36)
                        #endif
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.regular)
                    .disabled(state == .retrying)
                    .accessibilityIdentifier("im.revocation.retry")
                    .accessibilityHint("重新尝试确认此前的设备退出，不会退出当前账号。")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .onDisappear { retryTask?.cancel(); retryTask = nil }

            if isEmbeddedInCard {
                content
                    .padding(.vertical, 2)
            } else {
                content
                    .padding(14)
                    .background(
                        statusColor.opacity(colorScheme == .dark ? 0.14 : 0.08),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(statusColor.opacity(0.24), lineWidth: 0.5)
                            .allowsHitTesting(false)
                    }
            }
        }
    }

    private var statusSymbol: String {
        switch state {
        case .hidden, .pending: "clock.badge.exclamationmark"
        case .paused: "exclamationmark.triangle.fill"
        case .credentialRejected: "xmark.shield.fill"
        case .unavailable: "lock.shield.fill"
        case .retrying: "arrow.triangle.2.circlepath"
        }
    }

    private var statusColor: Color {
        switch state {
        case .hidden, .pending, .retrying: .blue
        case .paused, .unavailable: .orange
        case .credentialRejected: .red
        }
    }

    /// 状态标题。
    private var heading: some View {
        HStack(spacing: 8) {
            Image(systemName: statusSymbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(statusColor)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("im.revocation.status")
        }
    }
    /// 状态说明文本。
    private var explanation: some View {
        Text(message)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 重试按钮标题。
    private var retryTitle: LocalizedStringKey { state == .retrying ? "正在重试…" : "重试退出确认" }

    /// 当前状态对应的标题文案。
    private var title: LocalizedStringKey {
        switch state {
        case .hidden, .pending: "退出等待确认"
        case .paused: "上次退出仍待确认"
        case .credentialRejected: "上次退出凭据已被拒绝"
        case .unavailable: "暂时无法读取退出任务"
        case .retrying: "正在重试退出确认"
        }
    }
    /// 当前状态对应的说明文案。
    private var message: LocalizedStringKey {
        switch state {
        case .hidden, .pending: "此前的设备退出尚未得到服务器确认。应用打开并联网时会自动重试。"
        case .paused: "你可以继续登录。服务器尚未确认此前的设备退出，可在此重试。"
        case .credentialRejected: "你可以继续登录。如需核对此前的会话，请登录原账号，在「我的 → 登录设备」中查看并退出旧设备。"
        case .unavailable: "请解锁设备后重试。已保存的退出任务会继续保留。"
        case .retrying: "正在恢复此前的退出任务。"
        }
    }
}
