import AppKit
import SwiftUI

/// 强制透明的 HostingView：去掉 AppKit 默认灰底，避免浮标外出现「脏方块」。
final class TransparentHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        configureClear()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureClear()
        window?.isOpaque = false
        window?.backgroundColor = .clear
        window?.hasShadow = false
        window?.invalidateShadow()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        configureClear()
    }

    override func layout() {
        super.layout()
        configureClear()
    }

    override func updateLayer() {
        super.updateLayer()
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.isOpaque = false
    }

    private func configureClear() {
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.isOpaque = false
        layer?.masksToBounds = true
        if #available(macOS 14.0, *) {
            safeAreaRegions = []
        }
    }
}
