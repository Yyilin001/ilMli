import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Preserve an actual row's position even when prepending also evicts the window's tail.
/// For an aligned target, row.minY = anchor.y * (viewport.height - row.height).
struct ChatReadingAnchor {
    let id: String
    let alignment: UnitPoint
    let top: CGFloat

    static func capture(frames: [String: CGRect], height: CGFloat, retained: Set<String>) -> Self? {
        guard height > 0 else { return nil }
        let visible = frames.filter { retained.contains($0.key) && $0.value.maxY > 0 && $0.value.minY < height }
        let ordered = visible.sorted { $0.value.minY < $1.value.minY }
        for (id, frame) in ordered {
            let space = height - frame.height
            if abs(space) < 0.5 {
                if abs(frame.minY) < 1 { return .init(id: id, alignment: .top, top: frame.minY) }
            } else {
                let fraction = frame.minY / space
                if (0...1).contains(fraction) { return .init(id: id, alignment: .init(x: 0.5, y: fraction), top: frame.minY) }
            }
        }
        return ordered.first.map { .init(id: $0.key, alignment: .top, top: $0.value.minY) }
    }
}

/// Only the prefix is deferred while the user controls the scroll. A later projection
/// replaces the buffered window, including edits, withdrawals and pending acknowledgements.
struct ChatHistoryBuffer {
    private var held: [MessageTimelineRow]?

    mutating func stage(_ rows: [MessageTimelineRow], previousFirst: String?, deferPrefix: Bool)
        -> (rows: [MessageTimelineRow], prepending: Bool) {
        let count = previousFirst.flatMap { id in rows.firstIndex { $0.id == id } } ?? 0
        if deferPrefix && count > 0 {
            held = rows
            return (Array(rows.dropFirst(count)), false)
        }
        held = nil
        return (rows, count > 0)
    }

    mutating func deferWindow(_ rows: [MessageTimelineRow]) {
        held = rows
    }

    mutating func take() -> [MessageTimelineRow]? {
        defer { held = nil }
        return held
    }
}

/// Unified chat timeline container backed by native platform collection/table views:
/// - iOS / iPadOS (iOS 17+): non-inverted `UICollectionView` + `UIHostingConfiguration`
/// - macOS (macOS 15+): non-inverted `NSTableView` + `NSHostingView`
/// Both platforms execute the exact same 5-case `ChatTimelineStructuralUpdate` strategy
/// and reuse the pure SwiftUI `row` view builder.
struct ChatBottomDockAnimation: Equatable {
    var duration: Double = 0.28
    var token: UInt64 = 0
}

@MainActor
final class ChatBottomDockController {
    fileprivate var onStagePendingTrayHeight: ((_ height: CGFloat, _ dismissKeyboardAfterUpdate: Bool) -> Void)?

    /// 在键盘收起切换至自定义底槽前同步预置目标面板高度，并可选在 `trayHost.rootView`
    /// 完成真实面板内容渲染后于下一个 RunLoop（脱离 SwiftUI 禁用动画事务）自动收起键盘，
    /// 确保系统键盘以原生 `curve 7` 平滑过渡到目标面板（零空白闪现、零 duration=0 瞬移）。
    func stagePendingTrayHeight(_ height: CGFloat, dismissKeyboardAfterUpdate: Bool = false) {
        onStagePendingTrayHeight?(height, dismissKeyboardAfterUpdate)
    }
}

struct ChatTimelineScroll<Header: View, Row: View, Composer: View, BottomTray: View>: View {
    let snapshot: MessageTimelinePresentation.Snapshot
    let roomID: String
    @Binding var visibleMessage: VisibleConversationMessage?
    @State private var presentedRevision: UInt64 = 0
    let historical: Bool
    @Binding var focusedMessageID: String?
    @Binding var followsOwnSend: Bool
    let latestRequest: Int
    let canLoadOlder: Bool
    let loadOlder: @MainActor () async -> Void
    let canLoadNewer: Bool
    let loadNewer: @MainActor () async -> Void
    let bottomTrayHeight: CGFloat
    let bottomTrayContentHeight: CGFloat
    let keepsTrayVisible: Bool
    let isKeyboardTrackingEnabled: Bool
    let bottomTrayAnimation: ChatBottomDockAnimation
    let dockController: ChatBottomDockController?
    let onKeyboardMetricsChanged: @MainActor (_ isVisible: Bool, _ heightAboveSafeArea: CGFloat) -> Void
    let onKeyboardDidShow: @MainActor () -> Void
    let onInteractWithTimeline: @MainActor () -> Void
    private let header: Header
    private let row: (MessageTimelineRow) -> Row
    private let composer: Composer
    private let bottomTray: BottomTray

    @State private var hasInitialWindow = false
    @State private var model = MessageTimelinePresentation()
    @State private var historyRequest = 0
    @State private var newerHistoryRequest = 0
    @State private var ownSendScrollRequest = 0
    @State private var composerHeight: CGFloat = 0

    init(
        snapshot: MessageTimelinePresentation.Snapshot,
        roomID: String,
        visibleMessage: Binding<VisibleConversationMessage?>,
        historical: Bool,
        focusedMessageID: Binding<String?>,
        followsOwnSend: Binding<Bool>,
        latestRequest: Int,
        canLoadOlder: Bool,
        loadOlder: @escaping @MainActor () async -> Void,
        canLoadNewer: Bool = false,
        loadNewer: @escaping @MainActor () async -> Void = {},
        bottomTrayHeight: CGFloat = 0,
        bottomTrayContentHeight: CGFloat = 0,
        keepsTrayVisible: Bool = false,
        isKeyboardTrackingEnabled: Bool = true,
        bottomTrayAnimation: ChatBottomDockAnimation = .init(),
        dockController: ChatBottomDockController? = nil,
        onKeyboardMetricsChanged: @escaping @MainActor (_ isVisible: Bool, _ heightAboveSafeArea: CGFloat) -> Void = { _, _ in },
        onKeyboardDidShow: @escaping @MainActor () -> Void = {},
        onInteractWithTimeline: @escaping @MainActor () -> Void = {},
        @ViewBuilder header: () -> Header,
        @ViewBuilder row: @escaping (MessageTimelineRow) -> Row,
        @ViewBuilder composer: () -> Composer,
        @ViewBuilder bottomTray: () -> BottomTray = { EmptyView() }
    ) {
        self.snapshot = snapshot
        self.roomID = roomID
        _visibleMessage = visibleMessage
        self.historical = historical
        _focusedMessageID = focusedMessageID
        _followsOwnSend = followsOwnSend
        self.latestRequest = latestRequest
        self.canLoadOlder = canLoadOlder
        self.loadOlder = loadOlder
        self.canLoadNewer = canLoadNewer
        self.loadNewer = loadNewer
        self.bottomTrayHeight = bottomTrayHeight
        self.bottomTrayContentHeight = bottomTrayContentHeight
        self.keepsTrayVisible = keepsTrayVisible
        self.isKeyboardTrackingEnabled = isKeyboardTrackingEnabled
        self.bottomTrayAnimation = bottomTrayAnimation
        self.dockController = dockController
        self.onKeyboardMetricsChanged = onKeyboardMetricsChanged
        self.onKeyboardDidShow = onKeyboardDidShow
        self.onInteractWithTimeline = onInteractWithTimeline
        self.header = header()
        self.row = row
        self.composer = composer()
        self.bottomTray = bottomTray()
    }

    private var composerContainer: some View {
        VStack(spacing: 4) {
            if model.hasInvalidSnapshot {
                Text("消息列表暂时无法更新，请刷新重试。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            }
            composer
        }
    }

    var body: some View {
        #if os(iOS)
        Group {
            if hasInitialWindow {
                NativeChatTimelineView(
                    rowIDs: model.rowIDs,
                    roomID: roomID,
                    revision: presentedRevision,
                    visibleMessage: $visibleMessage,
                    model: model,
                    historical: historical,
                    focusedMessageID: $focusedMessageID,
                    ownSendScrollRequest: ownSendScrollRequest,
                    latestRequest: latestRequest,
                    canLoadOlder: canLoadOlder,
                    canLoadNewer: canLoadNewer,
                    historyRequest: $historyRequest,
                    newerHistoryRequest: $newerHistoryRequest,
                    bottomTrayHeight: bottomTrayHeight,
                    bottomTrayContentHeight: bottomTrayContentHeight,
                    keepsTrayVisible: keepsTrayVisible,
                    isKeyboardTrackingEnabled: isKeyboardTrackingEnabled,
                    bottomTrayAnimation: bottomTrayAnimation,
                    dockController: dockController,
                    onKeyboardMetricsChanged: onKeyboardMetricsChanged,
                    onKeyboardDidShow: onKeyboardDidShow,
                    onInteractWithTimeline: onInteractWithTimeline,
                    header: header,
                    row: row,
                    composer: AnyView(composerContainer),
                    bottomTray: AnyView(bottomTray)
                )
                .ignoresSafeArea(.all, edges: .vertical)
                .accessibilityIdentifier("im.message.list")
            } else {
                Color.clear
            }
        }
        .onChange(of: snapshot, initial: true) { _, next in
            defer { hasInitialWindow = true }
            guard let rows = model.prepare(next.timeline, pending: next.pending) else { return }
            model.publish(rows)
            presentedRevision = next.revision
        }
        .onChange(of: followsOwnSend) { _, shouldFollow in
            if shouldFollow && !historical {
                ownSendScrollRequest &+= 1
                followsOwnSend = false
            }
        }
        .task(id: historyRequest) {
            if historyRequest > 0 { await loadOlder() }
        }
        .task(id: newerHistoryRequest) {
            if newerHistoryRequest > 0 { await loadNewer() }
        }
        .onDisappear {
            historyRequest = 0
            newerHistoryRequest = 0
        }
        #else
        Group {
            if hasInitialWindow {
                if model.rowIDs.isEmpty, canLoadOlder {
                    header
                } else if model.rowIDs.isEmpty {
                    ConversationEmptyState(
                        title: "暂无消息",
                        symbol: "bubble",
                        description: "发送第一条消息，开始会话。"
                    )
                    .label
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(24)
                    .contentShape(Rectangle())
                    .onTapGesture { onInteractWithTimeline() }
                } else {
                    NativeChatTimelineView(
                        rowIDs: model.rowIDs,
                        roomID: roomID,
                        revision: presentedRevision,
                        visibleMessage: $visibleMessage,
                        model: model,
                        historical: historical,
                        focusedMessageID: $focusedMessageID,
                        ownSendScrollRequest: ownSendScrollRequest,
                        latestRequest: latestRequest,
                        canLoadOlder: canLoadOlder,
                        canLoadNewer: canLoadNewer,
                        historyRequest: $historyRequest,
                        newerHistoryRequest: $newerHistoryRequest,
                        composerHeight: composerHeight + bottomTrayHeight,
                        bottomTrayAnimation: bottomTrayAnimation,
                        onInteractWithTimeline: onInteractWithTimeline,
                        header: header,
                        row: row
                    )
                    .ignoresSafeArea(.container, edges: .vertical)
                    .floatingComposerScrollEdge()
                    .accessibilityIdentifier("im.message.list")
                }
            } else {
                Color.clear
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                composerContainer
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        if abs(composerHeight - height) > 0.5 {
                            composerHeight = height
                        }
                    }
                bottomTray
            }
        }
        .onChange(of: snapshot, initial: true) { _, next in
            defer { hasInitialWindow = true }
            guard let rows = model.prepare(next.timeline, pending: next.pending) else { return }
            model.publish(rows)
            presentedRevision = next.revision
        }
        .onChange(of: followsOwnSend) { _, shouldFollow in
            if shouldFollow && !historical {
                ownSendScrollRequest &+= 1
                followsOwnSend = false
            }
        }
        .task(id: historyRequest) {
            if historyRequest > 0 { await loadOlder() }
        }
        .task(id: newerHistoryRequest) {
            if newerHistoryRequest > 0 { await loadNewer() }
        }
        .onDisappear {
            historyRequest = 0
            newerHistoryRequest = 0
        }
        #endif
    }
}

/// 仅观察单个 `MessageRowNode` 的行包装器，确保单条消息内容更新不触发列表结构重算。
private struct ChatObservedTimelineCell<Row: View>: View {
    let rowID: String
    let model: MessageTimelinePresentation
    let row: (MessageTimelineRow) -> Row

    var body: some View {
        if let node = model.rowNode(for: rowID) {
            ChatObservedTimelineCellContent(node: node, row: row)
                .id(rowID)
        }
    }
}

private struct ChatObservedTimelineCellContent<Row: View>: View {
    let node: MessageRowNode
    let row: (MessageTimelineRow) -> Row

    var body: some View {
        row(node.row)
    }
}

private func resolvedFocusRowID(for focusedMessageID: String?, in rows: [MessageTimelineRow]) -> String? {
    guard let focusedMessageID else { return nil }
    return rows.first(where: {
        if case .committed(.message(let message, _)) = $0 { return message.id == focusedMessageID }
        return false
    })?.id
}

// MARK: - iOS / iPadOS (UICollectionView + UIHostingConfiguration)

#if canImport(UIKit)

private final class TimelineCollectionView: UICollectionView {
    var onLayoutMetricsChanged: (() -> Void)?
    var onSafeAreaInsetsChanged: (() -> Void)?
    private var lastBoundsSize: CGSize = .zero
    private var lastContentHeight: CGFloat = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        let boundsChanged = abs(bounds.size.height - lastBoundsSize.height) > 1
            || abs(bounds.size.width - lastBoundsSize.width) > 1
        let contentChanged = abs(contentSize.height - lastContentHeight) > 1
        if boundsChanged || contentChanged {
            lastBoundsSize = bounds.size
            lastContentHeight = contentSize.height
            onLayoutMetricsChanged?()
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        onSafeAreaInsetsChanged?()
    }

    override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        onLayoutMetricsChanged?()
    }
}

private final class ComposerHostingController: UIHostingController<AnyView> {
    var onHeightChanged: (() -> Void)?
    private var lastReportedHeight: CGFloat = 0

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let height = view.bounds.height
        if height > 0 && abs(height - lastReportedHeight) > 0.5 {
            lastReportedHeight = height
            onHeightChanged?()
        }
    }
}

