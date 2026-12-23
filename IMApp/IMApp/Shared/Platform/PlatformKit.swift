import SwiftUI
#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
typealias PlatformColor = UIColor
#elseif canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
typealias PlatformColor = NSColor
#endif

extension Image {
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #elseif canImport(AppKit)
        self.init(nsImage: platformImage)
        #endif
    }
}

extension PlatformImage {
    static func from(cgImage: CGImage, scale: CGFloat = 1) -> PlatformImage {
        #if canImport(UIKit)
        UIImage(cgImage: cgImage, scale: scale, orientation: .up)
        #elseif canImport(AppKit)
        let divisor = max(scale, 1)
        let size = NSSize(width: CGFloat(cgImage.width) / divisor, height: CGFloat(cgImage.height) / divisor)
        return NSImage(cgImage: cgImage, size: size)
        #endif
    }

    var cgImageCompat: CGImage? {
        #if canImport(UIKit)
        cgImage
        #elseif canImport(AppKit)
        cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }

    var estimatedMemoryBytes: Int {
        guard let cg = cgImageCompat else { return 0 }
        return cg.bytesPerRow * cg.height
    }

    func jpegDataCompat(compressionQuality: CGFloat) -> Data? {
        #if canImport(UIKit)
        jpegData(compressionQuality: compressionQuality)
        #elseif canImport(AppKit)
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: compressionQuality])
        #endif
    }

    func pngDataCompat() -> Data? {
        #if canImport(UIKit)
        pngData()
        #elseif canImport(AppKit)
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
        #endif
    }
}

enum PlatformClipboard {
    static func copy(_ string: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = string
        #elseif canImport(AppKit)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
        #endif
    }
}

enum PlatformSystemColors {
    static var systemBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemBackground)
        #elseif canImport(AppKit)
        adaptiveRGB(light: 0xFFFFFF, dark: 0x1C1C1E)
        #endif
    }

    static var secondarySystemBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemBackground)
        #elseif canImport(AppKit)
        adaptiveRGB(light: 0xF2F2F7, dark: 0x2C2C2E)
        #endif
    }

    static var secondarySystemGroupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemGroupedBackground)
        #elseif canImport(AppKit)
        adaptiveRGB(light: 0xFFFFFF, dark: 0x2C2C2E)
        #endif
    }

    static var systemGroupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #elseif canImport(AppKit)
        adaptiveRGB(light: 0xF2F2F7, dark: 0x1C1C1E)
        #endif
    }

    static func adaptiveRGB(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((rgb >> 16) & 0xFF) / 255,
                green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255,
                alpha: 1
            )
        })
        #elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
                green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255,
                alpha: 1
            )
        })
        #endif
    }
}

enum PlatformKeyboardKind {
    case emailAddress
    case url
    case numberPad
}

extension ToolbarItemPlacement {
    static var platformTopBarLeading: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    static var platformTopBarTrailing: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .primaryAction
        #endif
    }
}

/// 跨平台分组卡片列表：
/// - iOS 上渲染原生 `List(.insetGrouped)`，完整保留滑动操作与行距能力；
/// - macOS 上渲染统一的灰底白卡片分组容器（浅色 `#F2F2F7` + 纯白 `#FFFFFF` / 深色 `#1C1C1E` + `#2C2C2E`），
///   避免 `Form(.grouped)` 在 macOS 上把卡片画成半透明深灰叠在浅色背景上。
struct PlatformGroupedList<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        #if os(macOS)
        MacGroupedCardList(content: content)
        #else
        List { content }
            .listStyle(.insetGrouped)
        #endif
    }
}

/// 跨平台分组表单：
/// - iOS 上保持原生 `Form`；
/// - macOS 上复用 `MacGroupedCardList`，保证所有次级设置/编辑页与「我的」页保持统一的灰底白卡片层次。
struct PlatformGroupedForm<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        #if os(macOS)
        MacGroupedCardList(content: content)
        #else
        Form { content }
        #endif
    }
}

/// 跨平台 `NavigationLink` 行标签：在 macOS 自定义分组卡片内补齐右侧指示箭头，iOS 保持原标签（系统自带箭头）。
struct PlatformNavigationRowLabel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        #if os(macOS)
        HStack(spacing: 8) {
            content
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        #else
        content
        #endif
    }
}

