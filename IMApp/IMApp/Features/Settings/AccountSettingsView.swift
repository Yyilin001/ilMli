import SwiftUI

struct AccountSettingsView: View {
    let isSigningOut: Bool
    let signOut: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(AppAppearanceMode.storageKey) private var appearanceModeRaw = AppAppearanceMode.system.rawValue

    private var appearanceMode: AppAppearanceMode {
        AppAppearanceMode(rawValue: appearanceModeRaw) ?? .system
    }

    private var followSystemBinding: Binding<Bool> {
        Binding(
            get: { appearanceMode == .system },
            set: { followSystem in
                if followSystem {
                    appearanceModeRaw = AppAppearanceMode.system.rawValue
                } else {
                    appearanceModeRaw = (colorScheme == .dark ? AppAppearanceMode.dark : AppAppearanceMode.light).rawValue
                }
            }
        )
    }

    private var darkModeBinding: Binding<Bool> {
        Binding(
            get: {
                switch appearanceMode {
                case .dark: true
                case .light: false
                case .system: colorScheme == .dark
                }
            },
            set: { isDark in
                appearanceModeRaw = (isDark ? AppAppearanceMode.dark : AppAppearanceMode.light).rawValue
            }
        )
    }

    private var appVersionText: String? {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        switch (shortVersion?.isEmpty == false ? shortVersion : nil, buildNumber?.isEmpty == false ? buildNumber : nil) {
        case let (version?, build?):
            return "\(version) (\(build))"
        case let (version?, nil):
            return version
        case let (nil, build?):
            return build
        case (nil, nil):
            return nil
        }
    }

    var body: some View {
        PlatformGroupedList {
            Section {
                Toggle("夜间模式", isOn: darkModeBinding)
                    .accessibilityIdentifier("im.settings.appearance.dark-mode")
                Toggle("跟随系统", isOn: followSystemBinding)
                    .accessibilityIdentifier("im.settings.appearance.follow-system")
            } header: {
                Text("外观")
            } footer: {
                Text("当前：\(appearanceMode.summaryTitle)。关闭夜间模式即切换为正常模式。")
            }
            if let appVersionText {
                Section("关于") {
                    LabeledContent("版本", value: appVersionText)
                        .accessibilityIdentifier("im.settings.version")
                }
            }
            Section {
                Button(role: .destructive, action: signOut) {
                    HStack(spacing: 8) {
                        if isSigningOut {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(isSigningOut ? "正在退出登录…" : "退出登录")
                            .font(.body.weight(.medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(PlatformDestructiveRowButtonStyle())
                .disabled(isSigningOut)
                .accessibilityIdentifier("im.sign-out")
            }
        }
        .groupedPageSurface()
        #if os(iOS)
        .listRowSpacing(0)
        .listSectionSpacing(22)
        #endif
        .navigationTitle("设置")
        .platformInlineNavigationTitle()
        .accessibilityIdentifier("im.settings.home")
    }
}