private final class TimelineCollectionViewController: UIViewController {
    let collectionView: TimelineCollectionView
    let composerHost: ComposerHostingController
    let trayContainerView: UIView
    let trayHost: UIHostingController<AnyView>
    let emptyStateHost: UIHostingController<AnyView>
    var composerBottomConstraint: NSLayoutConstraint!
    var trayHeightConstraint: NSLayoutConstraint!

    var onGeometryInvalidated: (() -> Void)?
    var onComposerHeightChanged: (() -> Void)?
    var onKeyboardWillChangeFrame: ((Notification) -> Void)?
    var onKeyboardWillHide: ((Notification) -> Void)?
    var onKeyboardDidShow: (() -> Void)?

    /// 物理窗口底部安全区（Face ID 机型恒定 34pt），不受瞬态 TabBar 或 ignoresSafeArea 影响。
    var baseBottomSafeArea: CGFloat {
        view.window?.safeAreaInsets.bottom ?? view.safeAreaInsets.bottom
    }

    init(
        collectionView: TimelineCollectionView,
        composer: AnyView,
        bottomTray: AnyView,
        emptyState: AnyView
    ) {
        self.collectionView = collectionView
        self.composerHost = ComposerHostingController(rootView: composer)
        self.trayContainerView = UIView()
        self.trayHost = UIHostingController(rootView: bottomTray)
        self.emptyStateHost = UIHostingController(rootView: emptyState)
        super.init(nibName: nil, bundle: nil)
        self.composerHost.onHeightChanged = { [weak self] in
            self?.onComposerHeightChanged?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        // 1. 全屏消息列表（穿透顶部导航栏和底部悬浮玻璃输入栏）
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        // 2. 悬浮输入框宿主（自动按 SwiftUI intrinsicContentSize 伸缩高度，底部由 UIKit 约束同步键盘）
        addChild(composerHost)
        composerHost.sizingOptions = [.intrinsicContentSize]
        composerHost.safeAreaRegions = []
        composerHost.view.backgroundColor = .clear
        composerHost.view.isOpaque = false
        composerHost.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(composerHost.view)
        composerHost.didMove(toParent: self)

        composerBottomConstraint = composerHost.view.bottomAnchor.constraint(
            equalTo: view.bottomAnchor,
            constant: 0
        )
        NSLayoutConstraint.activate([
            composerHost.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            composerHost.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            composerBottomConstraint
        ])

        // 3. 底部自定义面板容器（紧贴输入框下方并延展至屏幕物理底边，随 composerBottomConstraint 同帧滑动）
        trayContainerView.backgroundColor = .secondarySystemGroupedBackground
        trayContainerView.clipsToBounds = true
        trayContainerView.isHidden = true
        trayContainerView.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(trayContainerView, belowSubview: composerHost.view)

        NSLayoutConstraint.activate([
            trayContainerView.topAnchor.constraint(equalTo: composerHost.view.bottomAnchor),
            trayContainerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            trayContainerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            trayContainerView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        addChild(trayHost)
        trayHost.safeAreaRegions = []
        trayHost.view.backgroundColor = .clear
        trayHost.view.isOpaque = false
        trayHost.view.translatesAutoresizingMaskIntoConstraints = false
        trayContainerView.addSubview(trayHost.view)
        trayHost.didMove(toParent: self)

        trayHeightConstraint = trayHost.view.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            trayHost.view.topAnchor.constraint(equalTo: trayContainerView.topAnchor),
            trayHost.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            trayHost.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            trayHeightConstraint
        ])

        // 4. 空态背景视图
        emptyStateHost.view.backgroundColor = .clear
        emptyStateHost.view.isOpaque = false

        // 5. 同步监听系统键盘通知（与 UIKeyboard 处于同一 RunLoop & CATransaction，0 帧延迟）
        let center = NotificationCenter.default
        center.addObserver(
            self,
            selector: #selector(handleKeyboardWillChangeFrame(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(handleKeyboardWillHide(_:)),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(handleKeyboardDidShow(_:)),
            name: UIResponder.keyboardDidShowNotification,
            object: nil
        )
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        onGeometryInvalidated?()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        onGeometryInvalidated?()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        onGeometryInvalidated?()
    }

    @objc private func handleKeyboardWillChangeFrame(_ notification: Notification) {
        onKeyboardWillChangeFrame?(notification)
    }

    @objc private func handleKeyboardWillHide(_ notification: Notification) {
        onKeyboardWillHide?(notification)
    }

    @objc private func handleKeyboardDidShow(_ notification: Notification) {
        onKeyboardDidShow?()
    }
}

private struct NativeChatTimelineView<Header: View, Row: View>: UIViewControllerRepresentable {
    let rowIDs: [String]
    let roomID: String
    let revision: UInt64
    @Binding var visibleMessage: VisibleConversationMessage?
    let model: MessageTimelinePresentation
    let historical: Bool
    @Binding var focusedMessageID: String?
    let ownSendScrollRequest: Int
    let latestRequest: Int
    let canLoadOlder: Bool
    let canLoadNewer: Bool
    @Binding var historyRequest: Int
    @Binding var newerHistoryRequest: Int
    let bottomTrayHeight: CGFloat
    let bottomTrayContentHeight: CGFloat
    let keepsTrayVisible: Bool
    let isKeyboardTrackingEnabled: Bool
    let bottomTrayAnimation: ChatBottomDockAnimation
    let dockController: ChatBottomDockController?
    let onKeyboardMetricsChanged: @MainActor (_ isVisible: Bool, _ heightAboveSafeArea: CGFloat) -> Void
    let onKeyboardDidShow: @MainActor () -> Void
    let onInteractWithTimeline: @MainActor () -> Void
    let header: Header
    let row: (MessageTimelineRow) -> Row
    let composer: AnyView
    let bottomTray: AnyView

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> TimelineCollectionViewController {
        let layout = Self.makeLayout()
        let collectionView = TimelineCollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.keyboardDismissMode = .interactive
        collectionView.contentInsetAdjustmentBehavior = .automatic
        if #available(iOS 26.0, *) {
            collectionView.bottomEdgeEffect.isHidden = true
        }
        collectionView.accessibilityIdentifier = "im.message.list"
        collectionView.dataSource = context.coordinator
        collectionView.delegate = context.coordinator
        collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: Coordinator.headerReuseID)
        collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: Coordinator.rowReuseID)

        let dismissTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTimelineTap))
        dismissTap.cancelsTouchesInView = false
        dismissTap.delaysTouchesBegan = false
        dismissTap.delaysTouchesEnded = false
        dismissTap.delegate = context.coordinator
        collectionView.addGestureRecognizer(dismissTap)

        let emptyState = AnyView(
            ConversationEmptyState(
                title: "暂无消息",
                symbol: "bubble",
                description: "发送第一条消息，开始会话。"
            )
            .label
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
            .contentShape(Rectangle())
            .onTapGesture { [weak coordinator = context.coordinator] in
                coordinator?.parent.onInteractWithTimeline()
            }
        )

        let isCompactHeight = context.environment.isCompactHeightWindow
        let controller = TimelineCollectionViewController(
            collectionView: collectionView,
            composer: AnyView(composer.environment(\.isCompactHeightWindow, isCompactHeight)),
            bottomTray: AnyView(bottomTray.environment(\.isCompactHeightWindow, isCompactHeight)),
            emptyState: emptyState
        )
        context.coordinator.attach(controller: controller, collectionView: collectionView)
        return controller
    }

    func updateUIViewController(_ uiViewController: TimelineCollectionViewController, context: Context) {
        context.coordinator.update(parent: self, controller: uiViewController, context: context)
    }

    static func dismantleUIViewController(_ uiViewController: TimelineCollectionViewController, coordinator: Coordinator) {
        coordinator.detach(controller: uiViewController)
    }

    private static func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { _, _ in
            let itemSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .estimated(72)
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            let group = NSCollectionLayoutGroup.vertical(layoutSize: itemSize, subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 0
            return section
        }
    }

    @MainActor
    final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
        static var headerReuseID: String { "chat.timeline.header" }
        static var rowReuseID: String { "chat.timeline.row" }

        var parent: NativeChatTimelineView
        weak var controller: TimelineCollectionViewController?
        weak var collectionView: TimelineCollectionView?
        let zoom = MessageZoomPresenter()

        private func zoomSource(for key: MessageZoomID) -> UIView? {
            guard let collectionView, key.roomID == parent.roomID, parent.model.contains(key) else { return nil }
            let viewport = collectionView.bounds.inset(by: collectionView.adjustedContentInset)
            for path in collectionView.indexPathsForVisibleItems where path.section == 1 {
                guard displayedRowIDs.indices.contains(path.item), displayedRowIDs[path.item] == key.rowID,
                      let cell = collectionView.cellForItem(at: path), !cell.isHidden,
                      let anchor = MessageZoomAnchorView.find(key, in: cell.contentView),
                      viewport.intersects(anchor.convert(anchor.bounds, to: collectionView)) else { continue }
                return anchor
            }
            return nil
        }

        private static var bottomPinTolerance: CGFloat { 16 }

        private var displayedRowIDs: [String] = []
        private var hasCompletedInitialScroll = false
        private var followsTail = true
        private var lastObservedOffsetY: CGFloat = 0
        private var suppressScrollCallbacks = false
        private var isAnimatingBottomAppend = false
        private var appendAnimationGeneration: UInt64 = 0
        private var isAnimatingComposerInset = false
        private var composerInsetGeneration: UInt64 = 0
        private var isApplyingDockTransition = false
        private var hasSyncedInitialGeometry = false
        private var pendingKeyboardDismissAfterTrayRender = false
        private var keyboardOverlapFromBottom: CGFloat = 0
        private var activeTrayHeight: CGFloat = 0
        private var keepsTrayVisible = false
        private var pendingEntranceRowIDs: Set<String> = []
        private var lastLatestRequest = 0
        private var lastOwnSendScrollRequest = 0
        private var lastFocusedRowID: String?
        private var didTriggerNearTop = false
        private var didTriggerNearBottom = false
        private var visibilityUpdate: Task<Void, Never>?

        func attach(controller: TimelineCollectionViewController, collectionView: TimelineCollectionView) {
            self.controller = controller
            self.collectionView = collectionView
            self.zoom.owner = controller
            collectionView.onLayoutMetricsChanged = { [weak self] in
                self?.handleLayoutMetricsChanged()
            }
            collectionView.onSafeAreaInsetsChanged = { [weak self] in
                self?.reconcileGeometryIfIdle(animateComposerResize: false)
            }
            controller.onGeometryInvalidated = { [weak self] in
                self?.reconcileGeometryIfIdle(animateComposerResize: false)
            }
            controller.onComposerHeightChanged = { [weak self] in
                self?.reconcileGeometryIfIdle(animateComposerResize: true)
            }
            controller.onKeyboardWillChangeFrame = { [weak self] notification in
                self?.handleKeyboardNotification(notification, isHide: false)
            }
            controller.onKeyboardWillHide = { [weak self] notification in
                self?.handleKeyboardNotification(notification, isHide: true)
            }
            controller.onKeyboardDidShow = { [weak self] in
                self?.handleKeyboardDidShow()
            }
            bindDockController(parent.dockController)
        }

        func detach(controller: TimelineCollectionViewController) {
            zoom.detach()
            parent.dockController?.onStagePendingTrayHeight = nil
            controller.onGeometryInvalidated = nil
            controller.onComposerHeightChanged = nil
            controller.onKeyboardWillChangeFrame = nil
            controller.onKeyboardWillHide = nil
            controller.onKeyboardDidShow = nil
            let collectionView = controller.collectionView
            collectionView.onLayoutMetricsChanged = nil
            collectionView.onSafeAreaInsetsChanged = nil
            collectionView.dataSource = nil
            collectionView.delegate = nil
            cancelVisibilityUpdate()
            self.collectionView = nil
            self.controller = nil
        }

        private func bindDockController(_ dockController: ChatBottomDockController?) {
            dockController?.onStagePendingTrayHeight = { [weak self] height, dismissAfterUpdate in
                self?.stagePendingTrayHeight(height, dismissKeyboardAfterUpdate: dismissAfterUpdate)
            }
        }

        private func stagePendingTrayHeight(_ height: CGFloat, dismissKeyboardAfterUpdate: Bool) {
            activeTrayHeight = height
            if height > 0 {
                keepsTrayVisible = true
                controller?.trayHeightConstraint.constant = height
                controller?.trayContainerView.isHidden = false
            }
            if dismissKeyboardAfterUpdate {
                pendingKeyboardDismissAfterTrayRender = true
            }
        }

        func cancelVisibilityUpdate() {
            visibilityUpdate?.cancel()
            visibilityUpdate = nil
        }

        // The hosting cells can be prefetched. Read UIKit's actual viewport after the
        // current layout / anchor restoration, excluding the composer and top bar.
        private func scheduleVisibilityUpdate() {
            guard visibilityUpdate == nil else { return }
            visibilityUpdate = Task { @MainActor [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.visibilityUpdate = nil
                guard let view = self.collectionView, view.window != nil, self.hasCompletedInitialScroll else { return }
                let viewport = view.bounds.inset(by: view.adjustedContentInset)
                var visible: VisibleConversationMessage?
                for path in view.indexPathsForVisibleItems.sorted(by: >) where path.section == 1 {
                    guard self.displayedRowIDs.indices.contains(path.item), self.parent.model.rows.indices.contains(path.item),
                          let rect = view.layoutAttributesForItem(at: path)?.frame,
                          rect.intersection(viewport).height >= min(24, rect.height),
                          self.parent.model.rows[path.item].id == self.displayedRowIDs[path.item],
                          case .committed(.message(let message, _)) = self.parent.model.rows[path.item] else { continue }
                    visible = .init(roomID: self.parent.roomID, timelineRevision: self.parent.revision, messageID: message.id)
                    break
                }
                if self.parent.visibleMessage != visible { self.parent.visibleMessage = visible }
            }
        }

        init(parent: NativeChatTimelineView) {
            self.parent = parent
            self.lastLatestRequest = parent.latestRequest
            self.lastOwnSendScrollRequest = parent.ownSendScrollRequest
            super.init()
            zoom.source = { [weak self] key in self?.zoomSource(for: key) }
        }

        func update(
            parent: NativeChatTimelineView,
            controller: TimelineCollectionViewController,
            context: Context
        ) {
            let wasCanLoadOlder = self.parent.canLoadOlder
            let previousRoomID = self.parent.roomID
            self.parent = parent
            if !wasCanLoadOlder && parent.canLoadOlder {
                didTriggerNearTop = false
            }
            bindDockController(parent.dockController)
            zoom.revalidate(in: parent.roomID, model: parent.model)
            guard let collectionView else { return }

            let isCompactHeight = context.environment.isCompactHeightWindow
            controller.composerHost.rootView = AnyView(
                parent.composer.environment(\.isCompactHeightWindow, isCompactHeight)
            )
            if parent.bottomTrayHeight > 0 || parent.keepsTrayVisible {
                controller.trayHost.rootView = AnyView(
                    parent.bottomTray.environment(\.isCompactHeightWindow, isCompactHeight)
                )
            }

            if pendingKeyboardDismissAfterTrayRender {
                pendingKeyboardDismissAfterTrayRender = false
                if parent.bottomTrayHeight > 0 {
                    controller.trayContainerView.layoutIfNeeded()
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.activeTrayHeight > 0 else { return }
                        KeyboardDismissal.dismiss()
                    }
                }
            }

            if parent.rowIDs.isEmpty && !parent.canLoadOlder {
                if collectionView.backgroundView !== controller.emptyStateHost.view {
                    collectionView.backgroundView = controller.emptyStateHost.view
                }
            } else if collectionView.backgroundView != nil {
                collectionView.backgroundView = nil
            }

            if previousRoomID != parent.roomID {
                displayedRowIDs = []
                hasCompletedInitialScroll = false
                followsTail = !parent.historical
                lastObservedOffsetY = 0
                lastFocusedRowID = nil
                didTriggerNearTop = false
                didTriggerNearBottom = false
                appendAnimationGeneration &+= 1
                isAnimatingBottomAppend = false
                pendingEntranceRowIDs.removeAll()
                activeTrayHeight = parent.bottomTrayHeight
                keepsTrayVisible = parent.keepsTrayVisible
                hasSyncedInitialGeometry = false
                if activeTrayHeight <= 0 && !keepsTrayVisible {
                    controller.trayContainerView.isHidden = true
                }
                performDockTransition(duration: 0, keyboardCurveRaw: nil, animated: false)
            } else {
                syncTrayStateFromSwiftUI(controller: controller)
            }

            defer { scheduleVisibilityUpdate() }
            let nextRowIDs = parent.rowIDs
            let structuralUpdate = ChatTimelineStructuralUpdate.classify(
                previous: displayedRowIDs,
                next: nextRowIDs,
                hasCompletedInitialScroll: hasCompletedInitialScroll,
                isHistoricalMode: parent.historical || parent.focusedMessageID != nil
            )

            applyStructuralUpdate(structuralUpdate, nextRowIDs: nextRowIDs, in: collectionView)

            if parent.latestRequest != lastLatestRequest {
                lastLatestRequest = parent.latestRequest
                followsTail = true
                scrollToBottom(in: collectionView, animated: true)
            } else if parent.ownSendScrollRequest != lastOwnSendScrollRequest {
                lastOwnSendScrollRequest = parent.ownSendScrollRequest
                if !parent.historical {
                    followsTail = true
                    scrollToBottom(in: collectionView, animated: true)
                }
            }

            if let targetRowID = resolvedFocusRowID(for: parent.focusedMessageID, in: parent.model.rows),
               targetRowID != lastFocusedRowID,
               let idx = displayedRowIDs.firstIndex(of: targetRowID)
            {
                lastFocusedRowID = targetRowID
                followsTail = false
                scrollToMessage(at: idx, in: collectionView)
            } else if parent.focusedMessageID == nil {
                lastFocusedRowID = nil
            }
        }

        /// 单一真相公式：输入框底边距离容器物理底边的目标偏移。
        private func desiredDockBottomOffset(for controller: TimelineCollectionViewController) -> CGFloat {
            let baseBottom = controller.baseBottomSafeArea
            let trayTotal: CGFloat = activeTrayHeight > 0 ? activeTrayHeight + baseBottom : 0
            return max(keyboardOverlapFromBottom, trayTotal, baseBottom)
        }

        /// 单一几何真相公式：让 `collectionView.adjustedContentInset.bottom` 精确等于
        /// `dockOffset + composerHeight`（无论 `collectionView.safeAreaInsets.bottom` 为 0 或 34）。
        private func desiredCollectionBottomInset(
            dockOffset: CGFloat,
            composerHeight: CGFloat,
            collectionView: UICollectionView
        ) -> CGFloat {
            max(0, dockOffset + composerHeight - collectionView.safeAreaInsets.bottom)
        }

        private func syncTrayStateFromSwiftUI(controller: TimelineCollectionViewController) {
            let nextTrayHeight = parent.bottomTrayHeight
            let nextKeepsVisible = parent.keepsTrayVisible
            let heightChanged = abs(nextTrayHeight - activeTrayHeight) > 0.5

            if nextTrayHeight > 0 {
                let targetContentHeight = max(parent.bottomTrayContentHeight, nextTrayHeight)
                if abs(controller.trayHeightConstraint.constant - targetContentHeight) > 0.5 {
                    controller.trayHeightConstraint.constant = targetContentHeight
                }
                controller.trayContainerView.isHidden = false
            }

            if heightChanged {
                activeTrayHeight = nextTrayHeight
                keepsTrayVisible = nextKeepsVisible
                performDockTransition(
                    duration: parent.bottomTrayAnimation.duration,
                    keyboardCurveRaw: nil,
                    animated: hasSyncedInitialGeometry
                )
            } else {
                keepsTrayVisible = nextKeepsVisible
                if activeTrayHeight <= 0 && !keepsTrayVisible && !isAnimatingComposerInset {
                    controller.trayContainerView.isHidden = true
                }
            }
        }

        /// 被动几何校准（非重入、不调用 `view.layoutIfNeeded()`）：
        /// 统一承接首次进页、SwiftUI 输入框自测高（多行输入 / 116pt 预览条 / 回复条）、
        /// TabBar 隐藏后 safeArea 变化与屏幕旋转，彻底消除状态缓存漂移。
        private func reconcileGeometryIfIdle(animateComposerResize: Bool) {
            guard !isApplyingDockTransition,
                  let controller,
                  let collectionView,
                  let view = controller.viewIfLoaded,
                  view.bounds.height > 0 else {
                return
            }

            let targetOffset = desiredDockBottomOffset(for: controller)
            let composerHeight = controller.composerHost.view.bounds.height

            // 动画进行中仅同步 composer 自身高度变化导致的 inset，绝不打断正在运行的 curve 7 / spring 动画。
            if isAnimatingComposerInset {
                guard animateComposerResize, composerHeight > 0 else { return }
                let targetInset = desiredCollectionBottomInset(
                    dockOffset: targetOffset,
                    composerHeight: composerHeight,
                    collectionView: collectionView
                )
                if abs(collectionView.contentInset.bottom - targetInset) > 0.5 {
                    withoutScrollCallbacks {
                        collectionView.contentInset.bottom = targetInset
                        collectionView.verticalScrollIndicatorInsets.bottom = targetInset
                    }
                }
                return
            }

            // 1. 若底槽约束尚未对齐（例如 window 刚挂载从 0 -> 34pt 或旋转），直接更新约束。
            if abs(controller.composerBottomConstraint.constant + targetOffset) > 0.5 {
                controller.composerBottomConstraint.constant = -targetOffset
            }

            // 2. composerHost 尚未完成首次测高前绝不写脏 inset；测出真实高度后按几何真值同步。
            guard composerHeight > 0 else { return }
            let targetInset = desiredCollectionBottomInset(
                dockOffset: targetOffset,
                composerHeight: composerHeight,
                collectionView: collectionView
            )
            let insetChanged = abs(collectionView.contentInset.bottom - targetInset) > 0.5
            let wasSyncedBefore = hasSyncedInitialGeometry
            hasSyncedInitialGeometry = true

            guard insetChanged else { return }

            let wasNearBottom = followsTail || distanceFromBottom(in: collectionView) <= Self.bottomPinTolerance
            let previousOffset = collectionView.contentOffset
            let shouldFollowTail = hasCompletedInitialScroll
                && !displayedRowIDs.isEmpty
                && !collectionView.isDragging
                && !collectionView.isDecelerating
                && wasNearBottom
                && !parent.historical
                && parent.focusedMessageID == nil

            if animateComposerResize && wasSyncedBefore && shouldFollowTail {
                var targetY = previousOffset.y
                withoutScrollCallbacks {
                    UIView.performWithoutAnimation {
                        collectionView.contentInset.bottom = targetInset
                        collectionView.verticalScrollIndicatorInsets.bottom = targetInset
                        collectionView.layoutIfNeeded()
                        targetY = self.maxScrollOffsetY(in: collectionView)
                        collectionView.contentOffset = previousOffset
                    }
                }
                guard abs(targetY - previousOffset.y) > 0.5 else { return }
                UIView.animate(
                    withDuration: 0.20,
                    delay: 0,
                    options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]
                ) {
                    self.withoutScrollCallbacks {
                        collectionView.contentOffset = CGPoint(x: previousOffset.x, y: targetY)
                    }
                }
            } else {
                withoutScrollCallbacks {
                    UIView.performWithoutAnimation {
                        collectionView.contentInset.bottom = targetInset
                        collectionView.verticalScrollIndicatorInsets.bottom = targetInset
                        collectionView.layoutIfNeeded()
                        if shouldFollowTail {
                            let targetY = self.maxScrollOffsetY(in: collectionView)
                            collectionView.contentOffset = CGPoint(x: previousOffset.x, y: targetY)
                        } else if hasCompletedInitialScroll && !displayedRowIDs.isEmpty && !collectionView.isDragging {
                            let minY = -collectionView.adjustedContentInset.top
                            let maxY = self.maxScrollOffsetY(in: collectionView)
                            let clampedY = min(max(previousOffset.y, minY), maxY)
                            if abs(clampedY - previousOffset.y) > 0.5 {
                                collectionView.contentOffset = CGPoint(x: previousOffset.x, y: clampedY)
                            }
                        }
                    }
                }
            }
        }

        private func handleKeyboardNotification(_ notification: Notification, isHide: Bool) {
            guard parent.isKeyboardTrackingEnabled,
                  let controller,
                  let view = controller.viewIfLoaded,
                  let window = view.window,
                  window.isKeyWindow,
                  controller.presentedViewController == nil,
                  window.rootViewController?.presentedViewController == nil else {
                return
            }

            let userInfo = notification.userInfo
            let duration = (userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            let curveRaw = (userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt) ?? 7

            let nextOverlap: CGFloat
            if isHide {
                nextOverlap = 0
            } else if let endFrame = userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                let kbInView = view.convert(endFrame, from: window.screen.coordinateSpace)
                let isDocked = kbInView.height > 0 && kbInView.maxY >= view.bounds.maxY - 2
                nextOverlap = isDocked ? max(0, view.bounds.maxY - kbInView.minY) : 0
            } else {
                return
            }

            // 若同帧的 keyboardWillChangeFrame 已将键盘重叠归零并启动了收起动画，
            // 紧随其后的 keyboardWillHide 绝不二次重入 performDockTransition（防止叠加 curve 7 弹簧过冲）。
            if isHide && keyboardOverlapFromBottom <= 0.5 && isAnimatingComposerInset {
                return
            }

            let baseBottom = controller.baseBottomSafeArea
            let heightAboveSafeArea = max(0, nextOverlap - baseBottom)
            let isKeyboardVisible = heightAboveSafeArea > 1
            let wasKeyboardVisible = keyboardOverlapFromBottom > baseBottom + 1

            if isKeyboardVisible && !wasKeyboardVisible && activeTrayHeight > 0 {
                // 从底部自定义面板直接拉起键盘：保持面板藏在键盘背后直到 didShow，零闪烁
                keepsTrayVisible = true
                activeTrayHeight = 0
            } else if !isKeyboardVisible && activeTrayHeight <= 0 {
                keepsTrayVisible = false
            }

            keyboardOverlapFromBottom = nextOverlap

            // 在键盘通知的同一帧、同一 CATransaction 中使用 UIKit 原生键盘 curve (7) 同步推进输入框与列表
            performDockTransition(
                duration: duration,
                keyboardCurveRaw: duration > 0.001 ? curveRaw : nil,
                animated: duration > 0.001
            )

            parent.onKeyboardMetricsChanged(isKeyboardVisible, heightAboveSafeArea)
        }

        private func handleKeyboardDidShow() {
            guard parent.isKeyboardTrackingEnabled else { return }
            if keepsTrayVisible && activeTrayHeight <= 0 {
                keepsTrayVisible = false
                controller?.trayContainerView.isHidden = true
            }
            parent.onKeyboardDidShow()
        }

        /// 显式底槽过渡（键盘弹收 / 交互式拖键盘 / 底部面板开关 / 切换会话）：
        /// 使用 `isApplyingDockTransition` 彻底阻断重入，并在 `layoutIfNeeded` 之后以最新真实几何收敛。
        private func performDockTransition(
            duration: Double,
            keyboardCurveRaw: UInt?,
            animated: Bool
        ) {
            guard !isApplyingDockTransition,
                  let controller,
                  let collectionView,
                  let view = controller.viewIfLoaded else { return }

            isApplyingDockTransition = true
            defer { isApplyingDockTransition = false }

            let targetOffset = desiredDockBottomOffset(for: controller)
            let currentComposerHeight = controller.composerHost.view.bounds.height
            let targetInset: CGFloat? = currentComposerHeight > 0
                ? desiredCollectionBottomInset(
                    dockOffset: targetOffset,
                    composerHeight: currentComposerHeight,
                    collectionView: collectionView
                )
                : nil

            let constraintChanged = abs(controller.composerBottomConstraint.constant + targetOffset) > 0.5
            let insetChanged = targetInset.map { abs($0 - collectionView.contentInset.bottom) > 0.5 } ?? false
            guard constraintChanged || insetChanged else {
                if activeTrayHeight <= 0 && !keepsTrayVisible && !isAnimatingComposerInset {
                    controller.trayContainerView.isHidden = true
                }
                return
            }

            if activeTrayHeight > 0 || keepsTrayVisible {
                controller.trayContainerView.isHidden = false
            }

            let canAnimate = animated
                && duration > 0.001
                && hasSyncedInitialGeometry
                && view.bounds.height > 0
                && currentComposerHeight > 0

            guard canAnimate else {
                composerInsetGeneration &+= 1
                isAnimatingComposerInset = false
                let wasNearBottom = followsTail || distanceFromBottom(in: collectionView) <= Self.bottomPinTolerance
                let currentOffset = collectionView.contentOffset
                withoutScrollCallbacks {
                    UIView.performWithoutAnimation {
                        controller.composerBottomConstraint.constant = -targetOffset
                        view.layoutIfNeeded()
                        let freshComposerHeight = controller.composerHost.view.bounds.height
                        if freshComposerHeight > 0 {
                            let freshInset = self.desiredCollectionBottomInset(
                                dockOffset: targetOffset,
                                composerHeight: freshComposerHeight,
                                collectionView: collectionView
                            )
                            collectionView.contentInset.bottom = freshInset
                            collectionView.verticalScrollIndicatorInsets.bottom = freshInset
                            collectionView.layoutIfNeeded()
                            self.hasSyncedInitialGeometry = true
                            if self.hasCompletedInitialScroll && !self.displayedRowIDs.isEmpty && !collectionView.isDragging {
                                let minY = -collectionView.adjustedContentInset.top
                                let maxY = self.maxScrollOffsetY(in: collectionView)
                                let targetY = (wasNearBottom && !self.parent.historical && self.parent.focusedMessageID == nil)
                                    ? maxY
                                    : min(max(currentOffset.y, minY), maxY)
                                collectionView.contentOffset = CGPoint(x: currentOffset.x, y: targetY)
                            }
                        }
                    }
                }
                if activeTrayHeight <= 0 && !keepsTrayVisible {
                    controller.trayContainerView.isHidden = true
                }
                return
            }

            let resolvedTargetInset = targetInset ?? collectionView.contentInset.bottom
            let wasNearBottom = followsTail || distanceFromBottom(in: collectionView) <= Self.bottomPinTolerance
            let visualOffset: CGPoint = if isAnimatingComposerInset, let presentation = collectionView.layer.presentation() {
                presentation.bounds.origin
            } else {
                collectionView.contentOffset
            }

            var targetY = visualOffset.y
            let shouldAnimateScroll = hasCompletedInitialScroll
                && !displayedRowIDs.isEmpty
                && collectionView.bounds.height > 0
                && !collectionView.isDragging
                && !collectionView.isDecelerating

            withoutScrollCallbacks {
                UIView.performWithoutAnimation {
                    if !self.isAnimatingComposerInset {
                        view.layoutIfNeeded()
                    }
                    collectionView.contentInset.bottom = resolvedTargetInset
                    collectionView.verticalScrollIndicatorInsets.bottom = resolvedTargetInset
                    if shouldAnimateScroll {
                        let minY = -collectionView.adjustedContentInset.top
                        let maxY = self.maxScrollOffsetY(in: collectionView)
                        if wasNearBottom && !self.parent.historical && self.parent.focusedMessageID == nil {
                            targetY = maxY
                        } else {
                            targetY = min(max(visualOffset.y, minY), maxY)
                        }
                        collectionView.contentOffset = visualOffset
                    }
                }
            }

            controller.composerBottomConstraint.constant = -targetOffset

            composerInsetGeneration &+= 1
            let generation = composerInsetGeneration
            isAnimatingComposerInset = true

            let animateDock = {
                view.layoutIfNeeded()
                if shouldAnimateScroll {
                    self.withoutScrollCallbacks {
                        collectionView.contentOffset = CGPoint(x: visualOffset.x, y: targetY)
                    }
                }
            }
            let finish: (Bool) -> Void = { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.composerInsetGeneration == generation else { return }
                    self.isAnimatingComposerInset = false
                    if self.activeTrayHeight <= 0 && !self.keepsTrayVisible {
                        self.controller?.trayContainerView.isHidden = true
                    }
                    self.reconcileGeometryIfIdle(animateComposerResize: false)
                    self.handleLayoutMetricsChanged()
                }
            }

            if let curveRaw = keyboardCurveRaw {
                let curveOption = UIView.AnimationOptions(rawValue: curveRaw << 16)
                UIView.animate(
                    withDuration: duration,
                    delay: 0,
                    options: [curveOption, .beginFromCurrentState, .allowUserInteraction],
                    animations: animateDock,
                    completion: finish
                )
            } else if #available(iOS 17.0, *) {
                UIView.animate(
                    springDuration: duration,
                    bounce: 0.0,
                    initialSpringVelocity: 0.0,
                    delay: 0.0,
                    options: [.beginFromCurrentState, .allowUserInteraction],
                    animations: animateDock,
                    completion: finish
                )
            } else {
                UIView.animate(
                    withDuration: duration,
                    delay: 0,
                    usingSpringWithDamping: 1.0,
                    initialSpringVelocity: 0,
                    options: [.beginFromCurrentState, .allowUserInteraction],
                    animations: animateDock,
                    completion: finish
                )
            }
        }

        private func scrollToMessage(at itemIndex: Int, in collectionView: UICollectionView) {
            let indexPath = IndexPath(item: itemIndex, section: 1)
            withoutScrollCallbacks {
                collectionView.layoutIfNeeded()
                collectionView.scrollToItem(at: indexPath, at: .centeredVertically, animated: false)
                collectionView.layoutIfNeeded()
                collectionView.scrollToItem(at: indexPath, at: .centeredVertically, animated: false)
            }
        }

        func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
            scheduleVisibilityUpdate()
            guard indexPath.section == 1,
                  displayedRowIDs.indices.contains(indexPath.item) else { return }
            let rowID = displayedRowIDs[indexPath.item]
            if pendingEntranceRowIDs.remove(rowID) != nil {
                cell.alpha = 0
                cell.transform = CGAffineTransform(translationX: 0, y: 14).scaledBy(x: 0.97, y: 0.97)
                UIView.animate(
                    withDuration: 0.28,
                    delay: 0,
                    usingSpringWithDamping: 0.90,
                    initialSpringVelocity: 0.35,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    cell.alpha = 1
                    cell.transform = .identity
                }
            }
        }

        func handleLayoutMetricsChanged() {
            defer { scheduleVisibilityUpdate() }
            guard let collectionView, !suppressScrollCallbacks,
                  collectionView.bounds.height > 0, !displayedRowIDs.isEmpty else { return }
            if !hasCompletedInitialScroll {
                hasCompletedInitialScroll = true
                if let targetRowID = resolvedFocusRowID(for: parent.focusedMessageID, in: parent.model.rows),
                   let idx = displayedRowIDs.firstIndex(of: targetRowID)
                {
                    lastFocusedRowID = targetRowID
                    followsTail = false
                    scrollToMessage(at: idx, in: collectionView)
                } else if !parent.historical {
                    scrollToBottom(in: collectionView, animated: false)
                }
            } else if followsTail && !parent.historical && parent.focusedMessageID == nil,
                      !isAnimatingBottomAppend,
                      !isAnimatingComposerInset,
                      !collectionView.isDragging && !collectionView.isDecelerating,
                      distanceFromBottom(in: collectionView) > 1
            {
                scrollToBottom(in: collectionView, animated: false)
            }
        }

        private func applyStructuralUpdate(
            _ update: ChatTimelineStructuralUpdate,
            nextRowIDs: [String],
            in collectionView: UICollectionView
        ) {
            switch update {
            case .contentOnly:
                return

            case .snapToBottom:
                pendingEntranceRowIDs.removeAll()
                isAnimatingBottomAppend = false
                displayedRowIDs = nextRowIDs
                withoutScrollCallbacks {
                    collectionView.reloadData()
                }
                if !displayedRowIDs.isEmpty && collectionView.bounds.height > 0 {
                    hasCompletedInitialScroll = true
                    scrollToBottom(in: collectionView, animated: false)
                }

            case .appendBottom(let oldCount, let newCount):
                let insertedCount = newCount - oldCount
                let previousOffset = collectionView.contentOffset
                let shouldFollowBottom = shouldAutoFollowIncomingTail(in: collectionView)
                let shouldAnimateEntrance = shouldFollowBottom && hasCompletedInitialScroll && insertedCount > 0 && insertedCount <= 3
                if shouldFollowBottom {
                    followsTail = true
                }
                displayedRowIDs = nextRowIDs
                let paths = (oldCount..<newCount).map { IndexPath(item: $0, section: 1) }

                if shouldAnimateEntrance {
                    let newRowIDs = Array(nextRowIDs[oldCount..<newCount])
                    pendingEntranceRowIDs.formUnion(newRowIDs)

                    withoutScrollCallbacks {
                        UIView.performWithoutAnimation {
                            collectionView.performBatchUpdates {
                                collectionView.insertItems(at: paths)
                            }
                            collectionView.layoutIfNeeded()
                            collectionView.contentOffset = previousOffset
                        }
                    }

                    var immediateCells: [UICollectionViewCell] = []
                    for (offset, path) in paths.enumerated() {
                        if let cell = collectionView.cellForItem(at: path) {
                            pendingEntranceRowIDs.remove(newRowIDs[offset])
                            cell.alpha = 0
                            cell.transform = CGAffineTransform(translationX: 0, y: 18).scaledBy(x: 0.96, y: 0.96)
                            immediateCells.append(cell)
                        }
                    }

                    appendAnimationGeneration &+= 1
                    let generation = appendAnimationGeneration
                    isAnimatingBottomAppend = true

                    UIView.animate(
                        withDuration: 0.30,
                        delay: 0,
                        usingSpringWithDamping: 0.90,
                        initialSpringVelocity: 0.35,
                        options: [.beginFromCurrentState, .allowUserInteraction]
                    ) {
                        for cell in immediateCells {
                            cell.alpha = 1
                            cell.transform = .identity
                        }
                        self.withoutScrollCallbacks {
                            collectionView.layoutIfNeeded()
                            let targetY = self.maxScrollOffsetY(in: collectionView)
                            collectionView.contentOffset = CGPoint(x: previousOffset.x, y: targetY)
                        }
                    } completion: { _ in
                        Task { @MainActor [weak self] in
                            guard let self, self.appendAnimationGeneration == generation else { return }
                            self.isAnimatingBottomAppend = false
                            for id in newRowIDs { self.pendingEntranceRowIDs.remove(id) }
                            guard self.followsTail,
                                  !self.parent.historical,
                                  self.parent.focusedMessageID == nil,
                                  !collectionView.isDragging,
                                  !collectionView.isDecelerating else { return }
                            collectionView.layoutIfNeeded()
                            guard self.distanceFromBottom(in: collectionView) > 1 else { return }
                            UIView.animate(
                                withDuration: 0.18,
                                delay: 0,
                                options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]
                            ) {
                                self.withoutScrollCallbacks {
                                    let targetY = self.maxScrollOffsetY(in: collectionView)
                                    collectionView.contentOffset = CGPoint(x: collectionView.contentOffset.x, y: targetY)
                                }
                            } completion: { _ in
                                Task { @MainActor [weak self] in
                                    self?.handleLayoutMetricsChanged()
                                }
                            }
                        }
                    }
                } else {
                    withoutScrollCallbacks {
                        UIView.performWithoutAnimation {
                            collectionView.performBatchUpdates {
                                collectionView.insertItems(at: paths)
                            }
                            if !shouldFollowBottom {
                                collectionView.layoutIfNeeded()
                                collectionView.contentOffset = previousOffset
                            }
                        }
                    }
                    if !hasCompletedInitialScroll && !displayedRowIDs.isEmpty && collectionView.bounds.height > 0 {
                        hasCompletedInitialScroll = true
                    }
                    if shouldFollowBottom {
                        scrollToBottom(in: collectionView, animated: false)
                    }
                }

            case .slideAppendBottom(let removedHeadCount, let insertedTailCount):
                let oldCount = displayedRowIDs.count
                guard collectionView.numberOfItems(inSection: 1) == oldCount else {
                    applyReanchor(nextRowIDs: nextRowIDs, in: collectionView)
                    return
                }
                let retainedCount = oldCount - removedHeadCount
                let newCount = nextRowIDs.count
                let shouldFollowBottom = shouldAutoFollowIncomingTail(in: collectionView)
                let anchor = captureRetainedVisibleAnchor(in: collectionView, retainedRange: removedHeadCount..<oldCount)
                let anchorOldItem = anchor?.item
                let anchorOffsetFromTop = anchor?.offsetFromTop ?? 0

                let deletePaths = (0..<removedHeadCount).map { IndexPath(item: $0, section: 1) }
                let insertPaths = (retainedCount..<newCount).map { IndexPath(item: $0, section: 1) }
                let shouldAnimateEntrance = shouldFollowBottom && insertedTailCount > 0 && insertedTailCount <= 3
                let newRowIDs = shouldAnimateEntrance ? Array(nextRowIDs[retainedCount..<newCount]) : []
                if shouldAnimateEntrance {
                    pendingEntranceRowIDs.formUnion(newRowIDs)
                } else {
                    pendingEntranceRowIDs.removeAll()
                }

                var anchoredOffset = collectionView.contentOffset
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                withoutScrollCallbacks {
                    UIView.performWithoutAnimation {
                        displayedRowIDs = nextRowIDs
                        collectionView.performBatchUpdates {
                            if !deletePaths.isEmpty {
                                collectionView.deleteItems(at: deletePaths)
                            }
                            if !insertPaths.isEmpty {
                                collectionView.insertItems(at: insertPaths)
                            }
                        }
                        collectionView.layoutIfNeeded()
                        if let anchorOldItem {
                            let newIdx = anchorOldItem - removedHeadCount
                            if newIdx >= 0, newIdx < displayedRowIDs.count {
                                let anchorPath = IndexPath(item: newIdx, section: 1)
                                for _ in 0..<2 {
                                    if let attrs = collectionView.layoutAttributesForItem(at: anchorPath) {
                                        let targetY = attrs.frame.minY - anchorOffsetFromTop
                                        let clampedY = min(
                                            max(targetY, -collectionView.adjustedContentInset.top),
                                            maxScrollOffsetY(in: collectionView)
                                        )
                                        anchoredOffset = CGPoint(x: 0, y: clampedY)
                                        collectionView.contentOffset = anchoredOffset
                                    }
                                    collectionView.layoutIfNeeded()
                                }
                            }
                        } else if !shouldFollowBottom {
                            let minY = -collectionView.adjustedContentInset.top
                            anchoredOffset = CGPoint(x: 0, y: minY)
                            collectionView.contentOffset = anchoredOffset
                        }
                    }
                }
                CATransaction.commit()

                guard shouldFollowBottom else { return }

                followsTail = true
                if shouldAnimateEntrance {
                    var immediateCells: [UICollectionViewCell] = []
                    for (offset, path) in insertPaths.enumerated() {
                        if let cell = collectionView.cellForItem(at: path) {
                            pendingEntranceRowIDs.remove(newRowIDs[offset])
                            cell.alpha = 0
                            cell.transform = CGAffineTransform(translationX: 0, y: 18).scaledBy(x: 0.96, y: 0.96)
                            immediateCells.append(cell)
                        }
                    }

                    appendAnimationGeneration &+= 1
                    let generation = appendAnimationGeneration
                    isAnimatingBottomAppend = true

                    UIView.animate(
                        withDuration: 0.28,
                        delay: 0,
                        usingSpringWithDamping: 0.92,
                        initialSpringVelocity: 0.30,
                        options: [.beginFromCurrentState, .allowUserInteraction]
                    ) {
                        for cell in immediateCells {
                            cell.alpha = 1
                            cell.transform = .identity
                        }
                        self.withoutScrollCallbacks {
                            collectionView.layoutIfNeeded()
                            let targetY = self.maxScrollOffsetY(in: collectionView)
                            collectionView.contentOffset = CGPoint(x: anchoredOffset.x, y: targetY)
                        }
                    } completion: { _ in
                        Task { @MainActor [weak self] in
                            guard let self, self.appendAnimationGeneration == generation else { return }
                            self.isAnimatingBottomAppend = false
                            for id in newRowIDs { self.pendingEntranceRowIDs.remove(id) }
                            guard self.followsTail,
                                  !self.parent.historical,
                                  self.parent.focusedMessageID == nil,
                                  !collectionView.isDragging,
                                  !collectionView.isDecelerating else { return }
                            collectionView.layoutIfNeeded()
                            guard self.distanceFromBottom(in: collectionView) > 1 else { return }
                            UIView.animate(
                                withDuration: 0.18,
                                delay: 0,
                                options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]
                            ) {
                                self.withoutScrollCallbacks {
                                    let targetY = self.maxScrollOffsetY(in: collectionView)
                                    collectionView.contentOffset = CGPoint(x: collectionView.contentOffset.x, y: targetY)
                                }
                            } completion: { _ in
                                Task { @MainActor [weak self] in
                                    self?.handleLayoutMetricsChanged()
                                }
                            }
                        }
                    }
                } else {
                    scrollToBottom(in: collectionView, animated: false)
                }

            case .prependTop(let oldCount, let newCount):
                applyPrependBatch(
                    insertedHeadCount: newCount - oldCount,
                    removedTailCount: 0,
                    nextRowIDs: nextRowIDs,
                    in: collectionView
                )

            case .slidePrependTop(let insertedHeadCount, let removedTailCount):
                applyPrependBatch(
                    insertedHeadCount: insertedHeadCount,
                    removedTailCount: removedTailCount,
                    nextRowIDs: nextRowIDs,
                    in: collectionView
                )

            case .reanchor:
                applyReanchor(nextRowIDs: nextRowIDs, in: collectionView)
            }
        }

        private func captureRetainedVisibleAnchor(
            in collectionView: UICollectionView,
            retainedRange: Range<Int>
        ) -> (item: Int, offsetFromTop: CGFloat)? {
            let visiblePaths = collectionView.indexPathsForVisibleItems
                .filter { $0.section == 1 && retainedRange.contains($0.item) }
                .sorted()
            guard !visiblePaths.isEmpty else { return nil }
            let viewportTop = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
            if let inViewport = visiblePaths.first(where: { path in
                guard let attrs = collectionView.layoutAttributesForItem(at: path) else { return false }
                return attrs.frame.maxY > viewportTop + 1
            }), let attrs = collectionView.layoutAttributesForItem(at: inViewport) {
                return (inViewport.item, attrs.frame.minY - collectionView.contentOffset.y)
            }
            if let first = visiblePaths.first,
               let attrs = collectionView.layoutAttributesForItem(at: first) {
                return (first.item, attrs.frame.minY - collectionView.contentOffset.y)
            }
            return nil
        }

        private func applyPrependBatch(
            insertedHeadCount: Int,
            removedTailCount: Int,
            nextRowIDs: [String],
            in collectionView: UICollectionView
        ) {
            pendingEntranceRowIDs.removeAll()
            isAnimatingBottomAppend = false
            followsTail = false
            let oldCount = displayedRowIDs.count
            guard insertedHeadCount > 0,
                  collectionView.numberOfItems(inSection: 1) == oldCount,
                  oldCount >= removedTailCount else {
                applyReanchor(nextRowIDs: nextRowIDs, in: collectionView)
                return
            }

            let retainedCount = oldCount - removedTailCount
            let anchor = captureRetainedVisibleAnchor(in: collectionView, retainedRange: 0..<retainedCount)
            let deletePaths = removedTailCount > 0
                ? (retainedCount..<oldCount).map { IndexPath(item: $0, section: 1) }
                : []
            let insertPaths = (0..<insertedHeadCount).map { IndexPath(item: $0, section: 1) }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            withoutScrollCallbacks {
                UIView.performWithoutAnimation {
                    displayedRowIDs = nextRowIDs
                    collectionView.performBatchUpdates {
                        if !deletePaths.isEmpty {
                            collectionView.deleteItems(at: deletePaths)
                        }
                        collectionView.insertItems(at: insertPaths)
                    }
                    collectionView.layoutIfNeeded()
                    if let anchor {
                        let newIdx = anchor.item + insertedHeadCount
                        if newIdx >= 0, newIdx < displayedRowIDs.count {
                            let anchorPath = IndexPath(item: newIdx, section: 1)
                            for _ in 0..<2 {
                                if let attrs = collectionView.layoutAttributesForItem(at: anchorPath) {
                                    let targetY = attrs.frame.minY - anchor.offsetFromTop
                                    let clampedY = min(
                                        max(targetY, -collectionView.adjustedContentInset.top),
                                        maxScrollOffsetY(in: collectionView)
                                    )
                                    collectionView.contentOffset = CGPoint(x: 0, y: clampedY)
                                }
                                collectionView.layoutIfNeeded()
                            }
                        }
                    }
                }
            }
            CATransaction.commit()
            didTriggerNearTop = false
        }

        private func applyReanchor(nextRowIDs: [String], in collectionView: UICollectionView) {
            pendingEntranceRowIDs.removeAll()
            isAnimatingBottomAppend = false
            let tailAppended = !nextRowIDs.isEmpty && nextRowIDs.last != displayedRowIDs.last
            let wasAnchoredAtBottom = shouldAutoFollowIncomingTail(in: collectionView)
            let shouldAnimateTailFollow = tailAppended && wasAnchoredAtBottom

            let nextIDSet = Set(nextRowIDs)
            let visiblePaths = collectionView.indexPathsForVisibleItems
                .filter { $0.section == 1 && $0.item < displayedRowIDs.count && nextIDSet.contains(displayedRowIDs[$0.item]) }
                .sorted()
            let viewportTop = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
            var anchorID: String?
            var anchorOffsetFromTop: CGFloat = 0
            let chosenAnchor = visiblePaths.first(where: { path in
                guard let attrs = collectionView.layoutAttributesForItem(at: path) else { return false }
                return attrs.frame.maxY > viewportTop + 1
            }) ?? visiblePaths.first
            if let chosenAnchor,
               let attrs = collectionView.layoutAttributesForItem(at: chosenAnchor)
            {
                anchorID = displayedRowIDs[chosenAnchor.item]
                anchorOffsetFromTop = attrs.frame.minY - collectionView.contentOffset.y
            }

            displayedRowIDs = nextRowIDs

            if shouldAnimateTailFollow {
                followsTail = true
                var anchoredOffset = collectionView.contentOffset
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                withoutScrollCallbacks {
                    collectionView.reloadData()
                    collectionView.layoutIfNeeded()
                    if let anchorID,
                       let newIdx = displayedRowIDs.firstIndex(of: anchorID),
                       let attrs = collectionView.layoutAttributesForItem(at: IndexPath(item: newIdx, section: 1))
                    {
                        let targetY = attrs.frame.minY - anchorOffsetFromTop
                        let clampedY = min(
                            max(targetY, -collectionView.adjustedContentInset.top),
                            maxScrollOffsetY(in: collectionView)
                        )
                        anchoredOffset = CGPoint(x: 0, y: clampedY)
                        collectionView.contentOffset = anchoredOffset
                    }
                }
                CATransaction.commit()

                appendAnimationGeneration &+= 1
                let generation = appendAnimationGeneration
                isAnimatingBottomAppend = true

                UIView.animate(
                    withDuration: 0.28,
                    delay: 0,
                    usingSpringWithDamping: 0.92,
                    initialSpringVelocity: 0.30,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    self.withoutScrollCallbacks {
                        collectionView.layoutIfNeeded()
                        let targetY = self.maxScrollOffsetY(in: collectionView)
                        collectionView.contentOffset = CGPoint(x: anchoredOffset.x, y: targetY)
                    }
                } completion: { _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.appendAnimationGeneration == generation else { return }
                        self.isAnimatingBottomAppend = false
                        guard self.followsTail,
                              !self.parent.historical,
                              self.parent.focusedMessageID == nil,
                              !collectionView.isDragging,
                              !collectionView.isDecelerating else { return }
                        collectionView.layoutIfNeeded()
                        if self.distanceFromBottom(in: collectionView) > 1 {
                            self.scrollToBottom(in: collectionView, animated: false)
                        }
                    }
                }
            } else if wasAnchoredAtBottom && !displayedRowIDs.isEmpty {
                followsTail = true
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                withoutScrollCallbacks {
                    collectionView.reloadData()
                }
                scrollToBottom(in: collectionView, animated: false)
                CATransaction.commit()
            } else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                withoutScrollCallbacks {
                    collectionView.reloadData()
                    collectionView.layoutIfNeeded()
                    if let anchorID,
                       let newIdx = displayedRowIDs.firstIndex(of: anchorID)
                    {
                        let anchorPath = IndexPath(item: newIdx, section: 1)
                        for _ in 0..<2 {
                            if let attrs = collectionView.layoutAttributesForItem(at: anchorPath) {
                                let targetY = attrs.frame.minY - anchorOffsetFromTop
                                let clampedY = min(
                                    max(targetY, -collectionView.adjustedContentInset.top),
                                    maxScrollOffsetY(in: collectionView)
                                )
                                collectionView.setContentOffset(CGPoint(x: 0, y: clampedY), animated: false)
                            }
                            collectionView.layoutIfNeeded()
                        }
                    }
                }
                CATransaction.commit()
            }
        }

        private func shouldAutoFollowIncomingTail(in collectionView: UICollectionView) -> Bool {
            guard hasCompletedInitialScroll,
                  !parent.historical,
                  parent.focusedMessageID == nil,
                  !collectionView.isDragging,
                  !collectionView.isDecelerating else {
                return false
            }
            return followsTail || distanceFromBottom(in: collectionView) <= Self.bottomPinTolerance
        }

        private func withoutScrollCallbacks(_ block: () -> Void) {
            suppressScrollCallbacks = true
            defer {
                if let collectionView {
                    lastObservedOffsetY = collectionView.contentOffset.y
                }
                suppressScrollCallbacks = false
            }
            block()
        }

        private func maxScrollOffsetY(in scrollView: UIScrollView) -> CGFloat {
            let visibleHeight = scrollView.bounds.height - scrollView.adjustedContentInset.bottom
            return max(-scrollView.adjustedContentInset.top, scrollView.contentSize.height - visibleHeight)
        }

        private func distanceFromBottom(in scrollView: UIScrollView) -> CGFloat {
            max(0, maxScrollOffsetY(in: scrollView) - scrollView.contentOffset.y)
        }

        private func scrollToBottom(in collectionView: UICollectionView, animated: Bool) {
            guard !displayedRowIDs.isEmpty else { return }
            let lastIndexPath = IndexPath(item: displayedRowIDs.count - 1, section: 1)
            if animated {
                collectionView.layoutIfNeeded()
                let targetY = maxScrollOffsetY(in: collectionView)
                appendAnimationGeneration &+= 1
                let generation = appendAnimationGeneration
                isAnimatingBottomAppend = true
                UIView.animate(
                    withDuration: 0.30,
                    delay: 0,
                    usingSpringWithDamping: 0.92,
                    initialSpringVelocity: 0.30,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    self.withoutScrollCallbacks {
                        collectionView.contentOffset = CGPoint(x: collectionView.contentOffset.x, y: targetY)
                    }
                } completion: { _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.appendAnimationGeneration == generation else { return }
                        self.isAnimatingBottomAppend = false
                    }
                }
            } else {
                withoutScrollCallbacks {
                    collectionView.layoutIfNeeded()
                    collectionView.scrollToItem(at: lastIndexPath, at: .bottom, animated: false)
                    collectionView.layoutIfNeeded()
                    let targetY = maxScrollOffsetY(in: collectionView)
                    collectionView.contentOffset = CGPoint(x: 0, y: targetY)
                }
            }
        }

        // MARK: UICollectionViewDataSource

        func numberOfSections(in collectionView: UICollectionView) -> Int { 2 }

        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            section == 0 ? 1 : displayedRowIDs.count
        }

        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            if indexPath.section == 0 {
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: Self.headerReuseID, for: indexPath)
                let headerView = parent.header
                cell.contentConfiguration = UIHostingConfiguration {
                    headerView
                }
                .margins(.all, 0)
                .background(.clear)
                return cell
            }

            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: Self.rowReuseID, for: indexPath)
            let rowID = displayedRowIDs[indexPath.item]
            let model = parent.model
            let rowBuilder = parent.row
            let zoomRow = MessageZoomRow(roomID: parent.roomID, rowID: rowID, presenter: zoom)
            cell.contentConfiguration = UIHostingConfiguration {
                ChatObservedTimelineCell(rowID: rowID, model: model, row: rowBuilder)
                    .environment(\.messageZoomRow, zoomRow)
            }
            .margins(.all, 0)
            .background(.clear)
            return cell
        }

        // MARK: UIScrollViewDelegate & Timeline Tap

        @objc func handleTimelineTap() {
            parent.onInteractWithTimeline()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let collectionView,
                  KeyboardDismissal.Coordinator.shouldDismiss(touching: touch.view) else {
                return false
            }
            let yInViewport = touch.location(in: collectionView).y - collectionView.bounds.minY
            return yInViewport < collectionView.bounds.height - collectionView.adjustedContentInset.bottom
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            followsTail = false
            appendAnimationGeneration &+= 1
            isAnimatingBottomAppend = false
            pendingEntranceRowIDs.removeAll()
            lastObservedOffsetY = scrollView.contentOffset.y
            if parent.focusedMessageID != nil {
                parent.focusedMessageID = nil
            }
            parent.onInteractWithTimeline()
        }

        func scrollViewWillEndDragging(
            _ scrollView: UIScrollView,
            withVelocity velocity: CGPoint,
            targetContentOffset: UnsafeMutablePointer<CGPoint>
        ) {
            let targetDistBottom = max(0, maxScrollOffsetY(in: scrollView) - targetContentOffset.pointee.y)
            if targetDistBottom > Self.bottomPinTolerance || parent.historical {
                followsTail = false
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !suppressScrollCallbacks, hasCompletedInitialScroll else { return }
            scheduleVisibilityUpdate()
            let height = scrollView.bounds.height
            guard height > 0 else { return }

            let currentY = scrollView.contentOffset.y
            let movedUpward = currentY < lastObservedOffsetY - 0.5
            let movedDownward = currentY > lastObservedOffsetY + 0.5
            lastObservedOffsetY = currentY

            let distBottom = distanceFromBottom(in: scrollView)
            let distTop = currentY + scrollView.adjustedContentInset.top
            if movedUpward && distBottom > 2 {
                followsTail = false
                isAnimatingBottomAppend = false
            } else if scrollView.isDragging || scrollView.isDecelerating || movedDownward {
                followsTail = distBottom <= Self.bottomPinTolerance && !parent.historical
            }

            let minOffsetY = -scrollView.adjustedContentInset.top
            let maxOffsetY = maxScrollOffsetY(in: scrollView)
            guard maxOffsetY > minOffsetY + 1 else { return }
            guard scrollView.isDragging || scrollView.isDecelerating else { return }
            let threshold = max(600, height * 1.5)

            let nearTop = distTop <= threshold
            if nearTop && !didTriggerNearTop && parent.canLoadOlder {
                didTriggerNearTop = true
                parent.historyRequest &+= 1
            } else if !nearTop {
                didTriggerNearTop = false
            }

            let nearBottom = distBottom <= threshold
            if nearBottom && !didTriggerNearBottom && parent.canLoadNewer {
                didTriggerNearBottom = true
                parent.newerHistoryRequest &+= 1
            } else if !nearBottom {
                didTriggerNearBottom = false
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            lastObservedOffsetY = scrollView.contentOffset.y
            followsTail = distanceFromBottom(in: scrollView) <= Self.bottomPinTolerance && !parent.historical
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            lastObservedOffsetY = scrollView.contentOffset.y
            if !decelerate {
                followsTail = distanceFromBottom(in: scrollView) <= Self.bottomPinTolerance && !parent.historical
            }
        }

        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
            lastObservedOffsetY = scrollView.contentOffset.y
            followsTail = distanceFromBottom(in: scrollView) <= Self.bottomPinTolerance && !parent.historical
            scheduleVisibilityUpdate()
        }

        func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
            lastObservedOffsetY = scrollView.contentOffset.y
            followsTail = distanceFromBottom(in: scrollView) <= Self.bottomPinTolerance && !parent.historical
            scheduleVisibilityUpdate()
        }
    }
}

