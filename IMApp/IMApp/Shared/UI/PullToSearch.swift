import SwiftUI

/// 只接受手指拖动期间的顶部越界量。到达阈值后留一点回收余量，避免松手时反复切换。
enum SearchPull: Equatable {
    case idle
    case dragging(CGFloat)
    case armed

    static let threshold: CGFloat = 64

    var distance: CGFloat {
        switch self {
        case .idle: 0
        case .dragging(let distance): distance
        case .armed: Self.threshold
        }
    }

    mutating func begin(topOffset: CGFloat) {
        // 从列表中间快速滑回顶部时，沿用正常的惯性滚动。
        self = topOffset <= 1 ? .dragging(0) : .idle
    }

    mutating func update(_ overscroll: CGFloat) {
        guard self != .idle else { return }
        let target = self == .armed ? Self.threshold - 10 : Self.threshold
        self = overscroll >= target ? .armed : .dragging(max(0, overscroll))
    }

    mutating func release() -> Bool {
        defer { self = .idle }
        return self == .armed
    }
}

/// 只挂到原始列表上，避免结果页的第二个滚动视图参与手势判断。
struct SearchPullObserver: ViewModifier {
    let enabled: Bool
    let present: () -> Void
    @State private var pull = SearchPull.idle
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        if #available(iOS 18, macOS 15, *) {
            content
                .scrollBounceBehavior(.always, axes: .vertical)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    min(SearchPull.threshold, max(0, -geometry.contentOffset.y - geometry.contentInsets.top))
                } action: { _, distance in
                    if enabled { pull.update(distance) }
                }
                .onScrollPhaseChange { old, new, context in
                    guard enabled, scenePhase == .active else { return }
                    if new == .interacting {
                        pull.begin(topOffset: context.geometry.contentOffset.y + context.geometry.contentInsets.top)
                    } else if old == .interacting && (new == .decelerating || new == .idle) {
                        let geometry = context.geometry
                        pull.update(-geometry.contentOffset.y - geometry.contentInsets.top)
                        if pull.release() { present() }
                    } else {
                        pull = .idle
                    }
                }
                .overlay(alignment: .top) {
                    if pull.distance > 0 {
                        SearchPullHint(pull: pull)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .sensoryFeedback(.impact(weight: .light), trigger: pull == .armed) { _, ready in ready }
                .onChange(of: enabled) { _, _ in pull = .idle }
                .onChange(of: scenePhase) { _, _ in pull = .idle }
                .onDisappear { pull = .idle }
        } else {
            content
        }
    }
}

private struct SearchPullHint: View {
    let pull: SearchPull
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let ready = pull == .armed
        let progress = pull.distance / SearchPull.threshold
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .scaleEffect(reduceMotion ? 1 : 0.82 + 0.18 * progress)
            Text(ready ? "松开搜索" : "下拉搜索")
                .contentTransition(.opacity)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(ready ? .primary : .secondary)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: ready)
        .frame(maxWidth: .infinity)
        .frame(height: pull.distance)
        .opacity(min(1, max(0, (pull.distance - 12) / 28)))
    }
}

/// 使用同一个列表承载滚动和搜索结果，切换时保留会话快照和联系人视口。
struct PullToSearch<Content: View, TrailingAccessory: View>: View {
    @Binding var text: String
    @Binding var isPresented: Bool
    let prompt: String
    let guidance: String
    let identifier: String
    @ViewBuilder let trailingAccessory: () -> TrailingAccessory
    @ViewBuilder let content: (SearchPullObserver) -> Content

