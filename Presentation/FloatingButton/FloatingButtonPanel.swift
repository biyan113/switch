import AppKit

final class FloatingButtonPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    convenience init() {
        self.init(
            contentRect: NSRect(x: 0, y: 0, width: 52, height: 52),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        // 面板本身永远透明，只显示 content 里画的形状
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        // 拖动走 performDrag，不依赖背景拖动（.nonactivatingPanel 下背景拖动不可用）
        isMovableByWindowBackground = false
        isMovable = true
        ignoresMouseEvents = false
        animationBehavior = .none
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        // 避免系统给面板加默认材质/灰底，以及 WindowServer 矩形阴影
        appearance = nil
        hasShadow = false
        invalidateShadow()
        contentView?.wantsLayer = true
        contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        contentView?.layer?.isOpaque = false
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        super.setFrame(frameRect, display: flag)
        backgroundColor = .clear
        contentView?.layer?.backgroundColor = NSColor.clear.cgColor
    }
}