// MARK: - macOS (NSTableView + NSHostingView)

#elseif canImport(AppKit)

private final class TimelineHostingTableCellView<Content: View>: NSTableCellView {
    private var hostingView: NSHostingView<Content>?

    func configure(rootView: Content) {
        if let hostingView {
            hostingView.rootView = rootView
            return
        }
        let view = NSHostingView(rootView: rootView)
        view.sizingOptions = [.intrinsicContentSize]
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor),
            view.trailingAnchor.constraint(equalTo: trailingAnchor),
            view.topAnchor.constraint(equalTo: topAnchor),
            view.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        hostingView = view
    }
}

/// 支持向上滚动锚点补偿的 `NSTableView`：
/// 当视口上方尚未测量的自动行高（图片、多行文本等）在滚入瞬间从估算高度展开到真实高度时，
/// 在布局结束、画面提交前同步用 `clipView.setBoundsOrigin` 抵消位移差（且不中断触控板惯性滚动），
/// 消除向上翻看历史消息时的跳动。
private final class TimelineTableView: NSTableView {
    var shouldCompensateUpwardAnchor: (() -> Bool)?
    var onAnchorCompensated: ((CGFloat) -> Void)?
    private var isCompensatingAnchor = false

    override func layout() {
        performWithAnchorCompensation {
            super.layout()
        }
    }

