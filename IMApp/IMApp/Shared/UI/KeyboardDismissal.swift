import SwiftUI
#if canImport(UIKit)
import UIKit

/// One bridge per scene, including sheets presented in that scene's window.
struct KeyboardDismissal: UIViewRepresentable {
    @MainActor
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// SwiftUI buttons may deliver touches through their hosting view rather
    /// than UIControl. Mark a composer explicitly as an editing interaction.
    struct PreservedRegion: UIViewRepresentable {
        func makeUIView(context: Context) -> PreservedRegionView {
            let view = PreservedRegionView()
            view.isUserInteractionEnabled = false
            return view
        }

        func updateUIView(_ uiView: PreservedRegionView, context: Context) {}
    }

    final class PreservedRegionView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            for gesture in window?.gestureRecognizers ?? [] {
                (gesture.delegate as? Coordinator)?.preserve(self)
            }
        }

        func containsInteraction(in view: UIView, at location: CGPoint) -> Bool {
            guard window != nil, window === view.window,
                  bounds.contains(convert(location, from: view)) else { return false }
            var ancestor: UIResponder? = self
            while let current = ancestor {
                if let container = current as? UIView, container.isHidden || container.alpha == 0 { return false }
                if let controller = current as? UIViewController {
                    // A sheet over the composer owns its own keyboard behavior.
                    return view.isDescendant(of: controller.view)
                }
                ancestor = current.next
            }
            return false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WindowProbe {
        let view = WindowProbe()
        view.isUserInteractionEnabled = false
        view.windowChanged = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: WindowProbe, context: Context) {}

    static func dismantleUIView(_ uiView: WindowProbe, coordinator: Coordinator) {
        uiView.windowChanged = nil
        coordinator.attach(to: nil)
    }

    final class WindowProbe: UIView {
        var windowChanged: ((UIWindow?) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            windowChanged?(window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var window: UIWindow?
        private let preservedRegions = NSHashTable<PreservedRegionView>.weakObjects()
        private lazy var tap: UITapGestureRecognizer = {
            let gesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
            gesture.cancelsTouchesInView = false
            gesture.delaysTouchesBegan = false
            gesture.delaysTouchesEnded = false
            gesture.delegate = self
            return gesture
        }()

        func attach(to newWindow: UIWindow?) {
            guard window !== newWindow else { return }
            window?.removeGestureRecognizer(tap)
            preservedRegions.removeAllObjects()
            window = newWindow
            newWindow?.addGestureRecognizer(tap)
            if let newWindow { registerRegions(in: newWindow) }
        }

        func preserve(_ region: PreservedRegionView) { preservedRegions.add(region) }

        private func registerRegions(in view: UIView) {
            if let region = view as? PreservedRegionView { preserve(region) }
            for child in view.subviews { registerRegions(in: child) }
        }

        @objc private func dismissKeyboard() { window?.endEditing(false) }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            shouldDismiss(touching: touch.view, at: touch.location(in: touch.view))
        }

        func shouldDismiss(touching view: UIView?, at location: CGPoint) -> Bool {
            guard let view, Self.shouldDismiss(touching: view) else { return false }
            return !preservedRegions.allObjects.contains { $0.containsInteraction(in: view, at: location) }
        }

        static func shouldDismiss(touching view: UIView?) -> Bool {
            var ancestor = view
            while let current = ancestor {
                // Preserve editing, selection, field switching, and native controls.
                if current is UITextInput || current is UIControl { return false }
                ancestor = current.superview
            }
            return view != nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
#else
import AppKit

/// macOS 窗口级点击空白失焦监听器：点击当前活跃文本输入框外部区域（排除 `PreservedRegion`）时，
/// 主动 resign `firstResponder`，使侧栏搜索框、聊天输入框等在点击其他区域后自然取消聚焦。
struct KeyboardDismissal: NSViewRepresentable {
    @MainActor
    static func dismiss() {
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    struct PreservedRegion: NSViewRepresentable {
        func makeNSView(context: Context) -> PreservedRegionView {
            PreservedRegionView()
        }

        func updateNSView(_ nsView: PreservedRegionView, context: Context) {}

        final class PreservedRegionView: NSView {
            override func hitTest(_ point: NSPoint) -> NSView? { nil }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MonitorHostView {
        let view = MonitorHostView()
        view.coordinator = context.coordinator
        return view
    }

    func updateNSView(_ nsView: MonitorHostView, context: Context) {
        nsView.coordinator = context.coordinator
        context.coordinator.attach(to: nsView.window)
    }

    static func dismantleNSView(_ nsView: MonitorHostView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class MonitorHostView: NSView {
        weak var coordinator: Coordinator?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            coordinator?.attach(to: window)
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    @MainActor
    final class Coordinator {
        private weak var attachedWindow: NSWindow?
        private var monitor: Any?

        func attach(to window: NSWindow?) {
            guard attachedWindow !== window else { return }
            detach()
            guard let window else { return }
            attachedWindow = window
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                self?.handleMouseDown(event)
                return event
            }
        }

        func detach() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            attachedWindow = nil
        }

        private func handleMouseDown(_ event: NSEvent) {
            guard let window = attachedWindow,
                  event.window === window,
                  let responder = window.firstResponder else { return }

            let activeInputView: NSView?
            if let textView = responder as? NSTextView {
                activeInputView = (textView.delegate as? NSView) ?? textView
            } else if let textField = responder as? NSTextField {
                activeInputView = textField
            } else {
                return
            }

            guard let activeInputView else { return }

            // 如果点击落在当前输入框自身（或其所属字段编辑区域 / 保留区）内部，不抢先取消聚焦。
            if let contentSuperview = window.contentView?.superview {
                let pointInSuperview = contentSuperview.convert(event.locationInWindow, from: nil)
                if let hitView = contentSuperview.hitTest(pointInSuperview) {
                    if Self.isView(hitView, insideOrEqualTo: activeInputView) {
                        return
                    }
                    if let hitRegion = Self.enclosingPreservedRegion(of: hitView),
                       hitRegion === Self.enclosingPreservedRegion(of: activeInputView) {
                        return
                    }
                }
            }

            let pointInActive = activeInputView.convert(event.locationInWindow, from: nil)
            if activeInputView.bounds.insetBy(dx: -12, dy: -6).contains(pointInActive) {
                return
            }

            window.makeFirstResponder(nil)
        }

        private static func isView(_ view: NSView, insideOrEqualTo ancestor: NSView) -> Bool {
            var current: NSView? = view
            while let candidate = current {
                if candidate === ancestor { return true }
                current = candidate.superview
            }
            return false
        }

        private static func enclosingPreservedRegion(of view: NSView) -> NSView? {
            var current: NSView? = view
            while let candidate = current {
                if candidate is PreservedRegion.PreservedRegionView { return candidate }
                if candidate.subviews.contains(where: { $0 is PreservedRegion.PreservedRegionView }) {
                    return candidate
                }
                current = candidate.superview
            }
            return nil
        }
    }
}
#endif
