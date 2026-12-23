import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@available(iOS 18, macOS 15, *)
extension ScrollGeometry {
    /// The visible rect includes the safe areas through which the timeline can now scroll.
    var chatPointsFromBottom: CGFloat {
        contentSize.height + contentInsets.bottom - visibleRect.maxY
    }
}

extension View {
    /// Leave the bottom scroll edge unshaded behind the glass. Navigation keeps its own top edge.
    @ViewBuilder func floatingComposerScrollEdge() -> some View {
        if #available(iOS 26, macOS 26, *) {
            scrollEdgeEffectHidden(true, for: .bottom)
        } else {
            self
        }
    }
}

/// Keeps attachments, reply context and the input bar on the same margins.
struct MessageComposerPanel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
            .background(KeyboardDismissal.PreservedRegion())
    }
}

/// 独立圆形浮层按钮容器（与输入胶囊保持一致的液态玻璃 / 材质风格与单行高度）。
struct ComposerFloatingCircle<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let size: CGFloat = 52
        let surface = content
            .frame(width: size, height: size)
            .contentShape(Circle())
        if #available(iOS 26, macOS 26, *) {
            surface.glassEffect(.regular.interactive(), in: Circle())
        } else {
            surface.background(.regularMaterial, in: Circle())
        }
    }
}

struct MessageComposerBar<Leading: View, Content: View, Trailing: View>: View {
    enum SendState { case unavailable, ready, saving }

    let sendState: SendState
    let showsSendButton: Bool
    let sendIdentifier: String
    let onSend: () -> Void
    private let leading: Leading
    private let content: Content
    private let trailing: Trailing
    @State private var isHoveringSend = false
    @State private var showsSavingSpinner = false

    init(
        sendState: SendState,
        showsSendButton: Bool = true,
        sendIdentifier: String,
        onSend: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: () -> Content
    ) {
        self.sendState = sendState
        self.showsSendButton = showsSendButton
        self.sendIdentifier = sendIdentifier
        self.onSend = onSend
        self.leading = leading()
        self.trailing = trailing()
        self.content = content()
    }

    init(
        sendState: SendState,
        showsSendButton: Bool = true,
        sendIdentifier: String,
        onSend: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) where Leading == EmptyView, Trailing == EmptyView {
        self.init(
            sendState: sendState,
            showsSendButton: showsSendButton,
            sendIdentifier: sendIdentifier,
            onSend: onSend,
            leading: { EmptyView() },
            trailing: { EmptyView() },
            content: content
        )
    }

