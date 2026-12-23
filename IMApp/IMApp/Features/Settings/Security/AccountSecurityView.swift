import SwiftUI
import IMClientKit
import IMCore

@MainActor @Observable
final class AccountSecurityStore {
    enum State: Equatable { case editing, working, completed(String), failed(String), outcomeUnknown(String) }
    var state: State = .editing
    private let client: PasswordLifecycleClient
    private let passwordChanged: @MainActor @Sendable () async -> Void
    init(client: PasswordLifecycleClient, passwordChanged: @escaping @MainActor @Sendable () async -> Void) {
        self.client = client
        self.passwordChanged = passwordChanged
    }
    func perform(_ action: PasswordLifecycleAction, account: String, current: String, next: String, code: String) async {
        guard state != .working else { return }
        state = .working
        do {
            try await client.perform(action, accountHandle: account, deviceID: .init(uuid: UUID()),
                                     currentPassword: current, newPassword: next, recoveryCode: code)
            try Task.checkCancellation()
            state = .completed(action == .recoveryCode
                ? "恢复码已启用。请将已保存的副本放在安全位置；旧恢复码已失效。"
                : "密码已更新，全部设备已退出登录。请使用新密码登录，并重新设置恢复码。")
            if action != .recoveryCode { await passwordChanged() }
        } catch is CancellationError {
            // Cancelling the page cannot undo a request already committed by
            // the server. Keep the uncertainty without signing out a new session.
            state = .outcomeUnknown(Self.verificationGuidance(for: action))
        } catch AccountAuthenticationError.rateLimited(let seconds) {
            state = .failed(seconds.map { "尝试过于频繁，请在 \($0) 秒后重试。" } ?? "尝试过于频繁，请稍后重试。")
        } catch AccountAuthenticationError.authenticationRejected {
            state = .failed("账号、当前密码或恢复码不正确，或已被更换。若上次请求中断，请先尝试用新密码登录。")
        } catch AccountAuthenticationError.invalidRecoveryCode {
            state = .failed("恢复码须为保存时的 64 位小写字母和数字，请检查是否完整。")
        } catch AccountAuthenticationError.invalidPassword {
            state = .failed("密码须为 12–1024 个 UTF-8 字节，不能包含空字符。")
        } catch AccountAuthenticationError.serverStatus(400) {
            state = .failed("请检查账号和恢复码格式；新密码不能与当前密码相同。")
        } catch {
            // A response can be lost after commit. Never claim the mutation failed or
            // automatically repeat it with a different recovery code.
            state = .outcomeUnknown(Self.verificationGuidance(for: action))
        }
    }

    private static func verificationGuidance(for action: PasswordLifecycleAction) -> String {
        if action == .recoveryCode {
            return "恢复码可能已经启用。请保留刚才保存的副本，稍后用同一码重试；不要因请求中断而丢弃它。"
        }
        return "密码可能已经更新。请先用刚提交的新密码登录核验；若新密码被明确拒绝，再尝试原密码。关闭页面或取消请求不会撤回已经生效的修改。"
    }
}