    override func noteHeightOfRows(withIndexesChanged indexSet: IndexSet) {
        performWithAnchorCompensation {
            super.noteHeightOfRows(withIndexesChanged: indexSet)
        }
    }

    private func performWithAnchorCompensation(_ body: () -> Void) {
        guard !isCompensatingAnchor,
              shouldCompensateUpwardAnchor?() == true,
              let scrollView = enclosingScrollView,
              numberOfRows > 1 else {
            body()
            return
        }

        let clipView = scrollView.contentView
        let visibleRows = rows(in: clipView.bounds)
        let anchorRow = visibleRows.length > 0 ? (visibleRows.location + visibleRows.length - 1) : -1
        guard anchorRow > 0, anchorRow < numberOfRows else {
            body()
            return
        }

        let oldAnchorMinY = rect(ofRow: anchorRow).minY
        isCompensatingAnchor = true
        defer { isCompensatingAnchor = false }

        body()

        guard anchorRow < numberOfRows else { return }
        let newAnchorMinY = rect(ofRow: anchorRow).minY
        let deltaY = newAnchorMinY - oldAnchorMinY
        guard abs(deltaY) > 0.5 else { return }

        let targetOrigin = NSPoint(x: clipView.bounds.origin.x, y: clipView.bounds.origin.y + deltaY)
        let constrained = clipView.constrainBoundsRect(NSRect(origin: targetOrigin, size: clipView.bounds.size)).origin
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clipView.setBoundsOrigin(constrained)
        scrollView.reflectScrolledClipView(clipView)
        CATransaction.commit()
        onAnchorCompensated?(clipView.bounds.origin.y)
    }
}