    var body: some View {
        let row = HStack(alignment: .bottom, spacing: 8) {
            leading
            inputCapsule
            trailingSlot
        }
        .animation(.snappy(duration: 0.2), value: showsSendButton)
        if #available(iOS 26, macOS 26, *) {
            GlassEffectContainer(spacing: 8) {
                row
            }
        } else {
            row
        }
    }

    private var inputCapsule: some View {
        let cornerRadius: CGFloat = 26
        let controls = HStack(alignment: .bottom, spacing: 2) {
            content
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)

        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return Group {
            if #available(iOS 26, macOS 26, *) {
                controls.glassEffect(.regular, in: shape)
            } else {
                controls.background(.regularMaterial, in: shape)
            }
        }
    }

    @ViewBuilder
    private var trailingSlot: some View {
        if Trailing.self == EmptyView.self {
            if showsSendButton {
                sendButton
                    .transition(.scale(scale: 0.72).combined(with: .opacity))
            }
        } else {
            ZStack {
                if showsSendButton {
                    sendButton
                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                } else {
                    trailing
                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                }
            }
        }
    }

    private var sendButton: some View {
        let size: CGFloat = 52
        let iconSize: CGFloat = 19
        let sendBlue = Color(red: 0.17, green: 0.37, blue: 0.96)
        let labelContent = Group {
            if sendState == .saving && showsSavingSpinner {
                ProgressView().controlSize(.small).tint(.white)
            } else {
                Image(systemName: "arrow.up")
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())

        return Button(action: onSend) {
            Group {
                if #available(iOS 26, macOS 26, *) {
                    labelContent
                        .glassEffect(.regular.tint(sendBlue).interactive(), in: Circle())
                } else {
                    labelContent
                        .background(
                            sendBlue.opacity(isHoveringSend && sendState == .ready ? 0.88 : 1.0),
                            in: Circle()
                        )
                }
            }
            .opacity(sendState == .unavailable ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .onHover { isHoveringSend = $0 }
        .disabled(sendState != .ready)
        .help("发送（Return；Shift+Return 换行）")
        .accessibilityLabel(sendState == .saving ? "正在保存消息" : "发送")
        .accessibilityIdentifier(sendIdentifier)
        .task(id: sendState) {
            if sendState == .saving {
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                if !Task.isCancelled && sendState == .saving {
                    showsSavingSpinner = true
                }
            } else {
                showsSavingSpinner = false
            }
        }
    }
}

struct ComposerTextInput: View {
    @Environment(\.isCompactHeightWindow) private var isCompactHeightWindow
    @Binding var text: String
    let placeholder: String
    let accessibilityLabel: String
    let accessibilityHint: String
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        let field = TextField(placeholder, text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .scrollContentBackground(.hidden)
            .font(.body)
            .lineLimit(1...DuoLayoutMetrics.composerMaxLineLimit(isCompactHeight: isCompactHeightWindow))
            #if os(macOS)
            .padding(.vertical, 10)
            #else
            .padding(.top, 12.5)
            .padding(.bottom, 9.5)
            #endif
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(accessibilityHint)

        #if os(macOS)
        if let onSubmit {
            field.onKeyPress(keys: [.return]) { press in
                // 尊重中文/日文等 IME 组字态：存在未确认候选词时不拦截回车键。
                if let textView = NSApp.keyWindow?.firstResponder as? NSTextView,
                   textView.hasMarkedText() {
                    return .ignored
                }
                if press.modifiers.contains(.shift) || press.modifiers.contains(.option) {
                    return .ignored
                }
                onSubmit()
                return .handled
            }
        } else {
            field
        }
        #else
        field
        #endif
    }
}

/// 输入框左侧功能入口共享状态与动作定义（iOS 切换底部功能面板，macOS 展开原生下拉菜单）。
struct ComposerOptionsDisplay: Equatable {
    let canAttach: Bool
    let isImporting: Bool
    let mentionsTitle: String?
    let canStartDirectCall: Bool
}

enum ComposerOptionsAction {
    case photos, camera, file, mentions, audioCall, videoCall
}

#if canImport(UIKit)
/// iOS 输入框左侧 `+` 切换按钮：点击展开/收起底部功能面板，展开态平滑旋转为 `×`。
struct ComposerOptionsToggleButton: View {
    let isImporting: Bool
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            Group {
                if isImporting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.primary)
                        .rotationEffect(.degrees(isExpanded ? 45 : 0))
                        .animation(.spring(duration: 0.25, bounce: 0.0), value: isExpanded)
                }
            }
            .frame(width: 52, height: 52)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("im.message.composer.options")
        .accessibilityLabel(isExpanded ? "收起附件与功能面板" : "消息附件与提及")
        .accessibilityValue(isImporting ? "正在准备照片或视频" : "")
    }
}

/// iOS 聊天底部功能面板视图：按行数固定紧凑高度，避免次帧测量回弹。
struct ComposerOptionsTray: View {
    let display: ComposerOptionsDisplay
    let onSelect: (ComposerOptionsAction) -> Void

    static func fixedHeight(for display: ComposerOptionsDisplay, isAccessibilitySize: Bool) -> CGFloat {
        var count = 2 // 相册、文件
        if UIImagePickerController.isSourceTypeAvailable(.camera) { count += 1 }
        if display.mentionsTitle != nil { count += 1 }
        if display.canStartDirectCall { count += 2 }
        let rows = max(1, (count + 3) / 4)
        if isAccessibilitySize {
            return rows == 1 ? 132 : 244
        }
        // 每行固定 56(方砖) + 7(间距) + 16(单行标签) = 79；顶 16 + 行间距 16 + 底 10 = 105 / 200
        return rows == 1 ? 105 : 200
    }

    private struct TileItem: Identifiable {
        let id: String
        let action: ComposerOptionsAction
        let title: String
        let accessibilityLabel: String
        let symbol: String
        let tint: Color
        let enabled: Bool
    }

