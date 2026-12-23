#if canImport(UIKit)
import Combine
import Foundation
import IMClientKit
import SwiftUI
import Testing
import UIKit
@testable import IMApp

@Suite(.serialized)
@MainActor
struct ChatTimelineDockArchitectureTests {
    @MainActor
    private final class HarnessModel: ObservableObject {
        @Published var path: [String] = []
        @Published var items: [ConversationTimelineItem] = []
        @Published var revision: UInt64 = 0
        @Published var showsStagedStrip = false
        @Published var trayHeight: CGFloat = 0
        @Published var keepsTrayVisible = false
        @Published var focusedMessageID: String? = nil
        @Published var toggleRequest: (id: Int, tray: String)? = nil
        @Published var canLoadOlder = false
        let dockController = ChatBottomDockController()
    }

    private struct HarnessDetailView: View {
        @ObservedObject var model: HarnessModel
        @State private var visibleMessage: VisibleConversationMessage?
        @State private var followsOwnSend = false

        var body: some View {
            ChatTimelineScroll(
                snapshot: .init(timeline: model.items, pending: [], revision: model.revision),
                roomID: "room-arch-test",
                visibleMessage: $visibleMessage,
                historical: false,
                focusedMessageID: $model.focusedMessageID,
                followsOwnSend: $followsOwnSend,
                latestRequest: 0,
                canLoadOlder: model.canLoadOlder,
                loadOlder: {},
                bottomTrayHeight: model.trayHeight,
                bottomTrayContentHeight: model.trayHeight,
                keepsTrayVisible: model.keepsTrayVisible,
                isKeyboardTrackingEnabled: true,
                bottomTrayAnimation: ChatBottomDockAnimation(duration: 0.28, token: 1),
                dockController: model.dockController
            ) {
                if model.canLoadOlder {
                    Text("加载更早消息")
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                } else {
                    EmptyView()
                }
            } row: { row in
                let isTall = row.id.hasSuffix("26")
                    || row.id.hasSuffix("27")
                    || row.id.hasSuffix("28")
                    || row.id.hasSuffix("29")
                    || row.id.hasSuffix("30")
                Text("Message \(row.id)")
                    .frame(maxWidth: .infinity, minHeight: isTall ? 240 : 88, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            } composer: {
                MessageComposerPanel {
                    VStack(spacing: 6) {
                        if model.showsStagedStrip {
                            Color.green.opacity(0.2)
                                .frame(height: 116)
                        }
                        Color.blue.opacity(0.2)
                            .frame(height: 52)
                    }
                }
            } bottomTray: {
                if model.trayHeight > 0 || model.keepsTrayVisible {
                    Color.gray.opacity(0.15)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Color.clear
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .navigationTitle("测试会话")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private struct HarnessRootShell: View {
        @ObservedObject var model: HarnessModel

        var body: some View {
            NavigationStack(path: $model.path) {
                TabView {
                    Color.white
                        .tabItem { Label("消息", systemImage: "message") }
                }
                .navigationDestination(for: String.self) { _ in
                    HarnessDetailView(model: model)
                }
            }
        }
    }

    private func makeItems(count: Int) -> [ConversationTimelineItem] {
        (1...count).map { i in
            .activity(
                .init(
                    id: "row-\(i)",
                    timelineSequence: UInt64(i),
                    kind: .directMessageRestricted,
                    createdAt: Date(timeIntervalSince1970: TimeInterval(i * 60))
                )
            )
        }
    }

    private func findCollectionView(in view: UIView) -> UICollectionView? {
        if let cv = view as? UICollectionView { return cv }
        for sub in view.subviews {
            if let found = findCollectionView(in: sub) { return found }
        }
        return nil
    }

    private func settle(ticks: Int = 20) async throws {
        for _ in 0..<ticks {
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    private func assertGeometryAligned(
        window: UIWindow,
        collectionView: UICollectionView,
        lastItemIndex: Int,
        expectedBottomOffset: CGFloat,
        checkTailAboveComposer: Bool = true,
        context: String
    ) throws {
        let hostView = try #require(collectionView.superview)
        let composerView = try #require(hostView.subviews.last)
        let composerInWindow = composerView.convert(composerView.bounds, to: window)
        let windowBottom = window.bounds.maxY

        // 1. Composer sits at exact expected offset from bottom edge
        #expect(
            abs((windowBottom - composerInWindow.maxY) - expectedBottomOffset) <= 1.0,
            "[\(context)] Composer bottom offset expected \(expectedBottomOffset), got \(windowBottom - composerInWindow.maxY)"
        )

        // 2. adjustedContentInset.bottom matches exact distance from window bottom to composer top
        let expectedAdjustedBottom = windowBottom - composerInWindow.minY
        #expect(
            abs(collectionView.adjustedContentInset.bottom - expectedAdjustedBottom) <= 1.0,
            "[\(context)] adjustedContentInset.bottom expected \(expectedAdjustedBottom), got \(collectionView.adjustedContentInset.bottom)"
        )

        // 3. Tail message sits completely above composer (0pt hidden under composer)
        if checkTailAboveComposer {
            let lastAttrs = try #require(
                collectionView.layoutAttributesForItem(at: IndexPath(item: lastItemIndex, section: 1))
            )
            let lastCellInWindow = collectionView.convert(lastAttrs.frame, to: window)
            #expect(
                lastCellInWindow.maxY <= composerInWindow.minY + 1.0,
                "[\(context)] Last message bottom (\(lastCellInWindow.maxY)) hidden under composer top (\(composerInWindow.minY))"
            )
        }
    }

    @Test func fullDockLifecycleMaintainsExactGeometricAlignment() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        let items = makeItems(count: 30)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootVC = UIHostingController(rootView: HarnessRootShell(model: model))
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 6)

        // 1. Push from TabView -> NavigationStack & load tall messages asynchronously
        model.path = ["room-arch-test"]
        try await settle(ticks: 4)
        model.items = items
        model.revision = 1
        try await settle(ticks: 24)

        let collectionView = try #require(findCollectionView(in: rootVC.view))
        let baseBottom = window.safeAreaInsets.bottom

        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            context: "initial-pushed-tall-messages"
        )