private final class TimelineScrollView: NSScrollView {
    var onLayoutMetricsChanged: (() -> Void)?
    var bottomContentInset: CGFloat = 0
    private var lastClipSize: CGSize = .zero
    private var lastDocumentHeight: CGFloat = 0

    @discardableResult
    func syncInsetsIfNeeded() -> Bool {
        let top = safeAreaInsets.top
        let bottom = bottomContentInset
        let target = NSEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
        let changed = abs(contentInsets.top - top) > 0.5
            || abs(contentInsets.bottom - bottom) > 0.5
            || abs(contentView.contentInsets.top - top) > 0.5
            || abs(contentView.contentInsets.bottom - bottom) > 0.5
        if changed {
            contentInsets = target
            contentView.contentInsets = target
            // NSScrollView.scrollerInsets 是在 contentInsets 基础上额外叠加的缩进，
            // 置零即可让滚动条严格贴合顶部导航栏下沿与底部输入框上沿，避免双重留空。
            scrollerInsets = NSEdgeInsets()
        }
        return changed
    }

    override func layout() {
        super.layout()
        let insetsChanged = syncInsetsIfNeeded()
        let clipSize = contentView.bounds.size
        let docHeight = documentView?.frame.height ?? 0
        let clipChanged = abs(clipSize.height - lastClipSize.height) > 0.5
            || abs(clipSize.width - lastClipSize.width) > 0.5
        let docChanged = abs(docHeight - lastDocumentHeight) > 0.5
        if insetsChanged || clipChanged || docChanged {
            lastClipSize = clipSize
            lastDocumentHeight = docHeight
            onLayoutMetricsChanged?()
        }
    }
}