#if os(macOS)
private struct MacGroupedCardList<Content: View>: View {
    let content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(sections: content) { section in
                    let hasContent = !section.content.isEmpty
                    let hasHeader = !section.header.isEmpty
                    let hasFooter = !section.footer.isEmpty
                    if hasContent || hasFooter {
                        VStack(alignment: .leading, spacing: 6) {
                            if hasHeader {
                                section.header
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 14)
                            }
                            if hasContent {
                                MacGroupedCardSection(subviews: section.content)
                            }
                            if hasFooter {
                                section.footer
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 14)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PlatformSystemColors.systemGroupedBackground)
        .toggleStyle(MacGroupedRowToggleStyle())
        .labeledContentStyle(MacGroupedLabeledContentStyle())
        .textFieldStyle(.plain)
    }
}

private struct MacGroupedCardSection: View {
    let subviews: SubviewsCollection

    var body: some View {
        let lastID = subviews.last?.id
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 0) {
            ForEach(subviews) { subview in
                subview
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                if subview.id != lastID {
                    Divider()
                        .padding(.leading, 14)
                }
            }
        }
        .background(VisualStyle.surface, in: shape)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }
}

private struct MacGroupedRowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: configuration.$isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

private struct MacGroupedLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
                .foregroundStyle(.primary)
            Spacer(minLength: 12)
            configuration.content
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}
#endif

/// 跨平台 Sheet 尺寸档位：在 macOS 上统一弹窗宽高规范，iOS 保持系统默认呈现尺寸。
enum PlatformSheetSize {
    /// 紧凑编辑 / 状态说明 / 确认弹窗（修改昵称、编辑消息、设置快捷词、连接状态、退出确认等）。
    case compact
    /// 标准表单 / 列表弹窗（个人资料、新建群聊、群成员、群权限、转发、好友选择、账号安全等）。
    case standard
    /// 媒体 / 文件预览弹窗（查看大图、头像大图、QuickLook、音视频播放等）。
    case media
}

/// 跨平台 Sheet 顶栏底色风格，确保 macOS 弹窗顶栏与内容区色彩无缝衔接。
enum PlatformSheetHeaderSurface {
    case grouped
    case plain
    case dark
}

#if os(macOS)
private struct MacSheetHeaderBar<Leading: View, Trailing: View>: View {
    let title: String
    let surface: PlatformSheetHeaderSurface
    let leading: Leading
    let trailing: Trailing

    private var backgroundColor: Color {
        switch surface {
        case .grouped: PlatformSystemColors.systemGroupedBackground
        case .plain: VisualStyle.canvas
        case .dark: .black
        }
    }

    private var isDark: Bool { surface == .dark }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(isDark ? .white : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 96)

                HStack(spacing: 12) {
                    leading
                        .buttonStyle(MacSheetActionButtonStyle(prominence: .secondary, isDark: isDark))
                    Spacer(minLength: 8)
                    trailing
                        .buttonStyle(MacSheetActionButtonStyle(prominence: .primary, isDark: isDark))
                }
                .padding(.horizontal, 14)
            }
            .frame(height: 50)
            .background(backgroundColor)

            if isDark {
                Color.white.opacity(0.12).frame(height: 0.5)
            } else {
                Divider()
            }
        }
    }
}

private struct MacSheetActionButtonStyle: ButtonStyle {
    enum Prominence { case secondary, primary }

    let prominence: Prominence
    let isDark: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        let baseForeground: Color = {
            if !isEnabled { return isDark ? Color.white.opacity(0.35) : Color.secondary.opacity(0.55) }
            if isDark { return .white }
            return prominence == .primary ? VisualStyle.accent : .primary
        }()
        let hoverFill: Color = isDark ? Color.white : Color.primary
        configuration.label
            .font(.body.weight(prominence == .primary ? .semibold : .regular))
            .foregroundStyle(baseForeground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(
                        configuration.isPressed
                            ? hoverFill.opacity(isDark ? 0.22 : 0.12)
                            : (isHovering && isEnabled ? hoverFill.opacity(isDark ? 0.14 : 0.07) : Color.clear)
                    )
            )
            .contentShape(Capsule())
            .focusEffectDisabled()
            .onHover { isHovering = $0 }
    }
}
#endif