    init(
        text: Binding<String>,
        isPresented: Binding<Bool>,
        prompt: String,
        guidance: String,
        identifier: String,
        @ViewBuilder trailingAccessory: @escaping () -> TrailingAccessory,
        @ViewBuilder content: @escaping (SearchPullObserver) -> Content
    ) {
        _text = text
        _isPresented = isPresented
        self.prompt = prompt
        self.guidance = guidance
        self.identifier = identifier
        self.trailingAccessory = trailingAccessory
        self.content = content
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl

    private var needsButton: Bool {
        #if os(iOS)
        if #available(iOS 18, *) { return voiceOver || switchControl }
        #endif
        return true
    }

    var body: some View {
        let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        #if os(iOS)
        let active = isPresented || !empty
        let showGuidance = active && empty
        #else
        let active = !empty
        #endif
        #if os(iOS)
        VStack(spacing: 0) {
            if active {
                InlineSearchBar(text: $text, isActive: $isPresented, prompt: prompt, identifier: identifier)
                    .transition(reduceMotion ? .opacity : .offset(y: -8).combined(with: .opacity))
            } else if needsButton {
                Button(prompt, systemImage: "magnifyingglass") { isPresented = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(identifier + ".open")
            }
            content(SearchPullObserver(enabled: !active) { isPresented = true })
                .opacity(showGuidance ? 0 : 1)
                .allowsHitTesting(!showGuidance)
                .accessibilityHidden(showGuidance)
                .overlay {
                    if showGuidance {
                        ContentUnavailableView(prompt, systemImage: "magnifyingglass", description: Text(guidance))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .pageSurface()
                            .transition(.opacity)
                    }
                }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: active)
        #else
        VStack(spacing: 0) {
            MacSidebarSearchBar(
                text: $text,
                prompt: prompt,
                identifier: identifier,
                trailingAccessory: trailingAccessory
            )
            content(SearchPullObserver(enabled: !active) { isPresented = true })
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: active)
        #endif
    }
}

extension PullToSearch where TrailingAccessory == EmptyView {
    init(
        text: Binding<String>,
        isPresented: Binding<Bool>,
        prompt: String,
        guidance: String,
        identifier: String,
        @ViewBuilder content: @escaping (SearchPullObserver) -> Content
    ) {
        self.init(
            text: text,
            isPresented: isPresented,
            prompt: prompt,
            guidance: guidance,
            identifier: identifier,
            trailingAccessory: { EmptyView() },
            content: content
        )
    }
}

#if os(macOS)
/// macOS 侧边栏与弹窗通用胶囊搜索栏：与 macOS 26 工具栏原生 `.searchable` 保持一致的 `36pt` 高度、
/// Liquid Glass 胶囊材质、字体与图标比例，无点击外框聚焦环，支持 `⌘F` 聚焦与 Esc 清空退出。
struct MacSidebarSearchBar<TrailingAccessory: View>: View {
    @Binding var text: String
    let prompt: String
    let identifier: String
    var backgroundColor: Color = VisualStyle.canvas
    var listensForGlobalShortcut: Bool = true
    let trailingAccessory: TrailingAccessory
    @FocusState private var isFocused: Bool

    init(
        text: Binding<String>,
        prompt: String,
        identifier: String,
        backgroundColor: Color = VisualStyle.canvas,
        listensForGlobalShortcut: Bool = true,
        @ViewBuilder trailingAccessory: () -> TrailingAccessory
    ) {
        _text = text
        self.prompt = prompt
        self.identifier = identifier
        self.backgroundColor = backgroundColor
        self.listensForGlobalShortcut = listensForGlobalShortcut
        self.trailingAccessory = trailingAccessory()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField(prompt, text: $text)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($isFocused)
                        .focusEffectDisabled()
                        .onExitCommand {
                            if !text.isEmpty { text = "" }
                            isFocused = false
                        }
                        .accessibilityIdentifier(identifier)
                    if !text.isEmpty {
                        Button {
                            text = ""
                            isFocused = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清除搜索")
                        .accessibilityIdentifier(identifier + ".clear")
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .contentShape(Capsule())
                .onTapGesture {
                    isFocused = true
                }
                .modifier(MacSearchBarCapsuleSurface())

                if TrailingAccessory.self != EmptyView.self {
                    trailingAccessory
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 10)
            Divider()
        }
        .background(backgroundColor, ignoresSafeAreaEdges: [])
        .onReceive(NotificationCenter.default.publisher(for: .imFocusInlineSearch)) { _ in
            if listensForGlobalShortcut {
                isFocused = true
            }
        }
    }
}

extension MacSidebarSearchBar where TrailingAccessory == EmptyView {
    init(
        text: Binding<String>,
        prompt: String,
        identifier: String,
        backgroundColor: Color = VisualStyle.canvas,
        listensForGlobalShortcut: Bool = true
    ) {
        self.init(
            text: text,
            prompt: prompt,
            identifier: identifier,
            backgroundColor: backgroundColor,
            listensForGlobalShortcut: listensForGlobalShortcut,
            trailingAccessory: { EmptyView() }
        )
    }
}

/// 与 `MacSidebarSearchBar` 同源的 `36pt` 胶囊表面，供搜索框右侧同行功能按钮复用。
/// macOS 26 侧边栏外层本身已是系统 `NSGlassEffectView`，内部改用单通道实底轻描边胶囊，
/// 避免在侧边栏滑动动画期间逐帧触发 `GlassEffect` / `SDFLayer` 与 `ViewGraph.invalidateTransform()` 级联重算。
struct MacSearchBarCapsuleSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(VisualStyle.surface, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
    }
}
#endif
