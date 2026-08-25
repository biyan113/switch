import AppKit
import SwiftUI

@MainActor
final class SwitcherPanelController {
    private let env: AppEnvironment
    private let onSelect: (WindowItem) -> Void
    private let onClose: () -> Void
    private let panel = SwitcherPanel()
    private var hosting: NSHostingView<AnyView>?
    private var visibilityGeneration: UInt64 = 0

    var panelFrame: NSRect { panel.frame }

    init(
        env: AppEnvironment,
        onSelect: @escaping (WindowItem) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.env = env
        self.onSelect = onSelect
        self.onClose = onClose
        configure()
    }

    private func configure() {
        let root = SwitcherView(
            onSelect: { [weak self] window in
                self?.onSelect(window)
            },
            onClose: { [weak self] in
                self?.onClose()
            }
        )
        .environment(env.state)

        let host = NSHostingView(rootView: AnyView(root))
        host.frame = NSRect(x: 0, y: 0, width: 360, height: 480)
        panel.contentView = host
        hosting = host
        panel.setContentSize(NSSize(width: 360, height: 480))
        panel.minSize = NSSize(width: 300, height: 280)
    }

    func show(anchor: NSRect?) {
        visibilityGeneration &+= 1
        configure()
        positionNearAnchor(anchor)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 1
        }
        NSApp.activate()
    }

    func hide() {
        visibilityGeneration &+= 1
        let generation = visibilityGeneration
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.visibilityGeneration == generation else { return }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
            }
        })
    }

    func hideImmediately() {
        visibilityGeneration &+= 1
        panel.alphaValue = 0
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    /// 优先贴在圆点旁边；空间不够则屏幕居中。
    private func positionNearAnchor(_ anchor: NSRect?) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let gap: CGFloat = 10

        if let anchor {
            var origin = CGPoint(
                x: anchor.maxX + gap,
                y: anchor.midY - size.height / 2
            )
            if origin.x + size.width > visible.maxX - 8 {
                origin.x = anchor.minX - size.width - gap
            }
            if origin.x < visible.minX + 8 {
                origin.x = visible.midX - size.width / 2
            }
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
            panel.setFrameOrigin(origin)
            return
        }

        panel.setFrameOrigin(CGPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        ))
    }
}
