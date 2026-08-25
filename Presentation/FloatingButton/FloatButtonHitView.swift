import AppKit

/// 浮标命中层：拖动交给 `NSWindow.performDrag`（WindowServer 原生拖窗）。
///
/// Switch 是 LSUIElement + `.nonactivatingPanel`。自己 `nextEvent` / SwiftUI `DragGesture`
/// 拿不到后续 `leftMouseDragged`（事件进了前台 App），所以球会看起来完全拖不动。
/// Floater 停靠栏的 `WindowDragHandleView` 也是这条路径。
final class FloatButtonHitView: NSView {
    var onClick: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?
    var onDragBegan: (() -> Void)?
    var onDragEnded: (() -> Void)?

    private var hoverTracking: NSTrackingArea?
    private var localMouseUpMonitor: Any?
    private var globalMouseUpMonitor: Any?
    private var sessionActive = false
    private var startMouse: CGPoint = .zero
    private var startOrigin: CGPoint = .zero
    private let clickSlop: CGFloat = 4

    override var isOpaque: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// `hitTest` 入参是 superview 坐标，必须用 `frame`（与 Floater WindowDragHandleView 相同）。
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0.01, !frame.isEmpty else { return nil }
        guard frame.contains(point) else { return nil }
        return self
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking {
            removeTrackingArea(hoverTracking)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChanged?(false)
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        startMouse = NSEvent.mouseLocation
        startOrigin = window.frame.origin
        sessionActive = true
        onDragBegan?()
        installMouseUpMonitors()
        window.performDrag(with: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        NSMenu.popUpContextMenu(makeContextMenu(), with: event, for: self)
    }

    private func installMouseUpMonitors() {
        removeMouseUpMonitors()
        localMouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            self?.completeSession()
            return event
        }
        globalMouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            DispatchQueue.main.async {
                self?.completeSession()
            }
        }
    }

    private func removeMouseUpMonitors() {
        if let localMouseUpMonitor {
            NSEvent.removeMonitor(localMouseUpMonitor)
            self.localMouseUpMonitor = nil
        }
        if let globalMouseUpMonitor {
            NSEvent.removeMonitor(globalMouseUpMonitor)
            self.globalMouseUpMonitor = nil
        }
    }

    private func completeSession() {
        guard sessionActive else { return }
        sessionActive = false
        removeMouseUpMonitors()

        let end = NSEvent.mouseLocation
        let moved = hypot(end.x - startMouse.x, end.y - startMouse.y)
        if moved < clickSlop {
            window?.setFrameOrigin(startOrigin)
            onClick?()
        } else {
            onDragEnded?()
        }
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem(title: "显示全部窗口") { [weak self] in
            self?.onClick?()
        })
        menu.addItem(ClosureMenuItem(title: "隐藏圆点") {
            AppDelegate.sharedLifecycle?.toggleFloatingButton()
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: "打开辅助功能设置…") {
            AppDelegate.sharedLifecycle?.openAccessibilitySettings()
        })
        menu.addItem(ClosureMenuItem(title: "设置…") {
            AppDelegate.sharedLifecycle?.openSettings()
        })
        menu.addItem(ClosureMenuItem(title: "退出 Switch") {
            NSApp.terminate(nil)
        })
        return menu
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func invoke() {
        handler()
    }
}