extension View {
    @ViewBuilder func platformInlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder func platformLargeNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.large)
        #else
        self
        #endif
    }

    @ViewBuilder func platformGroupedListStyle() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    @ViewBuilder func platformGroupedFormStyle() -> some View {
        #if os(macOS)
        formStyle(.grouped)
        #else
        self
        #endif
    }

    /// 跨平台 Sheet 统一顶栏框架：
    /// - iOS 上渲染原生 inline `navigationTitle` + `.cancellationAction` / `.confirmationAction` 顶栏；
    /// - macOS 上隐藏会生成底部 65pt 按钮条的默认窗口工具栏，改在弹窗顶部绘制与 iOS 一致的
    ///   「左取消/关闭 · 居中标题 · 右确认/保存」顶栏。
    @ViewBuilder func platformSheetHeader<Leading: View, Trailing: View>(
        _ title: String,
        surface: PlatformSheetHeaderSurface = .grouped,
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) -> some View {
        #if os(macOS)
        self
            .toolbarVisibility(.hidden, for: .windowToolbar)
            .safeAreaInset(edge: .top, spacing: 0) {
                MacSheetHeaderBar(title: title, surface: surface, leading: leading(), trailing: trailing())
            }
        #else
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if Leading.self != EmptyView.self {
                    ToolbarItem(placement: .cancellationAction) {
                        leading()
                    }
                }
                if Trailing.self != EmptyView.self {
                    ToolbarItem(placement: .confirmationAction) {
                        trailing()
                    }
                }
            }
        #endif
    }

    @ViewBuilder func platformSheetSize(_ size: PlatformSheetSize) -> some View {
        #if os(macOS)
        switch size {
        case .compact:
            frame(minWidth: 340, idealWidth: 460, minHeight: 320, idealHeight: 380)
        case .standard:
            frame(minWidth: 360, idealWidth: 520, minHeight: 440, idealHeight: 560)
        case .media:
            frame(minWidth: 480, idealWidth: 780, minHeight: 460, idealHeight: 600)
        }
        #else
        self
        #endif
    }

    @ViewBuilder func platformSheetFrame(
        minWidth: CGFloat = 440,
        idealWidth: CGFloat = 500,
        minHeight: CGFloat = 440,
        idealHeight: CGFloat = 540
    ) -> some View {
        #if os(macOS)
        frame(minWidth: minWidth, idealWidth: idealWidth, minHeight: minHeight, idealHeight: idealHeight)
        #else
        self
        #endif
    }

    @ViewBuilder func platformScrollDismissesKeyboardInteractively() -> some View {
        #if os(iOS)
        scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }

    @ViewBuilder func platformScrollDismissesKeyboardImmediately() -> some View {
        #if os(iOS)
        scrollDismissesKeyboard(.immediately)
        #else
        self
        #endif
    }

    @ViewBuilder func platformAutocapitalizationDisabled() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder func platformSearchable(
        text: Binding<String>,
        isPresented: Binding<Bool>? = nil,
        prompt: String,
        alwaysVisible: Bool = false
    ) -> some View {
        #if os(iOS)
        let placement: SearchFieldPlacement = .navigationBarDrawer(displayMode: alwaysVisible ? .always : .automatic)
        if let isPresented {
            searchable(text: text, isPresented: isPresented, placement: placement, prompt: prompt)
        } else {
            searchable(text: text, placement: placement, prompt: prompt)
        }
        #else
        if let isPresented {
            searchable(text: text, isPresented: isPresented, prompt: prompt)
        } else {
            searchable(text: text, prompt: prompt)
        }
        #endif
    }

    @ViewBuilder func platformKeyboardType(_ kind: PlatformKeyboardKind) -> some View {
        #if os(iOS)
        switch kind {
        case .emailAddress: keyboardType(.emailAddress)
        case .url: keyboardType(.URL)
        case .numberPad: keyboardType(.numberPad)
        }
        #else
        self
        #endif
    }

    @ViewBuilder func onPlatformScrollVisibilityChange(
        threshold: Double = 0.01,
        _ action: @escaping (Bool) -> Void
    ) -> some View {
        if #available(iOS 18, macOS 15, *) {
            onScrollVisibilityChange(threshold: threshold, action)
        } else {
            onAppear { action(true) }
                .onDisappear { action(false) }
        }
    }
}