    private var tiles: [TileItem] {
        var items: [TileItem] = [
            TileItem(
                id: "im.message.photo.add",
                action: .photos,
                title: "相册",
                accessibilityLabel: "照片与视频",
                symbol: "photo.on.rectangle",
                tint: PlatformSystemColors.adaptiveRGB(light: 0x2563EB, dark: 0x60A5FA),
                enabled: display.canAttach
            )
        ]
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            items.append(
                TileItem(
                    id: "im.message.camera.open",
                    action: .camera,
                    title: "拍摄",
                    accessibilityLabel: "拍摄",
                    symbol: "camera",
                    tint: .primary,
                    enabled: display.canAttach
                )
            )
        }
        items.append(
            TileItem(
                id: "im.message.attachment.add",
                action: .file,
                title: "文件",
                accessibilityLabel: "文件",
                symbol: "doc",
                tint: VisualStyle.AccountIcon.favorites,
                enabled: display.canAttach
            )
        )
        if let mentionsTitle = display.mentionsTitle {
            items.append(
                TileItem(
                    id: "im.message.mentions.toggle",
                    action: .mentions,
                    title: mentionsTitle,
                    accessibilityLabel: mentionsTitle,
                    symbol: "at",
                    tint: VisualStyle.AccountIcon.privacy,
                    enabled: true
                )
            )
        }
        if display.canStartDirectCall {
            items.append(
                TileItem(
                    id: "im.message.call.audio",
                    action: .audioCall,
                    title: "语音通话",
                    accessibilityLabel: "语音通话",
                    symbol: "phone.fill",
                    tint: VisualStyle.AccountIcon.security,
                    enabled: true
                )
            )
            items.append(
                TileItem(
                    id: "im.message.call.video",
                    action: .videoCall,
                    title: "视频通话",
                    accessibilityLabel: "视频通话",
                    symbol: "video.fill",
                    tint: VisualStyle.AccountIcon.devices,
                    enabled: true
                )
            )
        }
        return items
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        ScrollView(.vertical) {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(tiles) { item in
                    Button {
                        onSelect(item.action)
                    } label: {
                        VStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(Color(uiColor: .tertiarySystemFill))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                                        .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                                }
                                .overlay {
                                    Image(systemName: item.symbol)
                                        .font(.system(size: 22, weight: .medium))
                                        .foregroundStyle(item.enabled ? item.tint : Color.secondary.opacity(0.45))
                                }
                                .frame(width: 56, height: 56)
                            Text(item.title)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(item.enabled ? Color.primary.opacity(0.84) : Color.secondary.opacity(0.5))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ComposerOptionTileButtonStyle())
                    .disabled(!item.enabled)
                    .accessibilityLabel(item.accessibilityLabel)
                    .accessibilityIdentifier(item.id)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 10)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(VisualStyle.surface)
        .accessibilityIdentifier("im.message.composer.options.tray")
    }
}

private struct ComposerOptionTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1.0)
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
#else
struct ComposerOptionsButton: View {
    typealias Display = ComposerOptionsDisplay
    typealias Action = ComposerOptionsAction
    let display: Display
    let onSelect: (Action) -> Void
    @State private var isHovering = false

    var body: some View {
        Menu {
            Button("照片与视频", systemImage: "photo.on.rectangle") { onSelect(.photos) }
                .disabled(!display.canAttach)
                .accessibilityIdentifier("im.message.photo.add")
            Button("文件", systemImage: "paperclip") { onSelect(.file) }
                .disabled(!display.canAttach)
                .accessibilityIdentifier("im.message.attachment.add")
            if let title = display.mentionsTitle {
                Button(title, systemImage: "at") { onSelect(.mentions) }
                    .accessibilityIdentifier("im.message.mentions.toggle")
            }
            if display.canStartDirectCall {
                Divider()
                Button("语音通话", systemImage: "phone.fill") { onSelect(.audioCall) }
                    .accessibilityIdentifier("im.message.call.audio")
                Button("视频通话", systemImage: "video.fill") { onSelect(.videoCall) }
                    .accessibilityIdentifier("im.message.call.video")
            }
        } label: {
            Group {
                if display.isImporting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.primary)
                }
            }
            .frame(width: 52, height: 52)
            .background(
                Circle()
                    .fill(isHovering ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 52, height: 52, alignment: .center)
        .onHover { isHovering = $0 }
        .help("添加附件或提及成员")
        .accessibilityIdentifier("im.message.composer.options")
        .accessibilityLabel("消息附件与提及")
    }
}
#endif
