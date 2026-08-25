import AppKit
import OSLog
import SwiftUI

/// 设置窗口控制器。
/// 不用 SwiftUI Settings scene：accessory(LSUIElement)应用没有 key window 时，
/// `sendAction(Selector("showSettingsWindow:"), ...)` 沿 responder chain 找不到
/// handler 会静默失败。自建 NSWindow 完全可控，任意激活状态下都能弹出。
@MainActor
final class SettingsWindowController {
    private static let logger = Logger(subsystem: "com.switch.app", category: "UI")
    private var window: NSWindow?
    private let env: AppEnvironment

    init(env: AppEnvironment) {
        self.env = env
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingView(
            rootView: SettingsView(env: env).environment(env.state)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 340),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Switch 设置"
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("SwitchSettingsWindow")
        window.center()
        self.window = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        Self.logger.info("SettingsWindow created, visible=\(window.isVisible)")
    }
}