private struct NativeChatTimelineView<Header: View, Row: View>: NSViewRepresentable {
    let rowIDs: [String]
    let roomID: String
    let revision: UInt64
    @Binding var visibleMessage: VisibleConversationMessage?
    let model: MessageTimelinePresentation
    let historical: Bool
    @Binding var focusedMessageID: String?
    let ownSendScrollRequest: Int
    let latestRequest: Int
    let canLoadOlder: Bool
    let canLoadNewer: Bool
    @Binding var historyRequest: Int
    @Binding var newerHistoryRequest: Int
    let composerHeight: CGFloat
    let bottomTrayAnimation: ChatBottomDockAnimation
    let onInteractWithTimeline: @MainActor () -> Void
    let header: Header
    let row: (MessageTimelineRow) -> Row

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = TimelineScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentView.automaticallyAdjustsContentInsets = false
        scrollView.bottomContentInset = composerHeight
        scrollView.syncInsetsIfNeeded()

        let tableView = TimelineTableView()
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .none
        tableView.intercellSpacing = .zero
        tableView.rowHeight = 68
        tableView.usesAutomaticRowHeights = true
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.postsFrameChangedNotifications = true
        tableView.alphaValue = 0

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("timeline"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)

        tableView.dataSource = context.coordinator
        tableView.delegate = context.coordinator
        tableView.shouldCompensateUpwardAnchor = { [weak coordinator = context.coordinator] in
            coordinator?.canCompensateUpwardRowResize ?? false
        }
        tableView.onAnchorCompensated = { [weak coordinator = context.coordinator] newOriginY in
            coordinator?.recordCompensatedOriginY(newOriginY)
        }

        scrollView.documentView = tableView
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true

