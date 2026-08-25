import AppKit
import QuartzCore
import SwiftUI

/// 圆点浮标：可在当前屏幕任意位置拖动，点击打开窗口列表。
@MainActor
final class FloatingButtonController {
    private let env: AppEnvironment
    private let onTap: () -> Void
    private let panel = FloatingButtonPanel()
    private let hitView = FloatButtonHitView()
    private var hosting: TransparentHostingView<FloatingButtonView>?
    private var windowCount: Int = 0
    private var isDragging = false
    private var isHovering = false
    private var xRatio: CGFloat = 0.92
    private var yRatio: CGFloat = 0.55
    private var activeDisplayUUID: String?

    var panelFrame: NSRect { panel.frame }

    init(env: AppEnvironment, onTap: @escaping () -> Void) {
        self.env = env
        self.onTap = onTap
        loadPlacement()
        configure()
    }

    private var diameter: CGFloat {
        CGFloat(min(max(env.state.settings.buttonDiameter, 40), 80))
    }

    private var pad: CGFloat { 4 }

    private var contentSize: NSSize {
        NSSize(width: diameter + pad * 2, height: diameter + pad * 2)
    }

    private func configure() {
        panel.hasShadow = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.isMovable = true
        panel.ignoresMouseEvents = false
        applyCollectionBehavior()

        let host = TransparentHostingView(rootView: makeView())
        host.autoresizingMask = [.width, .height]
        hosting = host

        hitView.wantsLayer = true
        hitView.layer?.backgroundColor = NSColor.clear.cgColor
        hitView.toolTip = "点击显示已打开窗口 · 拖动可任意放置"
        hitView.onClick = { [weak self] in
            self?.isDragging = false
            self?.onTap()
        }
        hitView.onHoverChanged = { [weak self] hovering in
            self?.setHovering(hovering)
        }
        hitView.onDragBegan = { [weak self] in
            self?.isDragging = true
        }
        hitView.onDragEnded = { [weak self] in
            self?.finishSystemDrag()
        }

        panel.contentView = hitView
        hitView.addSubview(host)
        applyLayout(animated: false)
    }

    private func makeView() -> FloatingButtonView {
        FloatingButtonView(
            diameter: diameter,
            opacity: env.state.settings.buttonOpacity,
            windowCount: windowCount,
            isSwitcherVisible: env.state.isSwitcherVisible,
            isHovering: isHovering
        )
    }

    func show() {
        applyLayout(animated: false)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    func updateBadge(count: Int) {
        windowCount = count
        refreshHosting()
    }

    func refreshAppearanceForSwitcher() {
        refreshHosting()
    }

    func handleDisplayChange() {
        guard !isDragging else { return }
        loadPlacement()
        applyLayout(animated: true)
    }

    private func refreshHosting() {
        guard !isDragging else { return }
        hosting?.rootView = makeView()
    }

    private func setHovering(_ hovering: Bool) {
        guard isHovering != hovering else { return }
        isHovering = hovering
        refreshHosting()
    }

    private func applyCollectionBehavior() {
        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary]
        if env.state.settings.showInFullscreen {
            behavior.insert(.fullScreenAuxiliary)
        }
        panel.collectionBehavior = behavior
    }

    private func targetScreen() -> NSScreen {
        let screens = NSScreen.screens
        if let activeDisplayUUID,
           let saved = screen(matchingDisplayIdentifier: activeDisplayUUID, in: screens) {
            return saved
        }
        if panel.frame.width > 0,
           let containing = screens.first(where: { $0.frame.contains(CGPoint(x: panel.frame.midX, y: panel.frame.midY)) }) {
            return containing
        }
        return NSScreen.main ?? screens.first ?? NSScreen.screens[0]
    }

    private func applyLayout(animated: Bool) {
        guard !isDragging else { return }
        let screen = targetScreen()
        let size = contentSize
        let frame = clampedFrame(origin: origin(for: size, on: screen), size: size, screen: screen)
        refreshHosting()
        hitView.frame = NSRect(origin: .zero, size: size)
        hosting?.frame = hitView.bounds
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.2, 1.0)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    private func origin(for size: NSSize, on screen: NSScreen) -> CGPoint {
        let visible = screen.visibleFrame
        let usableW = max(visible.width - size.width, 1)
        let usableH = max(visible.height - size.height, 1)
        return CGPoint(
            x: visible.minX + xRatio * usableW,
            y: visible.minY + yRatio * usableH
        )
    }

    private func clampedFrame(origin: CGPoint, size: NSSize, screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        let minX = visible.minX
        let minY = visible.minY
        let maxX = max(minX, visible.maxX - size.width)
        let maxY = max(minY, visible.maxY - size.height)
        let x = min(max(origin.x, minX), maxX)
        let y = min(max(origin.y, minY), maxY)
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func finishSystemDrag() {
        isDragging = false
        let size = contentSize
        let screen = screenContaining(NSEvent.mouseLocation)
        let frame = clampedFrame(origin: panel.frame.origin, size: size, screen: screen)
        panel.setFrame(frame, display: true)
        persistFromCurrentFrame()
        refreshHosting()
    }

    private func persistFromCurrentFrame() {
        let size = contentSize
        let frame = panel.frame
        let screen = screenContaining(CGPoint(x: frame.midX, y: frame.midY))
        let visible = screen.visibleFrame
        let usableW = max(visible.width - size.width, 1)
        let usableH = max(visible.height - size.height, 1)
        xRatio = min(max((frame.minX - visible.minX) / usableW, 0), 1)
        yRatio = min(max((frame.minY - visible.minY) / usableH, 0), 1)
        persistPlacement(on: screen)
    }

    private func screenContaining(_ point: CGPoint) -> NSScreen {
        NSScreen.screens.first { $0.frame.contains(point) } ?? targetScreen()
    }

    private func loadPlacement() {
        let screens = NSScreen.screens
        guard let fallback = NSScreen.main ?? screens.first else { return }
        let placement = env.state.settings.buttonPlacement
        let screen = screen(matchingDisplayIdentifier: placement.displayUUID, in: screens) ?? fallback
        activeDisplayUUID = screen.displayUUID
        xRatio = CGFloat(min(max(placement.xRatio, 0), 1))
        yRatio = CGFloat(min(max(placement.yRatio, 0), 1))
    }

    private func persistPlacement(on screen: NSScreen) {
        let uuid = screen.displayUUID
        activeDisplayUUID = uuid
        env.state.settings.buttonPlacement = FloatingButtonPlacement(
            displayUUID: uuid,
            xRatio: Double(xRatio),
            yRatio: Double(yRatio)
        )
        env.settingsStore.save(env.state.settings)
    }

    private func screen(
        matchingDisplayIdentifier identifier: String,
        in screens: [NSScreen] = NSScreen.screens
    ) -> NSScreen? {
        if identifier == "main" {
            return NSScreen.main ?? screens.first
        }
        return screens.first { $0.displayUUID == identifier }
    }
}

extension NSScreen {
    var displayUUID: String {
        if let num = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            let displayID = CGDirectDisplayID(num.uint32Value)
            if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
               let value = CFUUIDCreateString(nil, uuid) {
                return value as String
            }
        }
        return "display-\(Int(frame.width))x\(Int(frame.height))"
    }
}
