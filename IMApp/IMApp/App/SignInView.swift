import IMCore
import IMClientKit
import OSLog
import SwiftUI

struct SignInView: View {
    private enum Field: Hashable {
        case accountHandle
        case password
        case publicHandle
        case displayName
    }

    @State private var accountRecoveryPath = NavigationPath()
    #if os(macOS)
    @Namespace private var modeSwitchNamespace
    #endif

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var store: AppStore
    let authenticationMessage: String?
    @State private var accountHandle = ""
    @State private var password = ""
    @State private var publicHandle = ""
    @State private var displayName = ""
    @State private var isPasswordVisible = false
    @State private var mode: AppStore.PasswordMode = .signIn
    @State private var inputValidationMessage: String?
    @State private var actionTask: Task<Void, Never>?
    @State private var securityPresented = false
    @FocusState private var focusedField: Field?

    init(
        store: AppStore,
        authenticationMessage: String?,
        initialPasswordMode: AppStore.PasswordMode = .signIn,
        initialAccountHandle: String? = nil,
        initialPassword: String? = nil,
        initialPublicHandle: String? = nil,
        initialDisplayName: String? = nil
    ) {
        self.store = store
        self.authenticationMessage = authenticationMessage
        _mode = State(initialValue: initialPasswordMode)
        _accountHandle = State(initialValue: initialAccountHandle ?? "")
        _password = State(initialValue: initialPassword ?? "")
        _publicHandle = State(initialValue: initialPublicHandle ?? "")
        _displayName = State(initialValue: initialDisplayName ?? "")
    }

    private var palette: MinimalAuthPalette {
        MinimalAuthPalette(colorScheme: colorScheme)
    }