        context.coordinator.attach(scrollView: scrollView, tableView: tableView)
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        if let timelineScrollView = nsView as? TimelineScrollView {
            timelineScrollView.bottomContentInset = composerHeight
            if timelineScrollView.syncInsetsIfNeeded() {
                context.coordinator.handleLayoutMetricsChanged()
            }
        }
        context.coordinator.update(parent: self)
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        private static var bottomPinTolerance: CGFloat { 16 }
        private static var headerCellID: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier("chat.timeline.header") }
        private static var rowCellID: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier("chat.timeline.row") }

        var parent: NativeChatTimelineView
        weak var scrollView: TimelineScrollView?
        weak var tableView: NSTableView?

        private var lastRoomID: String
        private var displayedRowIDs: [String] = []
        private var hasCompletedInitialScroll = false
        private var followsTail = true
        private var isLiveScrolling = false
        private var suppressScrollCallbacks = false
        private var isAdjustingLayout = false
        private var isAnimatingBottomAppend = false
        private var appendAnimationGeneration: UInt64 = 0
        private var lastObservedOriginY: CGFloat = 0
        private var lastLatestRequest = 0
        private var lastOwnSendScrollRequest = 0
        private var lastFocusedRowID: String?
        private var didTriggerNearTop = false
        private var didTriggerNearBottom = false
        private var observers: [NSObjectProtocol] = []
        private var deferredBottomTask: Task<Void, Never>?
        private var visibilityUpdate: Task<Void, Never>?

        init(parent: NativeChatTimelineView) {
            self.parent = parent
            self.lastRoomID = parent.roomID
            self.lastLatestRequest = parent.latestRequest
            self.lastOwnSendScrollRequest = parent.ownSendScrollRequest
            super.init()
        }

        func attach(scrollView: TimelineScrollView, tableView: NSTableView) {
            self.scrollView = scrollView
            self.tableView = tableView
            scrollView.onLayoutMetricsChanged = { [weak self] in
                self?.handleLayoutMetricsChanged()
            }
            let nc = NotificationCenter.default

            for name in [
                NSWindow.didBecomeKeyNotification,
                NSWindow.didResignKeyNotification,
                NSWindow.didBecomeMainNotification,
                NSWindow.didResignMainNotification,
                NSWindow.didEndSheetNotification
            ] {
                observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.scheduleVisibilityUpdate() }
                })
            }

            observers.append(nc.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleScrollBoundsChanged() }
            })

            observers.append(nc.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleLayoutMetricsChanged() }
            })

            observers.append(nc.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: tableView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleLayoutMetricsChanged() }
            })

            observers.append(nc.addObserver(
                forName: NSScrollView.willStartLiveScrollNotification,
                object: scrollView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleLiveScrollStarted() }
            })

            observers.append(nc.addObserver(
                forName: NSScrollView.didEndLiveScrollNotification,
                object: scrollView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleLiveScrollEnded() }
            })
        }

        var canCompensateUpwardRowResize: Bool {
            hasCompletedInitialScroll
                && !followsTail
                && !suppressScrollCallbacks
                && !isAdjustingLayout
                && !isAnimatingBottomAppend
        }

        func recordCompensatedOriginY(_ originY: CGFloat) {
            lastObservedOriginY = originY
        }

        func detach() {
            deferredBottomTask?.cancel()
            deferredBottomTask = nil
            visibilityUpdate?.cancel()
            visibilityUpdate = nil
            scrollView?.onLayoutMetricsChanged = nil
            if let timelineTable = tableView as? TimelineTableView {
                timelineTable.shouldCompensateUpwardAnchor = nil
                timelineTable.onAnchorCompensated = nil
            }
            let nc = NotificationCenter.default
            for observer in observers {
                nc.removeObserver(observer)
            }
            observers.removeAll()
            tableView?.dataSource = nil
            tableView?.delegate = nil
            tableView = nil
            scrollView = nil
        }

        private func revealTableIfNeeded(_ tableView: NSTableView) {
            guard tableView.alphaValue < 1 else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tableView.alphaValue = 1
            CATransaction.commit()
        }

        // 布局和锚点恢复后再取可见行，跳过表头、输入栏遮挡的行和待发送消息。
        // 连续尺寸变化（如侧边栏展开动画）期间用短防抖合并，避免每帧扫描可见行。
        private func scheduleVisibilityUpdate(debounced: Bool = false) {
            guard tableView != nil else { return }
            if debounced {
                visibilityUpdate?.cancel()
            } else if visibilityUpdate != nil {
                return
            }
            visibilityUpdate = Task { @MainActor [weak self] in
                if debounced {
                    try? await Task.sleep(for: .milliseconds(120))
                }
                guard let self, !Task.isCancelled else { return }
                self.visibilityUpdate = nil
                let visible = self.lastVisibleMessage()
                if self.parent.visibleMessage != visible { self.parent.visibleMessage = visible }
            }
        }

        private func lastVisibleMessage() -> VisibleConversationMessage? {
            guard hasCompletedInitialScroll, let scrollView, let tableView,
                  let window = tableView.window, (window.isKeyWindow || window.isMainWindow), window.attachedSheet == nil else { return nil }
            let clip = scrollView.contentView
            var bounds = clip.bounds
            bounds.origin.y += scrollView.contentInsets.top
            bounds.size.height -= scrollView.contentInsets.top + scrollView.contentInsets.bottom
            guard bounds.size.height > 0 else { return nil }
            let viewport = tableView.convert(bounds, from: clip).intersection(tableView.visibleRect)
            guard !viewport.isEmpty, let rows = Range(tableView.rows(in: viewport)) else { return nil }
            for row in rows.reversed() where row > 0 {
                let index = row - 1
                let rect = tableView.rect(ofRow: row)
                guard rect.height > 0, rect.intersection(viewport).height >= min(24, rect.height),
                      displayedRowIDs.indices.contains(index), parent.model.rows.indices.contains(index),
                      parent.model.rows[index].id == displayedRowIDs[index],
                      case .committed(.message(let message, _)) = parent.model.rows[index] else { continue }
                return .init(roomID: parent.roomID, timelineRevision: parent.revision, messageID: message.id)
            }
            return nil
        }

        func update(parent: NativeChatTimelineView) {
            self.parent = parent
            guard let scrollView, let tableView else { return }

            if parent.roomID != lastRoomID {
                lastRoomID = parent.roomID
                deferredBottomTask?.cancel()
                deferredBottomTask = nil
                displayedRowIDs = []
                hasCompletedInitialScroll = false
                followsTail = !parent.historical
                lastFocusedRowID = nil
                didTriggerNearTop = false
                didTriggerNearBottom = false
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                tableView.alphaValue = 0
                CATransaction.commit()
            }

            defer { scheduleVisibilityUpdate() }
            let nextRowIDs = parent.rowIDs
            let structuralUpdate = ChatTimelineStructuralUpdate.classify(
                previous: displayedRowIDs,
                next: nextRowIDs,
                hasCompletedInitialScroll: hasCompletedInitialScroll,
                isHistoricalMode: parent.historical || parent.focusedMessageID != nil
            )

            applyStructuralUpdate(structuralUpdate, nextRowIDs: nextRowIDs, scrollView: scrollView, tableView: tableView)

            if parent.latestRequest != lastLatestRequest {
                lastLatestRequest = parent.latestRequest
                followsTail = true
                scrollToBottom(scrollView: scrollView, tableView: tableView)
                scheduleDeferredBottomAlignment()
            } else if parent.ownSendScrollRequest != lastOwnSendScrollRequest {
                lastOwnSendScrollRequest = parent.ownSendScrollRequest
                if !parent.historical {
                    followsTail = true
                    scrollToBottom(scrollView: scrollView, tableView: tableView)
                    scheduleDeferredBottomAlignment()
                }
            }

            if let targetRowID = resolvedFocusRowID(for: parent.focusedMessageID, in: parent.model.rows),
               targetRowID != lastFocusedRowID,
               let idx = displayedRowIDs.firstIndex(of: targetRowID)
            {
                lastFocusedRowID = targetRowID
                followsTail = false
                scrollToMessage(at: idx, scrollView: scrollView, tableView: tableView)
                if !hasCompletedInitialScroll && scrollView.contentView.bounds.height > 1 && scrollView.contentView.bounds.width > 1 {
                    hasCompletedInitialScroll = true
                }
                revealTableIfNeeded(tableView)
            } else if parent.focusedMessageID == nil {
                lastFocusedRowID = nil
            }
        }

        private func handleLiveScrollStarted() {
            isLiveScrolling = true
            isAnimatingBottomAppend = false
            followsTail = false
            deferredBottomTask?.cancel()
            deferredBottomTask = nil
            if parent.focusedMessageID != nil {
                parent.focusedMessageID = nil
            }
        }

        private func handleLiveScrollEnded() {
            isLiveScrolling = false
            guard let scrollView, let tableView, hasCompletedInitialScroll else { return }
            scheduleVisibilityUpdate()
            followsTail = distanceFromBottom(scrollView: scrollView, tableView: tableView) <= 20 && !parent.historical
        }

        func handleLayoutMetricsChanged() {
            guard !suppressScrollCallbacks, !isAdjustingLayout,
                  let scrollView, let tableView,
                  scrollView.contentView.bounds.height > 1,
                  scrollView.contentView.bounds.width > 1,
                  !displayedRowIDs.isEmpty else { return }

            isAdjustingLayout = true
            defer {
                isAdjustingLayout = false
            }

            if !hasCompletedInitialScroll {
                hasCompletedInitialScroll = true
                if let targetRowID = resolvedFocusRowID(for: parent.focusedMessageID, in: parent.model.rows),
                   let idx = displayedRowIDs.firstIndex(of: targetRowID)
                {
                    lastFocusedRowID = targetRowID
                    followsTail = false
                    scrollToMessage(at: idx, scrollView: scrollView, tableView: tableView)
                } else if !parent.historical {
                    followsTail = true
                    scrollToBottom(scrollView: scrollView, tableView: tableView)
                    scheduleDeferredBottomAlignment()
                }
                revealTableIfNeeded(tableView)
                scheduleVisibilityUpdate()
            } else if followsTail && !isLiveScrolling && !isAnimatingBottomAppend && !parent.historical && parent.focusedMessageID == nil,
                      distanceFromBottom(scrollView: scrollView, tableView: tableView) > 1
            {
                pinToBottomFast(scrollView: scrollView, tableView: tableView)
                scheduleVisibilityUpdate(debounced: true)
            } else {
                scheduleVisibilityUpdate(debounced: true)
            }
        }

        /// 已完成首帧落底后的轻量贴底：单次直达 `maxY`，不在侧边栏动画或窗口缩放期间重复跑 5 轮 `scrollRowToVisible`。
        private func pinToBottomFast(scrollView: NSScrollView, tableView: NSTableView) {
            guard !displayedRowIDs.isEmpty else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            withoutScrollCallbacks {
                let clipView = scrollView.contentView
                clipView.contentInsets = scrollView.contentInsets
                let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                clipView.scroll(to: NSPoint(x: 0, y: maxY))
                scrollView.reflectScrolledClipView(clipView)
                lastObservedOriginY = clipView.bounds.origin.y
            }
            CATransaction.commit()
        }

        /// `NSTableView.usesAutomaticRowHeights` 搭配 `NSHostingView` 会在首次滚动后异步完成末尾行高测量；
        /// 在非用户滚动且仍锁定尾部时，于下一布局轮次再补对齐一次，确保彻底落到底部。
        private func scheduleDeferredBottomAlignment() {
            deferredBottomTask?.cancel()
            deferredBottomTask = Task { @MainActor [weak self] in
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(40))
                guard !Task.isCancelled, let self,
                      self.followsTail, !self.isLiveScrolling,
                      !self.parent.historical, self.parent.focusedMessageID == nil,
                      let scrollView = self.scrollView, let tableView = self.tableView,
                      scrollView.contentView.bounds.height > 1 else { return }
                if self.distanceFromBottom(scrollView: scrollView, tableView: tableView) > 1 {
                    self.scrollToBottom(scrollView: scrollView, tableView: tableView)
                }
                self.scheduleVisibilityUpdate()
            }
        }

        private func shouldAutoFollowIncomingTail(scrollView: NSScrollView, tableView: NSTableView) -> Bool {
            guard hasCompletedInitialScroll,
                  !isLiveScrolling,
                  !parent.historical,
                  parent.focusedMessageID == nil else {
                return false
            }
            return followsTail || distanceFromBottom(scrollView: scrollView, tableView: tableView) <= Self.bottomPinTolerance
        }

        private func applyStructuralUpdate(
            _ update: ChatTimelineStructuralUpdate,
            nextRowIDs: [String],
            scrollView: NSScrollView,
            tableView: NSTableView
        ) {
            switch update {
            case .contentOnly:
                return

            case .snapToBottom:
                displayedRowIDs = nextRowIDs
                withoutScrollCallbacks {
                    tableView.reloadData()
                }
                if !displayedRowIDs.isEmpty
                    && scrollView.contentView.bounds.height > 1
                    && scrollView.contentView.bounds.width > 1
                {
                    hasCompletedInitialScroll = true
                    if let targetRowID = resolvedFocusRowID(for: parent.focusedMessageID, in: parent.model.rows),
                       let idx = displayedRowIDs.firstIndex(of: targetRowID)
                    {
                        lastFocusedRowID = targetRowID
                        followsTail = false
                        scrollToMessage(at: idx, scrollView: scrollView, tableView: tableView)
                    } else if !parent.historical {
                        followsTail = true
                        scrollToBottom(scrollView: scrollView, tableView: tableView)
                        scheduleDeferredBottomAlignment()
                    }
                    revealTableIfNeeded(tableView)
                }

            case .appendBottom(let oldCount, let newCount):
                let insertedCount = newCount - oldCount
                let shouldFollowBottom = shouldAutoFollowIncomingTail(scrollView: scrollView, tableView: tableView)
                let shouldAnimate = shouldFollowBottom && hasCompletedInitialScroll && insertedCount > 0 && insertedCount <= 3
                displayedRowIDs = nextRowIDs
                let range = IndexSet(integersIn: (oldCount + 1)..<(newCount + 1))
                withoutScrollCallbacks {
                    tableView.insertRows(at: range, withAnimation: shouldAnimate ? [.effectFade, .slideUp] : [])
                }
                if shouldFollowBottom {
                    followsTail = true
                    if shouldAnimate {
                        animateScrollToBottom(scrollView: scrollView, tableView: tableView)
                    } else {
                        scrollToBottom(scrollView: scrollView, tableView: tableView)
                        scheduleDeferredBottomAlignment()
                    }
                }
                if !hasCompletedInitialScroll
                    && !displayedRowIDs.isEmpty
                    && scrollView.contentView.bounds.height > 1
                    && scrollView.contentView.bounds.width > 1
                {
                    hasCompletedInitialScroll = true
                    revealTableIfNeeded(tableView)
                }

            case .slideAppendBottom(let removedHeadCount, let insertedTailCount):
                let clipView = scrollView.contentView
                let oldCount = displayedRowIDs.count
                let retainedCount = oldCount - removedHeadCount
                let newCount = nextRowIDs.count
                let shouldFollowBottom = shouldAutoFollowIncomingTail(scrollView: scrollView, tableView: tableView)

                let visibleRows = tableView.rows(in: clipView.bounds)
                var anchorOldItem: Int?
                var anchorOffsetFromTop: CGFloat = 0
                if visibleRows.length > 0 {
                    let startRow = max(1, visibleRows.location)
                    let endRow = min(oldCount, visibleRows.location + visibleRows.length - 1)
                    if startRow <= endRow {
                        for row in startRow...endRow where (row - 1) >= removedHeadCount {
                            anchorOldItem = row - 1
                            anchorOffsetFromTop = tableView.rect(ofRow: row).minY - clipView.bounds.origin.y
                            break
                        }
                    }
                }

                displayedRowIDs = nextRowIDs
                let removeRange = IndexSet(integersIn: 1..<(removedHeadCount + 1))
                let insertRange = insertedTailCount > 0 ? IndexSet(integersIn: (retainedCount + 1)..<(newCount + 1)) : IndexSet()
                withoutScrollCallbacks {
                    tableView.beginUpdates()
                    if !removeRange.isEmpty {
                        tableView.removeRows(at: removeRange, withAnimation: [])
                    }
                    if !insertRange.isEmpty {
                        tableView.insertRows(at: insertRange, withAnimation: [])
                    }
                    tableView.endUpdates()
                    tableView.layoutSubtreeIfNeeded()
                    if shouldFollowBottom {
                        followsTail = true
                        if insertedTailCount > 0 && insertedTailCount <= 3 {
                            if let anchorOldItem {
                                let newIdx = anchorOldItem - removedHeadCount
                                let targetY = tableView.rect(ofRow: newIdx + 1).minY - anchorOffsetFromTop
                                let minY = -scrollView.contentInsets.top
                                let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                                clipView.scroll(to: NSPoint(x: 0, y: min(max(minY, targetY), maxY)))
                                scrollView.reflectScrolledClipView(clipView)
                                lastObservedOriginY = clipView.bounds.origin.y
                            }
                        }
                    } else if let anchorOldItem {
                        let newIdx = anchorOldItem - removedHeadCount
                        let targetY = tableView.rect(ofRow: newIdx + 1).minY - anchorOffsetFromTop
                        let minY = -scrollView.contentInsets.top
                        let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                        clipView.scroll(to: NSPoint(x: 0, y: min(max(minY, targetY), maxY)))
                        scrollView.reflectScrolledClipView(clipView)
                        lastObservedOriginY = clipView.bounds.origin.y
                    }
                }
                if shouldFollowBottom {
                    if insertedTailCount > 0 && insertedTailCount <= 3 {
                        animateScrollToBottom(scrollView: scrollView, tableView: tableView)
                    } else {
                        scrollToBottom(scrollView: scrollView, tableView: tableView)
                        scheduleDeferredBottomAlignment()
                    }
                }

            case .prependTop(let oldCount, let newCount):
                applyPrependBatch(
                    insertedHeadCount: newCount - oldCount,
                    removedTailCount: 0,
                    nextRowIDs: nextRowIDs,
                    scrollView: scrollView,
                    tableView: tableView
                )

            case .slidePrependTop(let insertedHeadCount, let removedTailCount):
                applyPrependBatch(
                    insertedHeadCount: insertedHeadCount,
                    removedTailCount: removedTailCount,
                    nextRowIDs: nextRowIDs,
                    scrollView: scrollView,
                    tableView: tableView
                )

            case .reanchor:
                let clipView = scrollView.contentView
                let shouldFollowTailOnReanchor = !nextRowIDs.isEmpty
                    && shouldAutoFollowIncomingTail(scrollView: scrollView, tableView: tableView)

                let nextIDSet = Set(nextRowIDs)
                let visibleRows = tableView.rows(in: clipView.bounds)
                var anchorID: String?
                var anchorOffsetFromTop: CGFloat = 0
                if visibleRows.length > 0 {
                    let startRow = max(1, visibleRows.location)
                    let endRow = min(displayedRowIDs.count, visibleRows.location + visibleRows.length - 1)
                    if startRow <= endRow {
                        for row in startRow...endRow {
                            let candidateID = displayedRowIDs[row - 1]
                            if nextIDSet.contains(candidateID) {
                                anchorID = candidateID
                                anchorOffsetFromTop = tableView.rect(ofRow: row).minY - clipView.bounds.origin.y
                                break
                            }
                        }
                    }
                }

                displayedRowIDs = nextRowIDs
                withoutScrollCallbacks {
                    tableView.reloadData()
                    tableView.layoutSubtreeIfNeeded()
                    if shouldFollowTailOnReanchor {
                        followsTail = true
                        scrollToBottom(scrollView: scrollView, tableView: tableView)
                        scheduleDeferredBottomAlignment()
                    } else if let anchorID, let newIdx = displayedRowIDs.firstIndex(of: anchorID) {
                        let targetY = tableView.rect(ofRow: newIdx + 1).minY - anchorOffsetFromTop
                        let minY = -scrollView.contentInsets.top
                        let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                        let clampedY = min(max(minY, targetY), maxY)
                        clipView.scroll(to: NSPoint(x: 0, y: clampedY))
                        scrollView.reflectScrolledClipView(clipView)
                        lastObservedOriginY = clipView.bounds.origin.y
                    }
                }
            }
        }

        private func applyPrependBatch(
            insertedHeadCount: Int,
            removedTailCount: Int,
            nextRowIDs: [String],
            scrollView: NSScrollView,
            tableView: NSTableView
        ) {
            followsTail = false
            let clipView = scrollView.contentView
            let oldCount = displayedRowIDs.count
            let retainedCount = oldCount - removedTailCount
            let viewportTop = clipView.bounds.origin.y + scrollView.contentInsets.top

            let visibleRows = tableView.rows(in: clipView.bounds)
            var anchorOldItem: Int?
            var anchorOffsetFromTop: CGFloat = 0
            if visibleRows.length > 0 {
                let startRow = max(1, visibleRows.location)
                let endRow = min(retainedCount, visibleRows.location + visibleRows.length - 1)
                if startRow <= endRow {
                    for row in startRow...endRow {
                        let rect = tableView.rect(ofRow: row)
                        if rect.maxY > viewportTop + 1 {
                            anchorOldItem = row - 1
                            anchorOffsetFromTop = rect.minY - clipView.bounds.origin.y
                            break
                        }
                    }
                    if anchorOldItem == nil {
                        anchorOldItem = startRow - 1
                        anchorOffsetFromTop = tableView.rect(ofRow: startRow).minY - clipView.bounds.origin.y
                    }
                }
            }

            displayedRowIDs = nextRowIDs
            let removeRange = removedTailCount > 0 ? IndexSet(integersIn: (retainedCount + 1)..<(oldCount + 1)) : IndexSet()
            let insertRange = IndexSet(integersIn: 1..<(insertedHeadCount + 1))

            withoutScrollCallbacks {
                tableView.beginUpdates()
                if !removeRange.isEmpty {
                    tableView.removeRows(at: removeRange, withAnimation: [])
                }
                tableView.insertRows(at: insertRange, withAnimation: [])
                tableView.endUpdates()
                tableView.layoutSubtreeIfNeeded()
                if let anchorOldItem {
                    let newIdx = anchorOldItem + insertedHeadCount
                    let targetY = tableView.rect(ofRow: newIdx + 1).minY - anchorOffsetFromTop
                    let minY = -scrollView.contentInsets.top
                    let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                    clipView.scroll(to: NSPoint(x: 0, y: min(max(minY, targetY), maxY)))
                    scrollView.reflectScrolledClipView(clipView)
                    lastObservedOriginY = clipView.bounds.origin.y
                }
            }

            let distTop = clipView.bounds.origin.y + scrollView.contentInsets.top
            let visibleHeight = clipView.bounds.height - scrollView.contentInsets.bottom
            let threshold = max(600, visibleHeight * 1.5)
            if distTop > threshold {
                didTriggerNearTop = false
            }
        }

        private func withoutScrollCallbacks(_ block: () -> Void) {
            suppressScrollCallbacks = true
            defer { suppressScrollCallbacks = false }
            block()
        }

        private func maxScrollOriginY(scrollView: NSScrollView, tableView: NSTableView) -> CGFloat {
            let clipView = scrollView.contentView
            let insets = clipView.contentInsets
            let visibleHeight = clipView.bounds.height - insets.bottom
            let candidate = max(-insets.top, tableView.frame.height - visibleHeight)
            return clipView.constrainBoundsRect(
                NSRect(origin: NSPoint(x: 0, y: candidate), size: clipView.bounds.size)
            ).origin.y
        }

        private func distanceFromBottom(scrollView: NSScrollView, tableView: NSTableView) -> CGFloat {
            let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
            return max(0, maxY - scrollView.contentView.bounds.origin.y)
        }

        private func scrollToMessage(at itemIndex: Int, scrollView: NSScrollView, tableView: NSTableView) {
            let targetRow = itemIndex + 1
            guard targetRow < tableView.numberOfRows else { return }
            withoutScrollCallbacks {
                tableView.layoutSubtreeIfNeeded()
                tableView.scrollRowToVisible(targetRow)
                tableView.layoutSubtreeIfNeeded()
                let rowRect = tableView.rect(ofRow: targetRow)
                let clipView = scrollView.contentView
                clipView.contentInsets = scrollView.contentInsets
                let visibleHeight = clipView.bounds.height - clipView.contentInsets.bottom
                let centeredY = rowRect.midY - visibleHeight * 0.5
                let minY = -clipView.contentInsets.top
                let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                clipView.scroll(to: NSPoint(x: 0, y: min(max(minY, centeredY), maxY)))
                scrollView.reflectScrolledClipView(clipView)
                lastObservedOriginY = clipView.bounds.origin.y
            }
        }

        private func animateScrollToBottom(scrollView: NSScrollView, tableView: NSTableView) {
            guard !displayedRowIDs.isEmpty else { return }
            let clipView = scrollView.contentView
            clipView.contentInsets = scrollView.contentInsets
            tableView.layoutSubtreeIfNeeded()
            let targetY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
            appendAnimationGeneration &+= 1
            let generation = appendAnimationGeneration
            isAnimatingBottomAppend = true

            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.24
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                context.allowsImplicitAnimation = true
                clipView.animator().setBoundsOrigin(NSPoint(x: 0, y: targetY))
                scrollView.reflectScrolledClipView(clipView)
            }, completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.appendAnimationGeneration == generation else { return }
                    self.isAnimatingBottomAppend = false
                    self.lastObservedOriginY = clipView.bounds.origin.y
                    if self.followsTail, !self.isLiveScrolling, !self.parent.historical,
                       self.distanceFromBottom(scrollView: scrollView, tableView: tableView) > 1 {
                        self.pinToBottomFast(scrollView: scrollView, tableView: tableView)
                    }
                    self.scheduleVisibilityUpdate()
                }
            })
        }

        private func scrollToBottom(scrollView: NSScrollView, tableView: NSTableView) {
            guard !displayedRowIDs.isEmpty else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            withoutScrollCallbacks {
                let clipView = scrollView.contentView
                clipView.contentInsets = scrollView.contentInsets
                for _ in 0..<5 {
                    let previousHeight = tableView.frame.height
                    tableView.scrollRowToVisible(displayedRowIDs.count)
                    let maxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                    clipView.scroll(to: NSPoint(x: 0, y: maxY))
                    scrollView.reflectScrolledClipView(clipView)
                    let settledMaxY = maxScrollOriginY(scrollView: scrollView, tableView: tableView)
                    if abs(settledMaxY - clipView.bounds.origin.y) <= 0.5,
                       abs(tableView.frame.height - previousHeight) <= 0.5 {
                        break
                    }
                }
                lastObservedOriginY = clipView.bounds.origin.y
            }
            CATransaction.commit()
        }

        private func isUserScrollEvent(in scrollView: NSScrollView) -> Bool {
            guard let event = NSApp.currentEvent else { return false }
            switch event.type {
            case .scrollWheel:
                return true
            case .leftMouseDragged, .leftMouseDown:
                guard event.window === scrollView.window,
                      let scroller = scrollView.verticalScroller, !scroller.isHidden else { return false }
                let point = scroller.convert(event.locationInWindow, from: nil)
                return scroller.bounds.insetBy(dx: -8, dy: -8).contains(point)
            case .keyDown:
                return scrollView.window?.firstResponder === scrollView.documentView
                    || scrollView.window?.firstResponder === scrollView
            default:
                return false
            }
        }

        private func handleScrollBoundsChanged() {
            guard !suppressScrollCallbacks, hasCompletedInitialScroll,
                  let scrollView, let tableView else { return }
            scheduleVisibilityUpdate()
            let insets = scrollView.contentView.contentInsets
            let visibleHeight = scrollView.contentView.bounds.height - insets.bottom
            guard visibleHeight > 0 else { return }

            let currentY = scrollView.contentView.bounds.origin.y
            let scrolledUpward = currentY < lastObservedOriginY - 1
            let scrolledDownward = currentY > lastObservedOriginY + 1
            lastObservedOriginY = currentY

            let distBottom = distanceFromBottom(scrollView: scrollView, tableView: tableView)
            let distTop = currentY + insets.top
            let userDriven = isLiveScrolling || isUserScrollEvent(in: scrollView)

            // 仅在真实用户输入滚动（触控板/鼠标滚轮/拖动滚动条/键盘）时更新 followsTail，
            // 避免 AppKit 内部约束或自动行高测量调整 bounds 时误把 followsTail 置为 false。
            // 只要用户主动向上滚（即便只挪动几个点），立即解除 followsTail，避免被反向拉回底部。
            if userDriven && (isLiveScrolling || scrolledUpward || scrolledDownward) {
                if scrolledUpward {
                    followsTail = false
                    isAnimatingBottomAppend = false
                } else {
                    followsTail = distBottom <= 20 && !parent.historical
                }
                if scrolledUpward, parent.focusedMessageID != nil {
                    parent.focusedMessageID = nil
                }
            }

            guard tableView.frame.height > visibleHeight else { return }
            guard userDriven && (isLiveScrolling || scrolledUpward || scrolledDownward) else { return }
            let threshold = max(600, visibleHeight * 1.5)

            let nearTop = distTop <= threshold
            if nearTop && !didTriggerNearTop && parent.canLoadOlder {
                didTriggerNearTop = true
                parent.historyRequest &+= 1
            } else if !nearTop {
                didTriggerNearTop = false
            }

            let nearBottom = distBottom <= threshold
            if nearBottom && !didTriggerNearBottom && parent.canLoadNewer {
                didTriggerNearBottom = true
                parent.newerHistoryRequest &+= 1
            } else if !nearBottom {
                didTriggerNearBottom = false
            }
        }

        // MARK: NSTableViewDataSource & NSTableViewDelegate

        func numberOfRows(in tableView: NSTableView) -> Int {
            displayedRowIDs.count + 1
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            if row == 0 {
                let cell = (tableView.makeView(withIdentifier: Self.headerCellID, owner: self) as? TimelineHostingTableCellView<Header>)
                    ?? {
                        let created = TimelineHostingTableCellView<Header>()
                        created.identifier = Self.headerCellID
                        return created
                    }()
                cell.configure(rootView: parent.header)
                return cell
            }

            let rowID = displayedRowIDs[row - 1]
            let content = ChatObservedTimelineCell(rowID: rowID, model: parent.model, row: parent.row)
            let cell = (tableView.makeView(withIdentifier: Self.rowCellID, owner: self) as? TimelineHostingTableCellView<ChatObservedTimelineCell<Row>>)
                ?? {
                    let created = TimelineHostingTableCellView<ChatObservedTimelineCell<Row>>()
                    created.identifier = Self.rowCellID
                    return created
                }()
            cell.configure(rootView: content)
            return cell
        }
    }
}

#endif
