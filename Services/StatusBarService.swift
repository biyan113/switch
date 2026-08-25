import AppKit
import Foundation

@MainActor
final class StatusBarService {
    private var statusItem: NSStatusItem?
    var onOpenSwitcher: (() -> Void)?
    var onToggleFloatingButton: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onCheckPermissions: (() -> Void)?
    var onQuit: (() -> Void)?

    private var isFloatingButtonVisible = true

    func setup() {
        if let statusItem {
            statusItem.menu = buildMenu()
            return
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(
                systemSymbolName: "macwindow",
                accessibilityDescription: "Switch"
            )
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Switch — 窗口切换"
        }
        item.menu = buildMenu()
        statusItem = item
    }

    func setFloatingButtonVisible(_ visible: Bool) {
        isFloatingButtonVisible = visible
        statusItem?.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu(title: "Switch")
        menu.autoenablesItems = false

        menu.addItem(makeItem(
            title: "显示全部窗口",
            symbol: "rectangle.stack",
            action: #selector(openSwitcher)
        ))

        let floatingItem = makeItem(
            title: "圆点浮标",
            symbol: "circle.fill",
            action: #selector(toggleFloating)
        )
        floatingItem.state = isFloatingButtonVisible ? .on : .off
        menu.addItem(floatingItem)

        menu.addItem(.separator())
        menu.addItem(makeItem(
            title: "辅助功能权限…",
            symbol: "lock.shield",
            action: #selector(checkPermissions)
        ))
        menu.addItem(makeItem(
            title: "设置…",
            symbol: "gearshape",
            action: #selector(openSettings),
            keyEquivalent: ","
        ))
        menu.addItem(.separator())
        menu.addItem(makeItem(
            title: "退出 Switch",
            symbol: "power",
            action: #selector(quit),
            keyEquivalent: "q"
        ))
        return menu
    }

    private func makeItem(
        title: String,
        symbol: String,
        action: Selector,
        keyEquivalent: String = ""
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        item.isEnabled = true
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: title) {
            let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            item.image = image.withSymbolConfiguration(configuration)
            item.image?.isTemplate = true
        }
        return item
    }

    @objc private func openSwitcher() { onOpenSwitcher?() }
    @objc private func toggleFloating() { onToggleFloatingButton?() }
    @objc private func openSettings() { onOpenSettings?() }
    @objc private func checkPermissions() { onCheckPermissions?() }
    @objc private func quit() { onQuit?() }
}