struct AccountSecurityView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    private let client: PasswordLifecycleClient
    private let isModal: Bool
    private let passwordChanged: @MainActor @Sendable () async -> Void
    @State private var store: AccountSecurityStore?
    @State private var action: PasswordLifecycleAction
    @State private var account = ""
    @State private var current = ""
    @State private var next = ""
    @State private var confirmation = ""
    @State private var code = ""
    @State private var savedCode = false
    @State private var showCurrentPassword = false
    @State private var showNewPassword = false
    @State private var showRecoveryCode = false
    @State private var copiedCode = false
    @State private var copyResetTask: Task<Void, Never>?
    @State private var operation: Task<Void, Never>?

    init(client: PasswordLifecycleClient, initialAction: PasswordLifecycleAction = .change,
         isModal: Bool = true,
         passwordChanged: @escaping @MainActor @Sendable () async -> Void = {}) {
        self.client = client
        self.isModal = isModal
        self.passwordChanged = passwordChanged
        _action = State(initialValue: initialAction)
    }

    private func resolvedStore() -> AccountSecurityStore {
        if let store { return store }
        let created = AccountSecurityStore(client: client, passwordChanged: passwordChanged)
        store = created
        return created
    }

    private var currentState: AccountSecurityStore.State {
        store?.state ?? .editing
    }

    private var isWorking: Bool {
        currentState == .working || operation != nil
    }

    private var actionTitle: String {
        switch action {
        case .change: "修改登录密码"
        case .recoveryCode: "设置离线恢复码"
        case .recover: "通过恢复码找回账号"
        }
    }

    private var actionSummary: String {
        switch action {
        case .change:
            "修改密码后，当前所有设备都会退出登录，旧恢复码也会失效。建议在仍记得密码时提前设置离线恢复码。"
        case .recoveryCode:
            "离线恢复码可在忘记密码时重置账号密码。请妥善保存到密码管理器或离线介质，启用新码后旧码自动失效。"
        case .recover:
            "使用此前保存的 64 位离线恢复码验证身份并设置新密码。若密码和恢复码均已丢失，将无法找回账号。"
        }
    }

    private var actionSymbol: String {
        switch action {
        case .change: "key.fill"
        case .recoveryCode: "shield.lefthalf.filled"
        case .recover: "arrow.counterclockwise.circle.fill"
        }
    }

    private var actionTint: Color {
        switch action {
        case .change: VisualStyle.AccountIcon.security
        case .recoveryCode: .blue
        case .recover: .orange
        }
    }

    private var submitTitle: String {
        switch action {
        case .change: "更新密码"
        case .recoveryCode: "启用恢复码"
        case .recover: "重置密码"
        }
    }

    private var passwordValidationWarning: String? {
        guard action != .recoveryCode else { return nil }
        if !next.isEmpty, next.utf8.count < 12 {
            return "新密码至少需要 12 个字节（当前 \(next.utf8.count) 字节）。"
        }
        if action == .change, !next.isEmpty, !current.isEmpty, next == current {
            return "新密码不能与当前密码相同。"
        }
        if !confirmation.isEmpty, next != confirmation {
            return "两次输入的新密码不一致。"
        }
        return nil
    }

    var body: some View {
        Group {
            #if os(macOS)
            macOSBody
            #else
            iOSBody
            #endif
        }
        .disabled(isWorking)
        .modifier(AccountSecurityTitleModifier(isModal: isModal, isWorking: currentState == .working) { dismiss() })
        .navigationBarBackButtonHidden(!isModal && currentState == .working)
        .interactiveDismissDisabled(currentState == .working)
        .onChange(of: action) { _, _ in
            resetSensitiveFields()
            if case .outcomeUnknown = currentState { return }
            store?.state = .editing
        }
        .onDisappear {
            operation?.cancel()
            copyResetTask?.cancel()
            resetSensitiveFields()
        }
    }

    private func resetSensitiveFields() {
        current = ""
        next = ""
        confirmation = ""
        code = ""
        savedCode = false
        showCurrentPassword = false
        showNewPassword = false
        showRecoveryCode = false
        copiedCode = false
    }

    private func submit() {
        guard operation == nil else { return }
        let submittedAction = action, submittedAccount = account
        let submittedCurrent = current, submittedNext = next, submittedCode = code
        current = ""; next = ""; confirmation = ""
        showCurrentPassword = false; showNewPassword = false; showRecoveryCode = false
        if action != .recoveryCode { code = "" }
        let activeStore = resolvedStore()
        operation = Task {
            await activeStore.perform(
                submittedAction,
                account: submittedAccount,
                current: submittedCurrent,
                next: submittedNext,
                code: submittedCode
            )
            operation = nil
        }
    }

    private func generateRecoveryCode() {
        do {
            code = try PasswordLifecycleClient.generateRecoveryCode()
            savedCode = false
            copiedCode = false
            copyResetTask?.cancel()
        } catch {
            resolvedStore().state = .failed("无法生成恢复码，请稍后重试。")
        }
    }

    private func copyRecoveryCode() {
        guard !code.isEmpty else { return }
        PlatformClipboard.copy(code)
        copiedCode = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedCode = false
        }
    }

    // MARK: - Shared Subviews

    private var actionPicker: some View {
        Picker("操作", selection: $action) {
            Text("修改密码").tag(PasswordLifecycleAction.change)
            Text("设置恢复码").tag(PasswordLifecycleAction.recoveryCode)
            Text("找回账号").tag(PasswordLifecycleAction.recover)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .accessibilityIdentifier("im.security.action")
    }

    private var modeOverviewContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: actionSymbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(actionTint)
                    .frame(width: 34, height: 34)
                    .background(
                        actionTint.opacity(colorScheme == .dark ? 0.20 : 0.11),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(actionSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if action == .change {
                HStack {
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            action = .recoveryCode
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.caption)
                            Text("前往设置离线恢复码")
                                .font(.footnote.weight(.medium))
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.blue)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("im.security.setup-recovery-code")
                }
            }
        }
    }

    private var accountFieldRow: some View {
        labeledFieldRow(title: "登录账号") {
            TextField("请输入登录账号", text: $account)
                .textContentType(.username)
                .platformAutocapitalizationDisabled()
                .autocorrectionDisabled()
                .accessibilityIdentifier("im.security.account")
        }
    }

    private var currentPasswordFieldRow: some View {
        labeledFieldRow(title: "当前密码") {
            secretInput(
                placeholder: "请输入当前密码",
                text: $current,
                isVisible: $showCurrentPassword,
                contentType: .password,
                accessibilityID: "im.security.current-password"
            )
        }
    }

    private var newPasswordFieldRow: some View {
        labeledFieldRow(title: "新密码") {
            secretInput(
                placeholder: "至少 12 位字符",
                text: $next,
                isVisible: $showNewPassword,
                contentType: .newPassword,
                accessibilityID: "im.security.new-password"
            )
        }
    }

    private var confirmPasswordFieldRow: some View {
        labeledFieldRow(title: "确认新密码") {
            Group {
                if showNewPassword {
                    TextField("再次输入新密码", text: $confirmation)
                } else {
                    SecureField("再次输入新密码", text: $confirmation)
                }
            }
            .textContentType(.newPassword)
            .platformAutocapitalizationDisabled()
            .autocorrectionDisabled()
        }
    }

    private var recoverCodeFieldRow: some View {
        labeledFieldRow(title: "恢复码") {
            secretInput(
                placeholder: "64 位小写字母和数字",
                text: $code,
                isVisible: $showRecoveryCode,
                contentType: nil,
                accessibilityID: "im.security.recovery-code"
            )
        }
    }

    private func labeledFieldRow<Field: View>(
        title: String,
        @ViewBuilder field: () -> Field
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .frame(width: 82, alignment: .leading)
            field()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func secretInput(
        placeholder: String,
        text: Binding<String>,
        isVisible: Binding<Bool>,
        contentType: UITextContentTypeFallback?,
        accessibilityID: String
    ) -> some View {
        HStack(spacing: 8) {
            Group {
                if isVisible.wrappedValue {
                    TextField(placeholder, text: text)
                } else {
                    SecureField(placeholder, text: text)
                }
            }
            .modifier(OptionalTextContentTypeModifier(contentType: contentType))
            .platformAutocapitalizationDisabled()
            .autocorrectionDisabled()
            .accessibilityIdentifier(accessibilityID)

            Button {
                isVisible.wrappedValue.toggle()
            } label: {
                Image(systemName: isVisible.wrappedValue ? "eye.slash" : "eye")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVisible.wrappedValue ? "隐藏内容" : "显示内容")
        }
    }

    @ViewBuilder
    private var validationHintView: some View {
        if let warning = passwordValidationWarning {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(warning)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var recoveryCodeGeneratorContent: some View {
        if code.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("点击下方按钮在本地生成 64 位高强度离线恢复码。生成后请先妥善备份，再点击底部按钮启用。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    generateRecoveryCode()
                } label: {
                    Label("生成恢复码", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .accessibilityIdentifier("im.security.generate-code")
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .privacySensitive()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        PlatformSystemColors.systemGroupedBackground,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                            .allowsHitTesting(false)
                    }

                HStack(spacing: 10) {
                    Button {
                        copyRecoveryCode()
                    } label: {
                        Label(
                            copiedCode ? "已复制" : "复制恢复码",
                            systemImage: copiedCode ? "checkmark" : "doc.on.doc"
                        )
                        .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(copiedCode ? .green : .blue)
                    .controlSize(.small)

                    Button {
                        generateRecoveryCode()
                    } label: {
                        Label("重新生成", systemImage: "arrow.clockwise")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder
    private var feedbackBanner: some View {
        switch currentState {
        case .editing:
            EmptyView()
        case .working:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("正在安全提交请求，请稍候…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                VisualStyle.surface,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
        case .completed(let message):
            statusBanner(symbol: "checkmark.circle.fill", tint: .green, title: nil, message: message)
        case .failed(let message):
            statusBanner(symbol: "exclamationmark.circle.fill", tint: .red, title: nil, message: message)
        case .outcomeUnknown(let message):
            statusBanner(symbol: "exclamationmark.triangle.fill", tint: .orange, title: "结果尚未确认", message: message)
        }
    }

    private func statusBanner(symbol: String, tint: Color, title: String?, message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                if let title {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                }
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("im.security.feedback")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            tint.opacity(colorScheme == .dark ? 0.16 : 0.09),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.26), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .onAppear { announceAccessibilityAnnouncement(message) }
    }

    private var submitButton: some View {
        Button {
            submit()
        } label: {
            HStack(spacing: 8) {
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                }
                Text(isWorking ? "正在处理…" : submitTitle)
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!canSubmit)
        .accessibilityIdentifier("im.security.submit")
    }

    // MARK: - Platform Bodies

    #if os(macOS)
    private var macOSBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    actionPicker
                    macCard {
                        modeOverviewContent
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                    }
                }

                macSection(title: "身份验证") {
                    accountFieldRow
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    if action != .recover {
                        Divider().padding(.leading, 14)
                        currentPasswordFieldRow
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                }

                if action != .recoveryCode {
                    macSection(
                        title: "新密码",
                        footer: "密码须为 12–1024 个字符；更新后所有设备都会退出登录，现有恢复码也会失效。"
                    ) {
                        newPasswordFieldRow
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        Divider().padding(.leading, 14)
                        confirmPasswordFieldRow
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        if passwordValidationWarning != nil {
                            Divider().padding(.leading, 14)
                            validationHintView
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                        }
                    }
                }

                if action == .recover {
                    macSection(
                        title: "恢复验证",
                        footer: "需要此前保存的恢复码。没有密码和恢复码时，无法仅凭公开资料找回账号。"
                    ) {
                        recoverCodeFieldRow
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                }

                if action == .recoveryCode {
                    macSection(title: "离线恢复码") {
                        recoveryCodeGeneratorContent
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        if !code.isEmpty {
                            Divider().padding(.leading, 14)
                            HStack(spacing: 12) {
                                Text("我已在应用外安全保存恢复码")
                                    .font(.subheadline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Toggle("", isOn: $savedCode)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .accessibilityLabel("我已在应用外安全保存恢复码")
                                    .accessibilityIdentifier("im.security.saved-code")
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                    }
                }

                feedbackBanner

                submitButton
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .scrollContentBackground(.hidden)
        .textFieldStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PlatformSystemColors.systemGroupedBackground)
        .tint(VisualStyle.accent)
    }

    private func macSection<Content: View>(
        title: String,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.leading, 14)
            macCard(content: content)
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 14)
            }
        }
    }

    private func macCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(VisualStyle.surface, in: shape)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }
    #else
    private var iOSBody: some View {
        Form {
            Section {
                actionPicker
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                modeOverviewContent
                    .padding(.vertical, 4)
            }

            Section("身份验证") {
                accountFieldRow
                if action != .recover {
                    currentPasswordFieldRow
                }
            }

            if action != .recoveryCode {
                Section {
                    newPasswordFieldRow
                    confirmPasswordFieldRow
                    validationHintView
                } header: {
                    Text("新密码")
                } footer: {
                    Text("密码须为 12–1024 个字符；更新后所有设备都会退出登录，现有恢复码也会失效。")
                }
            }

            if action == .recover {
                Section {
                    recoverCodeFieldRow
                } header: {
                    Text("恢复验证")
                } footer: {
                    Text("需要此前保存的恢复码。没有密码和恢复码时，无法仅凭公开资料找回账号。")
                }
            }

            if action == .recoveryCode {
                Section("离线恢复码") {
                    recoveryCodeGeneratorContent
                        .padding(.vertical, 4)
                    if !code.isEmpty {
                        Toggle("我已在应用外安全保存恢复码", isOn: $savedCode)
                            .accessibilityIdentifier("im.security.saved-code")
                    }
                }
            }

            if currentState != .editing {
                Section {
                    feedbackBanner
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
            }

            Section {
                submitButton
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
        }
        .groupedPageSurface()
        .scrollDismissesKeyboard(.interactively)
    }
    #endif

    private var canSubmit: Bool {
        guard !account.isEmpty, currentState != .working, operation == nil else { return false }
        if case .completed = currentState { return false }
        return (action == .recover || !current.isEmpty)
            && (action == .recoveryCode || (!next.isEmpty && next == confirmation))
            && (action == .change || (!code.isEmpty && (action == .recover || savedCode)))
    }
}

private enum UITextContentTypeFallback {
    case password
    case newPassword
}

private struct OptionalTextContentTypeModifier: ViewModifier {
    let contentType: UITextContentTypeFallback?

    func body(content: Content) -> some View {
        switch contentType {
        case .password:
            content.textContentType(.password)
        case .newPassword:
            content.textContentType(.newPassword)
        case nil:
            content
        }
    }
}

private struct AccountSecurityTitleModifier: ViewModifier {
    let isModal: Bool
    let isWorking: Bool
    let dismiss: () -> Void

    func body(content: Content) -> some View {
        if isModal {
            content.platformSheetHeader("账号安全") {
                EmptyView()
            } trailing: {
                Button("完成", action: dismiss).disabled(isWorking)
            }
        } else {
            content
                .navigationTitle("账号安全")
                .platformInlineNavigationTitle()
        }
    }
}