    var body: some View {
        GeometryReader { geometry in
            let isWide = geometry.size.width >= 680
            ZStack {
                palette.canvas
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: isWide ? 28 : 20) {
                        brandHeader
                        modeToggle
                        if let feedbackMessage {
                            feedbackBanner(message: feedbackMessage)
                        }
                        fieldsStack
                        submitButton
                        if mode == .register {
                            registerNote
                        }
                        footerLinks
                    }
                    .padding(.horizontal, isWide ? 36 : 24)
                    .padding(.vertical, isWide ? 36 : 20)
                    .frame(maxWidth: isWide ? 430 : 440)
                    .background {
                        if isWide {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(palette.elevatedSurface)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: 1)
                                }
                        }
                    }
                    .padding(.vertical, isWide ? 48 : 0)
                    // Keep intrinsic field heights as the keyboard reduces the viewport.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    .contentShape(Rectangle())
                    .onTapGesture { focusedField = nil }
                }
                .scrollBounceBehavior(.basedOnSize)
                .platformScrollDismissesKeyboardInteractively()
                .onChange(of: mode) { _, _ in
                    inputValidationMessage = nil
                    if mode == .signIn && (focusedField == .publicHandle || focusedField == .displayName) {
                        focusedField = .password
                    }
                }
            }
        }
        .navigationTitle("")
        .platformInlineNavigationTitle()
        .sheet(isPresented: $securityPresented) {
            if let client = store.passwordLifecycleClient() {
                NavigationStack(path: $accountRecoveryPath) {
                    AccountSecurityView(client: client, initialAction: .recover)
                }
                .platformSheetSize(.standard)
            }
        }
        .onAppear {
            if let feedbackMessage {
                announceAccessibilityAnnouncement(feedbackMessage)
            }
        }
        .onChange(of: feedbackMessage) { _, updatedMessage in
            if let updatedMessage {
                announceAccessibilityAnnouncement(updatedMessage)
            }
        }
    }

    // MARK: - Brand Header

    private var brandHeader: some View {
        #if os(iOS)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        #else
        let layout = AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
        #endif
        return layout {
            MinimalBrandMark(size: 48, palette: palette)
            VStack(alignment: .leading, spacing: 6) {
                Text(mode == .register ? "创建账号" : "登录 ilMli")
                    .font(.title.bold())
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(mode == .register ? "设置账号与公开资料，即刻开始沟通" : "输入账号与密码继续")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
        }
    }

    // MARK: - Mode Switcher

    #if os(iOS)
    private var modeToggle: some View {
        Picker("账号操作", selection: $mode) {
            Text("登录").tag(AppStore.PasswordMode.signIn)
            Text("注册").tag(AppStore.PasswordMode.register)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("im.password.mode")
    }
    #else
    private var modeToggle: some View {
        HStack(spacing: 4) {
            modeOption(title: "登录", target: .signIn)
            modeOption(title: "注册", target: .register)
        }
        .padding(4)
        .background(palette.fieldSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("im.password.mode")
    }

    private func modeOption(title: String, target: AppStore.PasswordMode) -> some View {
        let selected = mode == target
        return Button {
            withAnimation(.snappy(duration: 0.24)) {
                mode = target
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? palette.ink : palette.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(palette.segmentActiveSurface)
                            .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.06), radius: 4, y: 1)
                            .matchedGeometryEffect(id: "auth-mode-pill", in: modeSwitchNamespace)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    #endif

    // MARK: - Form Fields

    private var fieldsStack: some View {
        VStack(alignment: .leading, spacing: 14) {
            minimalField(
                label: "账号",
                isFocused: focusedField == .accountHandle
            ) {
                TextField("输入登录账号", text: $accountHandle)
                    .textContentType(.username)
                    .platformAutocapitalizationDisabled()
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focusedField, equals: .accountHandle)
                    .onSubmit { focusedField = .password }
                    .accessibilityIdentifier("im.password.account-handle")
            }

            minimalField(
                label: "密码",
                isFocused: focusedField == .password,
                trailingInset: 4
            ) {
                HStack(spacing: 4) {
                    Group {
                        if isPasswordVisible {
                            TextField("输入密码", text: $password)
                        } else {
                            SecureField("输入密码", text: $password)
                        }
                    }
                    .textContentType(mode == .register ? .newPassword : .password)
                    .platformAutocapitalizationDisabled()
                    .autocorrectionDisabled()
                    .submitLabel(mode == .register ? .next : .go)
                    .focused($focusedField, equals: .password)
                    .onSubmit {
                        if mode == .register {
                            focusedField = .publicHandle
                        } else {
                            submit()
                        }
                    }
                    .accessibilityIdentifier("im.password.value")

                    Button {
                        isPasswordVisible.toggle()
                    } label: {
                        Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                            .font(.subheadline)
                            .foregroundStyle(isPasswordVisible ? palette.ink : palette.muted)
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPasswordVisible ? "隐藏密码" : "显示密码")
                }
            }

            if mode == .register {
                minimalField(
                    label: "公开 ID",
                    isFocused: focusedField == .publicHandle
                ) {
                    HStack(spacing: 2) {
                        Text("@")
                            .font(.body)
                            .foregroundStyle(palette.muted)
                        TextField("例如 alice", text: $publicHandle)
                            .platformAutocapitalizationDisabled()
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .focused($focusedField, equals: .publicHandle)
                            .onSubmit { focusedField = .displayName }
                            .accessibilityHint("例如 @alice")
                            .accessibilityIdentifier("im.identity.public-handle")
                    }
                }

                minimalField(
                    label: "昵称",
                    isFocused: focusedField == .displayName
                ) {
                    TextField("设置显示名称", text: $displayName)
                        .submitLabel(.go)
                        .focused($focusedField, equals: .displayName)
                        .onSubmit { submit() }
                        .accessibilityIdentifier("im.identity.display-name")
                }
            }
        }
    }

    private func minimalField<Content: View>(
        label: String,
        isFocused: Bool,
        trailingInset: CGFloat = 14,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(isFocused ? palette.ink : palette.muted)
                .padding(.leading, 2)

            content()
                .font(.body)
                .textFieldStyle(.plain)
                .padding(.leading, 14)
                .padding(.trailing, trailingInset)
                .frame(minHeight: 50)
                .background(isFocused ? palette.fieldFocusedSurface : palette.fieldSurface, in: shape)
                .overlay {
                    shape
                        .strokeBorder(
                            isFocused ? palette.ink : palette.hairline,
                            lineWidth: isFocused ? 1.25 : 0.75
                        )
                        .allowsHitTesting(false)
                }
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }

    // MARK: - Primary CTA & Feedback

    private var submitButton: some View {
        Button(action: submit) {
            HStack(spacing: 8) {
                if store.route == .authenticating {
                    ProgressView()
                        .controlSize(.small)
                        .tint(palette.primaryButtonForeground)
                    Text("正在验证…")
                } else {
                    Text(mode == .register ? "创建账号" : "继续")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MinimalPrimaryButtonStyle(palette: palette))
        .disabled(store.route == .authenticating)
        .accessibilityIdentifier("im.password.submit")
        .padding(.top, 4)
    }

    private func feedbackBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.red)
                .padding(.top, 1)
                .accessibilityHidden(true)
            Text(message)
                .font(.footnote)
                .foregroundStyle(colorScheme == .dark ? Color(red: 1.0, green: 0.56, blue: 0.54) : Color(red: 0.76, green: 0.14, blue: 0.16))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("im.authentication.message")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.red.opacity(colorScheme == .dark ? 0.14 : 0.07),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
    }

    private var registerNote: some View {
        Text("注册后可在「我的 → 账号安全」设置离线恢复码。请妥善保存密码与恢复码。")
            .font(.caption)
            .foregroundStyle(palette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var footerLinks: some View {
        HStack {
            Spacer()
            Button {
                focusedField = nil
                securityPresented = true
            } label: {
                Text("忘记密码或找回账号")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(palette.muted)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("im.security.open")
            Spacer()
        }
        .padding(.top, 2)
    }

    // MARK: - Actions

    private func submit() {
        focusedField = nil
        guard canSubmitPasswordAction else {
            withAnimation(.snappy(duration: 0.2)) {
                inputValidationMessage = validationMessage
            }
            return
        }

        inputValidationMessage = nil
        let submittedPassword = password
        password = ""
        run { [accountHandle, mode, publicHandle, displayName] in
            await store.authenticatePassword(
                accountHandle: accountHandle,
                password: submittedPassword,
                mode: mode,
                publicHandle: publicHandle,
                displayName: displayName
            )
        }
    }

    private var canSubmitPasswordAction: Bool {
        !accountHandle.isEmpty
            && !password.isEmpty
            && (mode == .signIn || (!publicHandle.isEmpty && !displayName.isEmpty))
    }

    private var validationMessage: String {
        mode == .register
            ? "请输入账号、密码、公开 ID 和昵称。"
            : "请输入账号和密码。"
    }

    private var feedbackMessage: String? {
        authenticationMessage ?? inputValidationMessage
    }

    private func run(_ operation: @escaping @MainActor @Sendable () async -> Void) {
        actionTask?.cancel()
        actionTask = Task { await operation() }
    }
}

// MARK: - Minimal Brand Mark

private struct MinimalBrandMark: View {
    let size: CGFloat
    let palette: MinimalAuthPalette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        ZStack {
            shape.fill(palette.primaryButtonBackground)
            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(palette.primaryButtonForeground)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Minimal Monochrome Palette & Button Style

private struct MinimalAuthPalette {
    let colorScheme: ColorScheme

    var canvas: Color {
        colorScheme == .dark ? Color(white: 0.05) : .white
    }

    var elevatedSurface: Color {
        colorScheme == .dark ? Color(white: 0.09) : Color(white: 0.995)
    }

    var ink: Color {
        colorScheme == .dark ? Color(white: 0.96) : Color(white: 0.08)
    }

    var muted: Color {
        colorScheme == .dark ? Color(white: 0.56) : Color(white: 0.46)
    }

    var fieldSurface: Color {
        colorScheme == .dark ? Color(white: 0.11) : Color(white: 0.965)
    }

    var fieldFocusedSurface: Color {
        colorScheme == .dark ? Color(white: 0.13) : .white
    }

    var segmentActiveSurface: Color {
        colorScheme == .dark ? Color(white: 0.20) : .white
    }

    var hairline: Color {
        colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    var primaryButtonBackground: Color {
        colorScheme == .dark ? Color(white: 0.96) : Color(white: 0.09)
    }

    var primaryButtonForeground: Color {
        colorScheme == .dark ? Color(white: 0.07) : .white
    }
}

private struct MinimalPrimaryButtonStyle: ButtonStyle {
    let palette: MinimalAuthPalette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? palette.primaryButtonForeground : palette.muted)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                isEnabled ? palette.primaryButtonBackground : palette.fieldSurface,
                in: shape
            )
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.snappy(duration: 0.14), value: configuration.isPressed)
    }
}