        // 2. Dynamic composer growth (+116pt staged media strip) & collapse
        model.showsStagedStrip = true
        try await settle(ticks: 18)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            context: "staged-strip-shown"
        )

        model.showsStagedStrip = false
        try await settle(ticks: 18)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            context: "staged-strip-dismissed"
        )

        // 3. Open bottom options tray (200pt) & close
        model.keepsTrayVisible = true
        model.trayHeight = 200
        try await settle(ticks: 20)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom + 200,
            context: "options-tray-open"
        )

        model.keepsTrayVisible = false
        model.trayHeight = 0
        try await settle(ticks: 20)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            context: "options-tray-closed"
        )

        // 4. Synthetic keyboard show (336pt, curve 7) -> stage options tray (200pt) -> keyboard hide -> tray close
        let kbHeight: CGFloat = 336
        let kbFrame = CGRect(
            x: 0,
            y: window.bounds.maxY - kbHeight,
            width: window.bounds.width,
            height: kbHeight
        )
        NotificationCenter.default.post(
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            userInfo: [
                UIResponder.keyboardFrameEndUserInfoKey: kbFrame,
                UIResponder.keyboardAnimationDurationUserInfoKey: 0.25,
                UIResponder.keyboardAnimationCurveUserInfoKey: UInt(7)
            ]
        )
        try await settle(ticks: 18)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: kbHeight,
            context: "keyboard-open-curve7"
        )

        // Switch keyboard -> options tray (200pt) with zero dip
        model.dockController.stagePendingTrayHeight(200)
        model.keepsTrayVisible = true
        model.trayHeight = 200
        NotificationCenter.default.post(
            name: UIResponder.keyboardWillHideNotification,
            object: nil,
            userInfo: [
                UIResponder.keyboardFrameEndUserInfoKey: CGRect(x: 0, y: window.bounds.maxY, width: window.bounds.width, height: kbHeight),
                UIResponder.keyboardAnimationDurationUserInfoKey: 0.25,
                UIResponder.keyboardAnimationCurveUserInfoKey: UInt(7)
            ]
        )
        try await settle(ticks: 18)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom + 200,
            context: "keyboard-to-options-tray"
        )

        // Dismiss tray back to closed
        model.keepsTrayVisible = false
        model.trayHeight = 0
        try await settle(ticks: 18)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            context: "final-closed"
        )
    }

    @Test func readingHistoryPreservesScrollPositionWhileMaintainingExactInset() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        let items = makeItems(count: 30)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootVC = UIHostingController(rootView: HarnessRootShell(model: model))
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 6)
        model.path = ["room-arch-test"]
        try await settle(ticks: 4)
        model.items = items
        model.revision = 1
        try await settle(ticks: 24)

        let collectionView = try #require(findCollectionView(in: rootVC.view))
        let baseBottom = window.safeAreaInsets.bottom

        // User drags far up into message history
        let historyOffsetY: CGFloat = 120
        collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
        collectionView.setContentOffset(CGPoint(x: 0, y: historyOffsetY), animated: false)
        collectionView.delegate?.scrollViewDidScroll?(collectionView)
        collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
        try await settle(ticks: 6)

        // Composer grows (+116pt staged strip) while reading history: inset updates, scroll stays at history
        model.showsStagedStrip = true
        try await settle(ticks: 16)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            checkTailAboveComposer: false,
            context: "history-staged-strip"
        )
        #expect(
            abs(collectionView.contentOffset.y - historyOffsetY) <= 8.0,
            "Composer resize while reading history should preserve scroll position (got \(collectionView.contentOffset.y))"
        )

        // Open options tray (200pt) while reading history: inset updates, scroll stays at history
        model.keepsTrayVisible = true
        model.trayHeight = 200
        try await settle(ticks: 18)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom + 200,
            checkTailAboveComposer: false,
            context: "history-options-tray"
        )
        #expect(
            abs(collectionView.contentOffset.y - historyOffsetY) <= 8.0,
            "Opening tray while reading history should not snap to bottom (got \(collectionView.contentOffset.y))"
        )
    }

    @Test func focusedMessageEntryDoesNotSnapToBottomAndMaintainsExactInset() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        let items: [ConversationTimelineItem] = (1...30).map { i in
            ConversationTimelineItem.message(
                .init(
                    id: "msg-\(i)",
                    revision: 1,
                    text: "Focused test message #\(i)",
                    createdAt: Date(timeIntervalSince1970: TimeInterval(i * 60)),
                    isOutgoing: false,
                    isWithdrawn: false
                ),
                timelineSequence: UInt64(i)
            )
        }
        model.focusedMessageID = "msg-6"

        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootVC = UIHostingController(rootView: HarnessRootShell(model: model))
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 6)
        model.path = ["room-arch-test"]
        try await settle(ticks: 4)
        model.items = items
        model.revision = 1
        try await settle(ticks: 24)

        let collectionView = try #require(findCollectionView(in: rootVC.view))
        let baseBottom = window.safeAreaInsets.bottom

        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            checkTailAboveComposer: false,
            context: "focused-search-entry"
        )

        let visibleItems = Set(collectionView.indexPathsForVisibleItems.filter { $0.section == 1 }.map(\.item))
        #expect(
            visibleItems.contains(5),
            "Focused message index 5 (msg-6) should be visible in viewport; visible=\(visibleItems.sorted())"
        )
        #expect(
            !visibleItems.contains(items.count - 1),
            "Focused message entry must not snap to the bottom message"
        )
    }

    private struct RealComposerHarnessView: View {
        @ObservedObject var model: HarnessModel
        @State private var visibleMessage: VisibleConversationMessage?
        @State private var followsOwnSend = false
        @State private var draft = ""
        @State private var activeTray: String? = nil
        @State private var keptTray: String? = nil
        @State private var isKeyboardVisible = false
        @State private var lastKeyboardHeight: CGFloat = 280
        @State private var dockAnim = ChatBottomDockAnimation()

        private func height(for tray: String?) -> CGFloat {
            switch tray {
            case "stickers": return lastKeyboardHeight
            case "options": return 200
            default: return 0
            }
        }

        private func toggleTray(_ tray: String) {
            let next: String? = (activeTray == tray) ? nil : tray
            if next != nil && isKeyboardVisible {
                model.dockController.stagePendingTrayHeight(
                    height(for: next),
                    dismissKeyboardAfterUpdate: true
                )
                keptTray = nil
                activeTray = next
            } else {
                dockAnim = ChatBottomDockAnimation(duration: 0.28, token: dockAnim.token &+ 1)
                keptTray = nil
                activeTray = next
            }
        }

        var body: some View {
            ChatTimelineScroll(
                snapshot: .init(timeline: model.items, pending: [], revision: model.revision),
                roomID: "room-real-kb",
                visibleMessage: $visibleMessage,
                historical: false,
                focusedMessageID: $model.focusedMessageID,
                followsOwnSend: $followsOwnSend,
                latestRequest: 0,
                canLoadOlder: false,
                loadOlder: {},
                bottomTrayHeight: height(for: activeTray),
                bottomTrayContentHeight: height(for: activeTray ?? keptTray),
                keepsTrayVisible: (activeTray ?? keptTray) != nil,
                isKeyboardTrackingEnabled: true,
                bottomTrayAnimation: dockAnim,
                dockController: model.dockController,
                onKeyboardMetricsChanged: { visible, heightAbove in
                    if heightAbove >= 180 { lastKeyboardHeight = heightAbove }
                    isKeyboardVisible = visible
                    if visible, let active = activeTray {
                        keptTray = active
                        activeTray = nil
                    } else if !visible && activeTray == nil {
                        keptTray = nil
                    }
                },
                onKeyboardDidShow: {
                    if keptTray != nil { keptTray = nil }
                },
                onInteractWithTimeline: {
                    if activeTray != nil {
                        dockAnim = ChatBottomDockAnimation(duration: 0.28, token: dockAnim.token &+ 1)
                        keptTray = nil
                        activeTray = nil
                    }
                }
            ) {
                EmptyView()
            } row: { row in
                Text("Message \(row.id)")
                    .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            } composer: {
                MessageComposerPanel {
                    MessageComposerBar(
                        sendState: .unavailable,
                        showsSendButton: false,
                        sendIdentifier: "send",
                        onSend: {},
                        leading: {
                            ComposerFloatingCircle {
                                ComposerOptionsToggleButton(
                                    isImporting: false,
                                    isExpanded: activeTray == "options",
                                    onToggle: { toggleTray("options") }
                                )
                                .frame(width: 52, height: 52)
                            }
                        },
                        trailing: {
                            EmptyView()
                        }
                    ) {
                        Button {
                            toggleTray("stickers")
                        } label: {
                            Image(systemName: "face.smiling")
                                .frame(width: 40, height: 44)
                        }
                        .buttonStyle(.plain)
                        ComposerTextInput(
                            text: $draft,
                            placeholder: "发送消息…",
                            accessibilityLabel: "消息内容",
                            accessibilityHint: ""
                        )
                    }
                }
            } bottomTray: {
                if let displayed = activeTray ?? keptTray {
                    Text("TRAY: \(displayed)")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.orange.opacity(0.2))
                        .background(KeyboardDismissal.PreservedRegion())
                } else {
                    Color.clear
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .onChange(of: model.toggleRequest?.id) { _, _ in
                if let tray = model.toggleRequest?.tray {
                    toggleTray(tray)
                }
            }
        }
    }

    private func findFirstTextInput(in view: UIView) -> UIView? {
        if view is UITextView || view is UITextField { return view }
        for sub in view.subviews {
            if let found = findFirstTextInput(in: sub) { return found }
        }
        return nil
    }

    @Test func realKeyboardDismissAndTraySwitchAnimateSmoothlyWithoutOvershoot() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        let items = makeItems(count: 30)
        model.items = items
        model.revision = 1
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootView = NavigationStack {
            RealComposerHarnessView(model: model)
        }
        .background(KeyboardDismissal())
        let rootVC = UIHostingController(rootView: rootView)
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 20)
        let collectionView = try #require(findCollectionView(in: rootVC.view))
        let hostView = try #require(collectionView.superview)
        let composerView = try #require(hostView.subviews.last)
        let textInput = try #require(findFirstTextInput(in: composerView))
        let baseBottom = window.safeAreaInsets.bottom

        // 1. Composer buttons (+ & Emoji) must be preserved from KeyboardDismissal window tap
        let windowTapDelegate = try #require(
            window.gestureRecognizers?.compactMap { $0.delegate as? KeyboardDismissal.Coordinator }.first
        )
        let composerFrameInWindow = composerView.convert(composerView.bounds, to: window)
        let plusPointInWindow = CGPoint(x: composerFrameInWindow.minX + 38, y: composerFrameInWindow.midY)
        let emojiPointInWindow = CGPoint(x: composerFrameInWindow.minX + 95, y: composerFrameInWindow.midY)
        let hitPlus = try #require(window.hitTest(plusPointInWindow, with: nil))
        let hitEmoji = try #require(window.hitTest(emojiPointInWindow, with: nil))
        #expect(!windowTapDelegate.shouldDismiss(touching: hitPlus, at: hitPlus.convert(plusPointInWindow, from: window)))
        #expect(!windowTapDelegate.shouldDismiss(touching: hitEmoji, at: hitEmoji.convert(emojiPointInWindow, from: window)))

        // 2. Focus real text input -> real software keyboard opens
        textInput.becomeFirstResponder()
        try await settle(ticks: 24)
        let focusedComposerMaxY = composerView.convert(composerView.bounds, to: window).maxY
        let focusedOffsetY = collectionView.contentOffset.y
        let keyboardOffset = window.bounds.maxY - focusedComposerMaxY
        #expect(keyboardOffset > baseBottom + 100, "Real software keyboard should raise composer (got offset \(keyboardOffset))")

        // 3. Tap timeline to dismiss keyboard: composer & collectionView must animate smoothly with zero +180pt overshoot
        window.endEditing(false)
        var dismissCompSamples: [CGFloat] = []
        var dismissScrollSamples: [CGFloat] = []
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(30))
            if let pres = composerView.layer.presentation() {
                dismissCompSamples.append(pres.frame.maxY)
            }
            if let presCV = collectionView.layer.presentation() {
                dismissScrollSamples.append(presCV.bounds.origin.y)
            }
        }
        try await settle(ticks: 10)
        // Must have observed intermediate animation frames (not instant teleport)
        let closedMaxY = window.bounds.maxY - baseBottom
        #expect(
            dismissCompSamples.contains { $0 > focusedComposerMaxY + 10 && $0 < closedMaxY - 10 },
            "Keyboard dismissal must animate composer smoothly; samples=\(dismissCompSamples)"
        )
        // Must NOT violently overshoot upward (previous double-trigger bug jumped +182pt above focusedOffsetY)
        for sampleY in dismissScrollSamples {
            #expect(
                sampleY <= focusedOffsetY + 40,
                "Collection view overshot upward during keyboard dismissal: sample=\(sampleY) vs focused=\(focusedOffsetY)"
            )
        }
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom,
            context: "real-kb-dismissed"
        )

        // 4. Focus keyboard -> switch to Options (+, 200pt): must animate smoothly (not dur=0 snap) and align cleanly
        textInput.becomeFirstResponder()
        try await settle(ticks: 24)
        let kbMaxYBeforeOptions = composerView.convert(composerView.bounds, to: window).maxY
        model.toggleRequest = (1, "options")
        var optCompSamples: [CGFloat] = []
        for _ in 0..<14 {
            try await Task.sleep(for: .milliseconds(30))
            if let pres = composerView.layer.presentation() {
                optCompSamples.append(pres.frame.maxY)
            }
        }
        try await settle(ticks: 10)
        let optionsMaxY = window.bounds.maxY - (baseBottom + 200)
        #expect(
            optCompSamples.contains { $0 > kbMaxYBeforeOptions + 5 && $0 < optionsMaxY - 5 },
            "Keyboard -> Options must animate smoothly (not dur=0 teleport); samples=\(optCompSamples)"
        )
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: baseBottom + 200,
            context: "real-kb-to-options"
        )

        // 5. Focus keyboard -> switch to Stickers (Emoji): composer stays steady at keyboard height with zero dip
        textInput.becomeFirstResponder()
        try await settle(ticks: 24)
        let kbMaxYBeforeStickers = composerView.convert(composerView.bounds, to: window).maxY
        let expectedStickerOffset = window.bounds.maxY - kbMaxYBeforeStickers
        model.toggleRequest = (2, "stickers")
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(30))
            if let pres = composerView.layer.presentation() {
                #expect(
                    abs(pres.frame.maxY - kbMaxYBeforeStickers) <= 2.0,
                    "Keyboard -> Stickers must not dip/jump composer; pres=\(pres.frame.maxY) expected=\(kbMaxYBeforeStickers)"
                )
            }
        }
        try await settle(ticks: 10)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: items.count - 1,
            expectedBottomOffset: expectedStickerOffset,
            context: "real-kb-to-stickers"
        )
    }

    @Test func structuralUpdateClassifiesSlidingWindowSeparatelyFromReanchor() {
        let base = (1...80).map { "row-\($0)" }
        let pureAppend = base + ["row-81"]
        #expect(
            ChatTimelineStructuralUpdate.classify(
                previous: base,
                next: pureAppend,
                hasCompletedInitialScroll: true,
                isHistoricalMode: false
            ) == .appendBottom(oldCount: 80, newCount: 81)
        )

        let slidOne = Array(base.dropFirst()) + ["row-81"]
        #expect(
            ChatTimelineStructuralUpdate.classify(
                previous: base,
                next: slidOne,
                hasCompletedInitialScroll: true,
                isHistoricalMode: false
            ) == .slideAppendBottom(removedHeadCount: 1, insertedTailCount: 1)
        )

        let slidBatch = Array(base.dropFirst(3)) + ["row-81", "row-82", "row-83", "row-84", "row-85"]
        #expect(
            ChatTimelineStructuralUpdate.classify(
                previous: base,
                next: slidBatch,
                hasCompletedInitialScroll: true,
                isHistoricalMode: false
            ) == .slideAppendBottom(removedHeadCount: 3, insertedTailCount: 5)
        )

        // Pending-to-committed handoff in an 80-item window drops only the oldest head row (insertedTailCount == 0)
        // and must NOT fall back to .reanchor / reloadData().
        let withPending = base + ["pending-multi-1"]
        let committedHandoff = Array(base.dropFirst()) + ["pending-multi-1"]
        #expect(
            ChatTimelineStructuralUpdate.classify(
                previous: withPending,
                next: committedHandoff,
                hasCompletedInitialScroll: true,
                isHistoricalMode: false
            ) == .slideAppendBottom(removedHeadCount: 1, insertedTailCount: 0)
        )

        let prepend = ["row-0"] + base
        #expect(
            ChatTimelineStructuralUpdate.classify(
                previous: base,
                next: prepend,
                hasCompletedInitialScroll: true,
                isHistoricalMode: false
            ) == .prependTop(oldCount: 80, newCount: 81)
        )

        let slidePrepend = ["row--2", "row--1", "row-0"] + Array(base.dropLast(3))
        #expect(
            ChatTimelineStructuralUpdate.classify(
                previous: base,
                next: slidePrepend,
                hasCompletedInitialScroll: true,
                isHistoricalMode: false
            ) == .slidePrependTop(insertedHeadCount: 3, removedTailCount: 3)
        )

        var middleDeleted = base
        middleDeleted.remove(at: 40)
        #expect(
            ChatTimelineStructuralUpdate.classify(
                previous: base,
                next: middleDeleted,
                hasCompletedInitialScroll: true,
                isHistoricalMode: false
            ) == .reanchor
        )
    }

    @Test func incomingMessagesAutoScrollOnlyWhenAnchoredAtBottomAndNeverJumpWhenScrolledUp() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootVC = UIHostingController(rootView: HarnessRootShell(model: model))
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 6)
        model.path = ["room-arch-test"]
        try await settle(ticks: 4)

        // Start with 80 items (matching ConversationDetailStore.initialTimelinePageSize = 80)
        // with tall 240pt items near the bottom (ids ending in 26..30).
        var nextSeq: UInt64 = 80
        var currentItems: [ConversationTimelineItem] = (1...80).map { i in
            // Make items 71..80 end in 26..30 cyclically so the tail has 10 tall 240pt image-like bubbles
            let id = i >= 71 ? "row-\(i * 100 + 26 + ((i - 71) % 5))" : "row-\(i)"
            return .activity(
                .init(
                    id: id,
                    timelineSequence: UInt64(i),
                    kind: .directMessageRestricted,
                    createdAt: Date(timeIntervalSince1970: TimeInterval(i * 60))
                )
            )
        }
        model.items = currentItems
        model.revision = 1
        try await settle(ticks: 26)

        let collectionView = try #require(findCollectionView(in: rootVC.view))
        let baseBottom = window.safeAreaInsets.bottom

        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: currentItems.count - 1,
            expectedBottomOffset: baseBottom,
            context: "initial-80-items-tall-tail"
        )

        func makeIncoming(tall: Bool) -> ConversationTimelineItem {
            nextSeq += 1
            let id = tall ? "row-\(nextSeq * 100 + 27)" : "row-\(nextSeq)"
            return .activity(
                .init(
                    id: id,
                    timelineSequence: nextSeq,
                    kind: .directMessageRestricted,
                    createdAt: Date(timeIntervalSince1970: TimeInterval(nextSeq * 60))
                )
            )
        }

        func simulateUserScroll(to y: CGFloat) async throws {
            collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
            collectionView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            collectionView.delegate?.scrollViewDidScroll?(collectionView)
            collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
            try await settle(ticks: 8)
        }

        // 1. At bottom: pure appendBottom (normal + tall 240pt) must auto-scroll flush above composer
        currentItems.append(makeIncoming(tall: false))
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 24)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: currentItems.count - 1,
            expectedBottomOffset: baseBottom,
            context: "at-bottom-pure-append-normal"
        )

        currentItems.append(makeIncoming(tall: true))
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 26)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: currentItems.count - 1,
            expectedBottomOffset: baseBottom,
            context: "at-bottom-pure-append-tall-240pt"
        )

        // 2. At bottom: sliding-window tail append (drop head, append tall tail -> .slideAppendBottom) must auto-scroll
        currentItems = Array(currentItems.dropFirst()) + [makeIncoming(tall: true)]
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 26)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: currentItems.count - 1,
            expectedBottomOffset: baseBottom,
            context: "at-bottom-slide-append-tall"
        )

        // 3. Scrolled up only 50pt (less than 1 bubble, previously broken by wasNearBottom <= 80):
        //    both pure appendBottom and slideAppendBottom MUST NOT jump to bottom.
        let bottomOffsetY = collectionView.contentOffset.y
        let slightUpY = bottomOffsetY - 50
        try await simulateUserScroll(to: slightUpY)

        currentItems.append(makeIncoming(tall: false))
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 22)
        #expect(
            abs(collectionView.contentOffset.y - slightUpY) <= 4.0,
            "Scrolled up 50pt must NOT jump on pure appendBottom (expected ~\(slightUpY), got \(collectionView.contentOffset.y))"
        )

        currentItems = Array(currentItems.dropFirst()) + [makeIncoming(tall: true)]
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 22)
        let currentMaxYAfterSlide = max(
            -collectionView.adjustedContentInset.top,
            collectionView.contentSize.height - (collectionView.bounds.height - collectionView.adjustedContentInset.bottom)
        )
        #expect(
            currentMaxYAfterSlide - collectionView.contentOffset.y >= 150,
            "Scrolled up 50pt must NOT jump to bottom on slideAppendBottom (dist=\(currentMaxYAfterSlide - collectionView.contentOffset.y))"
        )

        // 4. Scrolled up ~1500pt above 10 tall 240pt tail bubbles:
        //    3 consecutive sliding-window incoming messages MUST NOT jump or lose anchor.
        let deepHistoryY = max(-collectionView.adjustedContentInset.top + 80, currentMaxYAfterSlide - 1500)
        try await simulateUserScroll(to: deepHistoryY)
        let visibleBeforeDeep = collectionView.indexPathsForVisibleItems
            .filter { $0.section == 1 }
            .sorted()
        let anchorItemBeforeDeep = try #require(visibleBeforeDeep.first?.item)
        let anchorIDBeforeDeep = currentItems[anchorItemBeforeDeep].id
        let anchorTopInViewportBefore = try #require(
            collectionView.layoutAttributesForItem(at: IndexPath(item: anchorItemBeforeDeep, section: 1))
        ).frame.minY - collectionView.contentOffset.y

        for _ in 0..<3 {
            currentItems = Array(currentItems.dropFirst()) + [makeIncoming(tall: true)]
            model.items = currentItems
            model.revision += 1
            try await settle(ticks: 16)
        }
        let anchorIdxAfterDeep = try #require(currentItems.firstIndex(where: { $0.id == anchorIDBeforeDeep }))
        let anchorTopInViewportAfter = try #require(
            collectionView.layoutAttributesForItem(at: IndexPath(item: anchorIdxAfterDeep, section: 1))
        ).frame.minY - collectionView.contentOffset.y
        #expect(
            abs(anchorTopInViewportAfter - anchorTopInViewportBefore) <= 4.0,
            "Deep history anchor must stay pixel-locked across sliding-window messages (before=\(anchorTopInViewportBefore), after=\(anchorTopInViewportAfter))"
        )

        // 5. Scrolled to very top (item 0, which is evicted by the next sliding message):
        //    must stay at top and NOT jump to bottom.
        let topY = -collectionView.adjustedContentInset.top
        try await simulateUserScroll(to: topY)
        currentItems = Array(currentItems.dropFirst()) + [makeIncoming(tall: false)]
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 20)
        #expect(
            collectionView.contentOffset.y <= topY + 120,
            "Scrolled to very top must stay near top when head row is evicted (y=\(collectionView.contentOffset.y), top=\(topY))"
        )

        // 6. Scroll back down to the very bottom: auto-scroll MUST cleanly re-engage!
        let freshMaxY = max(
            -collectionView.adjustedContentInset.top,
            collectionView.contentSize.height - (collectionView.bounds.height - collectionView.adjustedContentInset.bottom)
        )
        try await simulateUserScroll(to: freshMaxY)
        currentItems = Array(currentItems.dropFirst()) + [makeIncoming(tall: true)]
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 26)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: currentItems.count - 1,
            expectedBottomOffset: baseBottom,
            context: "returned-to-bottom-resumes-auto-scroll"
        )
    }

    @Test func shortScrollableListWithKeyboardOpenDoesNotJumpWhenScrolledUp() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootVC = UIHostingController(rootView: HarnessRootShell(model: model))
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 6)
        model.path = ["room-arch-test"]
        try await settle(ticks: 4)

        // 7 items (~728pt) is shorter than full screen height (bounds.height ~852pt),
        // yet scrollable by ~300pt when the keyboard (336pt) is open.
        var currentItems = makeItems(count: 7)
        model.items = currentItems
        model.revision = 1
        try await settle(ticks: 20)

        let collectionView = try #require(findCollectionView(in: rootVC.view))
        #expect(collectionView.contentSize.height < collectionView.bounds.height)

        let kbHeight: CGFloat = 336
        NotificationCenter.default.post(
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            userInfo: [
                UIResponder.keyboardFrameEndUserInfoKey: CGRect(
                    x: 0,
                    y: window.bounds.maxY - kbHeight,
                    width: window.bounds.width,
                    height: kbHeight
                ),
                UIResponder.keyboardAnimationDurationUserInfoKey: 0.25,
                UIResponder.keyboardAnimationCurveUserInfoKey: UInt(7)
            ]
        )
        try await settle(ticks: 20)

        let maxY = max(
            -collectionView.adjustedContentInset.top,
            collectionView.contentSize.height - (collectionView.bounds.height - collectionView.adjustedContentInset.bottom)
        )
        let minY = -collectionView.adjustedContentInset.top
        #expect(maxY - minY > 120, "Short list with keyboard open should be scrollable (range=\(maxY - minY))")

        // User scrolls up by 100pt while keyboard is open
        let scrolledUpY = max(minY, maxY - 100)
        collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
        collectionView.setContentOffset(CGPoint(x: 0, y: scrolledUpY), animated: false)
        collectionView.delegate?.scrollViewDidScroll?(collectionView)
        collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
        try await settle(ticks: 8)

        let incoming = ConversationTimelineItem.activity(
            .init(id: "row-8", timelineSequence: 8, kind: .directMessageRestricted, createdAt: Date(timeIntervalSince1970: 8 * 60))
        )
        currentItems.append(incoming)
        model.items = currentItems
        model.revision = 2
        try await settle(ticks: 22)

        #expect(
            abs(collectionView.contentOffset.y - scrolledUpY) <= 4.0,
            "Short scrollable list with keyboard open must NOT jump to bottom when scrolled up (expected ~\(scrolledUpY), got \(collectionView.contentOffset.y))"
        )
    }

    @Test func loadingOlderHistoryPrependAndSlidePrependNeverJumpAcrossTallAndMixedBubbles() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        model.canLoadOlder = true
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootVC = UIHostingController(rootView: HarnessRootShell(model: model))
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 6)
        model.path = ["room-arch-test"]
        try await settle(ticks: 4)

        func makePage(range: ClosedRange<Int>, allTall: Bool) -> [ConversationTimelineItem] {
            range.map { i in
                // Suffix 26..30 renders 240pt tall bubble in HarnessDetailView
                let id = (allTall || i % 2 == 0) ? "row-\(i * 100 + 26)" : "row-\(i)"
                return .activity(
                    .init(
                        id: id,
                        timelineSequence: UInt64(i),
                        kind: .directMessageRestricted,
                        createdAt: Date(timeIntervalSince1970: TimeInterval(i * 60))
                    )
                )
            }
        }

        // Initial page: items 161..240 (all tall 240pt -> real height ~20,480pt vs estimated 5,760pt;
        // previously reloadData() + deltaHeight <= 0 caused a catastrophic 80-item jump to top!)
        var currentItems = makePage(range: 161...240, allTall: true)
        model.items = currentItems
        model.revision = 1
        try await settle(ticks: 26)

        let collectionView = try #require(findCollectionView(in: rootVC.view))
        let baseBottom = window.safeAreaInsets.bottom

        // Scroll up step-by-step from bottom toward the top so existing tall items measure their real 240pt heights
        let topY = -collectionView.adjustedContentInset.top
        for step in stride(from: 0.75, through: 0.0, by: -0.25) {
            let maxY = max(
                topY,
                collectionView.contentSize.height - (collectionView.bounds.height - collectionView.adjustedContentInset.bottom)
            )
            let y = topY + (maxY - topY) * step
            collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
            collectionView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            collectionView.delegate?.scrollViewDidScroll?(collectionView)
            collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
            try await settle(ticks: 6)
        }
        // Rest slightly below top (reading item ~2)
        let readingY = topY + 260
        collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
        collectionView.setContentOffset(CGPoint(x: 0, y: readingY), animated: false)
        collectionView.delegate?.scrollViewDidScroll?(collectionView)
        collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
        try await settle(ticks: 8)

        func captureTopViewportAnchor() throws -> (id: String, viewportRelativeY: CGFloat) {
            let viewportTop = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
            let visible = collectionView.indexPathsForVisibleItems
                .filter { $0.section == 1 && $0.item < currentItems.count }
                .sorted()
            let chosen = try #require(visible.first(where: { path in
                guard let attrs = collectionView.layoutAttributesForItem(at: path) else { return false }
                return attrs.frame.maxY > viewportTop + 1
            }) ?? visible.first)
            let attrs = try #require(collectionView.layoutAttributesForItem(at: chosen))
            return (currentItems[chosen.item].id, attrs.frame.minY - collectionView.contentOffset.y)
        }

        // 1. Prepend 80 older items (81...160) -> anchor row MUST stay pixel-locked!
        let anchor1 = try captureTopViewportAnchor()
        currentItems = makePage(range: 81...160, allTall: false) + currentItems
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 20)

        let anchor1IdxAfter = try #require(currentItems.firstIndex(where: { $0.id == anchor1.id }))
        let anchor1RelYAfter = try #require(
            collectionView.layoutAttributesForItem(at: IndexPath(item: anchor1IdxAfter, section: 1))
        ).frame.minY - collectionView.contentOffset.y
        #expect(
            abs(anchor1RelYAfter - anchor1.viewportRelativeY) <= 4.0,
            "First prependTop jumped! Anchor \(anchor1.id) moved from \(anchor1.viewportRelativeY) to \(anchor1RelYAfter)"
        )

        // 2. While reading that loaded history, a new incoming message arrives at the tail (sliding window):
        //    anchor MUST stay pixel-locked and MUST NOT jump to bottom!
        let incomingWhileReadingOlder = ConversationTimelineItem.activity(
            .init(id: "row-2410027", timelineSequence: 241, kind: .directMessageRestricted, createdAt: Date(timeIntervalSince1970: 241 * 60))
        )
        currentItems = Array(currentItems.dropFirst()) + [incomingWhileReadingOlder]
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 20)
        let anchor1IdxAfterIncoming = try #require(currentItems.firstIndex(where: { $0.id == anchor1.id }))
        let anchor1RelYAfterIncoming = try #require(
            collectionView.layoutAttributesForItem(at: IndexPath(item: anchor1IdxAfterIncoming, section: 1))
        ).frame.minY - collectionView.contentOffset.y
        #expect(
            abs(anchor1RelYAfterIncoming - anchor1.viewportRelativeY) <= 4.0,
            "Incoming message after loadOlder jumped! Anchor \(anchor1.id) moved from \(anchor1.viewportRelativeY) to \(anchor1RelYAfterIncoming)"
        )

        // 3. Second prepend (1...80) AND header collapses from 28pt to 0pt (canLoadOlder = false) simultaneously:
        //    also simulate sliding-window prepend (drop 20 from tail -> .slidePrependTop)
        let anchor2 = try captureTopViewportAnchor()
        model.canLoadOlder = false
        currentItems = makePage(range: 1...80, allTall: true) + Array(currentItems.dropLast(20))
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 20)

        let anchor2IdxAfter = try #require(currentItems.firstIndex(where: { $0.id == anchor2.id }))
        let anchor2RelYAfter = try #require(
            collectionView.layoutAttributesForItem(at: IndexPath(item: anchor2IdxAfter, section: 1))
        ).frame.minY - collectionView.contentOffset.y
        #expect(
            abs(anchor2RelYAfter - anchor2.viewportRelativeY) <= 4.0,
            "Second slidePrependTop + header collapse jumped! Anchor \(anchor2.id) moved from \(anchor2.viewportRelativeY) to \(anchor2RelYAfter)"
        )

        // 3b. Head-eviction handoff while at bottom (81 -> 80 rows, insertedTailCount == 0)
        //     must stay flush above composer without rebuilding or drifting offset.
        let beforeHandoffMaxY = max(
            topY,
            collectionView.contentSize.height - (collectionView.bounds.height - collectionView.adjustedContentInset.bottom)
        )
        collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
        collectionView.setContentOffset(CGPoint(x: 0, y: beforeHandoffMaxY), animated: false)
        collectionView.delegate?.scrollViewDidScroll?(collectionView)
        collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
        try await settle(ticks: 10)

        currentItems = Array(currentItems.dropFirst())
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 18)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: currentItems.count - 1,
            expectedBottomOffset: baseBottom,
            context: "head-eviction-pending-handoff-at-bottom"
        )

        // 4. Scroll all the way back to bottom -> incoming message MUST auto-scroll flush above composer!
        let finalMaxY = max(
            topY,
            collectionView.contentSize.height - (collectionView.bounds.height - collectionView.adjustedContentInset.bottom)
        )
        collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
        collectionView.setContentOffset(CGPoint(x: 0, y: finalMaxY), animated: false)
        collectionView.delegate?.scrollViewDidScroll?(collectionView)
        collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
        try await settle(ticks: 10)

        let newestAfterHistory = ConversationTimelineItem.activity(
            .init(id: "row-2420028", timelineSequence: 242, kind: .directMessageRestricted, createdAt: Date(timeIntervalSince1970: 242 * 60))
        )
        currentItems.append(newestAfterHistory)
        model.items = currentItems
        model.revision += 1
        try await settle(ticks: 26)
        try assertGeometryAligned(
            window: window,
            collectionView: collectionView,
            lastItemIndex: currentItems.count - 1,
            expectedBottomOffset: baseBottom,
            context: "returned-to-bottom-after-history-loads"
        )
    }

    @Test func scrollingUpIntoFreshlyPrependedTallImagesDoesNotJumpViewport() async throws {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            Issue.record("No active UIWindowScene in simulator test host")
            return
        }

        let model = HarnessModel()
        model.canLoadOlder = true
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let rootVC = UIHostingController(rootView: HarnessRootShell(model: model))
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await settle(ticks: 6)
        model.path = ["room-arch-test"]
        try await settle(ticks: 4)

        func makeTallPage(range: ClosedRange<Int>) -> [ConversationTimelineItem] {
            range.map { i in
                .activity(
                    .init(
                        id: "row-\(i * 100 + 26)",
                        timelineSequence: UInt64(i),
                        kind: .directMessageRestricted,
                        createdAt: Date(timeIntervalSince1970: TimeInterval(i * 60))
                    )
                )
            }
        }

        var currentItems = makeTallPage(range: 81...160)
        model.items = currentItems
        model.revision = 1
        try await settle(ticks: 24)

        let collectionView = try #require(findCollectionView(in: rootVC.view))
        let topY = -collectionView.adjustedContentInset.top

        // Jump near top of page 1 (reading row 81..84)
        collectionView.delegate?.scrollViewWillBeginDragging?(collectionView)
        collectionView.setContentOffset(CGPoint(x: 0, y: topY + 20), animated: false)
        collectionView.delegate?.scrollViewDidScroll?(collectionView)
        collectionView.delegate?.scrollViewDidEndDragging?(collectionView, willDecelerate: false)
        try await settle(ticks: 10)

        // Prepend 80 tall (240pt) older rows (1...80)
        let firstVisibleBefore = try #require(
            collectionView.indexPathsForVisibleItems.filter { $0.section == 1 }.sorted().first
        )
        let anchorID = currentItems[firstVisibleBefore.item].id
        let anchorRelYBefore = try #require(
            collectionView.layoutAttributesForItem(at: firstVisibleBefore)
        ).frame.minY - collectionView.contentOffset.y

        currentItems = makeTallPage(range: 1...80) + currentItems
        model.items = currentItems
        model.revision = 2
        try await settle(ticks: 20)

        let anchorIdxAfter = try #require(currentItems.firstIndex(where: { $0.id == anchorID }))
        let anchorRelYAfter = try #require(
            collectionView.layoutAttributesForItem(at: IndexPath(item: anchorIdxAfter, section: 1))
        ).frame.minY - collectionView.contentOffset.y
        #expect(
            abs(anchorRelYAfter - anchorRelYBefore) <= 4.0,
            "Prepend of 80 tall items shifted anchor from \(anchorRelYBefore) to \(anchorRelYAfter)"
        )

        // Now scroll upward step-by-step (-40pt per step) into freshly prepended unmeasured 240pt items
        var lastAnchorRelY = anchorRelYAfter
        for step in 1...10 {
            let nextY = collectionView.contentOffset.y - 40
            collectionView.setContentOffset(CGPoint(x: 0, y: nextY), animated: false)
            collectionView.layoutIfNeeded()
            try await settle(ticks: 2)
            let curRelY = try #require(
                collectionView.layoutAttributesForItem(at: IndexPath(item: anchorIdxAfter, section: 1))
            ).frame.minY - collectionView.contentOffset.y
            let stepDelta = curRelY - lastAnchorRelY
            // Scrolling up by 40pt should move existing anchor DOWN by ~40pt (not +208pt jump!)
            #expect(
                stepDelta >= 20 && stepDelta <= 70,
                "Step \(step): scrolling up 40pt into unmeasured 240pt item jumped anchor by \(stepDelta)pt (expected ~40pt)!"
            )
            lastAnchorRelY = curRelY
        }
    }

    @Test func previewTransientAndOverloadErrorClassificationCoversMultiImageBursts() {
        #expect(ConversationDetailStore.isPreviewOverloadError(MediaFileAccessError.overloaded))
        #expect(ConversationDetailStore.isPreviewOverloadError(ResourceStorageError.capacityExceeded))
        #expect(ConversationDetailStore.isPreviewOverloadError(ResourceOperationScopeError.busy))
        #expect(ConversationDetailStore.isPreviewOverloadError(AccountWorkScheduler.AdmissionError.overloaded))
        #expect(ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.scanPending))
        #expect(ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.uploadStateConflict))
        #expect(ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.serverStatus(404)))
        #expect(ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.serverStatus(409)))
        #expect(!ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.authorizationDenied))
        #expect(!ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.mediaRejected))
    }
}
#endif
