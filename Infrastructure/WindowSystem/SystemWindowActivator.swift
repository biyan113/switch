import AppKit
import ApplicationServices
import Foundation
import OSLog

@MainActor
final class SystemWindowActivator: WindowActivator {
    private let logger = Logger(subsystem: "com.switch.app", category: "Activation")

    nonisolated func activate(_ window: WindowItem) async throws {
        try await MainActor.run {
            try self.activateOnMain(window)
        }
    }

    /// 应用模式：激活应用本体（不指定某个子窗口 / 对话）。
    nonisolated func activateApplication(
        bundleIdentifier: String?,
        preferredPID: pid_t?,
        applicationName: String
    ) async throws {
        try await MainActor.run {
            try self.activateApplicationOnMain(
                bundleIdentifier: bundleIdentifier,
                preferredPID: preferredPID,
                applicationName: applicationName
            )
        }
        // 微信等 Electron/跨层应用：activate() 常“成功”但前台仍不切过去。
        // 在主线程让出一拍后，再走 openApplication 强激活。
        try await reinforceActivationIfNeeded(
            bundleIdentifier: bundleIdentifier,
            preferredPID: preferredPID,
            applicationName: applicationName
        )
    }

    private func activateApplicationOnMain(
        bundleIdentifier: String?,
        preferredPID: pid_t?,
        applicationName: String
    ) throws {
        let app = resolveRunningApplication(
            bundleIdentifier: bundleIdentifier,
            preferredPID: preferredPID,
            applicationName: applicationName
        )

        // 未运行则启动
        if app == nil {
            if let bid = bundleIdentifier,
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                openAndActivate(url: url)
                logger.info("Launched app \(bid, privacy: .public)")
                return
            }
            if let url = applicationURL(named: applicationName) {
                openAndActivate(url: url)
                logger.info("Launched app by name \(applicationName, privacy: .public)")
                return
            }
            throw SwitchError.applicationUnavailable
        }

        guard let app else { throw SwitchError.applicationUnavailable }

        bringApplicationToFront(app)
        logger.info("Activated application \(app.bundleIdentifier ?? applicationName, privacy: .public)")
    }

    /// 解析正在运行的目标应用：优先真实窗口 PID，再挑 regular 策略实例。
    private func resolveRunningApplication(
        bundleIdentifier: String?,
        preferredPID: pid_t?,
        applicationName: String
    ) -> NSRunningApplication? {
        // 1) 分组里记录的 PID（来自真实窗口列表，最可靠）
        if let preferredPID,
           let byPID = NSRunningApplication(processIdentifier: preferredPID),
           !byPID.isTerminated {
            // 若给了 Bundle ID，要求一致，避免 PID 复用串应用
            if let bid = bundleIdentifier, !bid.isEmpty {
                if byPID.bundleIdentifier == bid || byPID.bundleIdentifier == nil {
                    return byPID
                }
            } else {
                return byPID
            }
        }

        let running = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }

        // 2) 按 Bundle ID：优先 .regular（可切前台的主进程），避开 helper
        if let bid = bundleIdentifier, !bid.isEmpty {
            let matches = running.filter { $0.bundleIdentifier == bid }
            if let regular = matches.first(where: { $0.activationPolicy == .regular }) {
                return regular
            }
            if let any = matches.first {
                return any
            }
        }

        // 3) 按显示名：同样优先 regular
        let nameMatches = running.filter {
            $0.localizedName?.caseInsensitiveCompare(applicationName) == .orderedSame
        }
        if let regular = nameMatches.first(where: { $0.activationPolicy == .regular }) {
            return regular
        }
        return nameMatches.first
    }

    private func bringApplicationToFront(_ app: NSRunningApplication) {
        if app.isHidden {
            app.unhide()
        }

        // 先恢复最小化，再抢激活（顺序对微信很重要）
        restoreMainWindowsIfNeeded(for: app.processIdentifier)

        // 主动让出 Floater 的激活权
        NSApp.deactivate()
        NSApp.yieldActivation(to: app)

        var ok = app.activate()
        if !ok {
            // 某些系统版本上 activate() 在 accessory 应用里会失败
            ok = app.activate(options: [.activateAllWindows])
        }

        // 把标准窗口提到前面（微信主窗口有时不是 kAXMainWindow）
        raiseStandardWindows(of: app.processIdentifier)

        // 仍未成为前台：立刻 openApplication 强拉
        if !ok || NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier {
            if let bid = app.bundleIdentifier,
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                openAndActivate(url: url)
            } else if let url = app.bundleURL {
                openAndActivate(url: url)
            }
        }

        // open 是异步的，再 raise 一次
        raiseStandardWindows(of: app.processIdentifier)
    }

    /// 激活后若目标仍不是前台，再强拉一次（专门照顾微信等）。
    private nonisolated func reinforceActivationIfNeeded(
        bundleIdentifier: String?,
        preferredPID: pid_t?,
        applicationName: String
    ) async throws {
        // 等一拍，让系统处理完 hide 面板 / activate 竞态
        try? await Task.sleep(for: .milliseconds(80))

        let stillNeedsBoost = await MainActor.run { () -> Bool in
            let front = NSWorkspace.shared.frontmostApplication
            if let preferredPID, front?.processIdentifier == preferredPID {
                return false
            }
            if let bid = bundleIdentifier, !bid.isEmpty, front?.bundleIdentifier == bid {
                return false
            }
            if front?.localizedName?.caseInsensitiveCompare(applicationName) == .orderedSame {
                return false
            }
            // 自己仍在前台，或前台是别的 app
            return true
        }

        guard stillNeedsBoost else { return }

        await MainActor.run {
            let app = self.resolveRunningApplication(
                bundleIdentifier: bundleIdentifier,
                preferredPID: preferredPID,
                applicationName: applicationName
            )
            if let app {
                self.logger.warning(
                    "Reinforcing activation for \(app.bundleIdentifier ?? applicationName, privacy: .public)"
                )
                self.bringApplicationToFront(app)
            } else if let bid = bundleIdentifier,
                      let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                self.openAndActivate(url: url)
            } else if let url = self.applicationURL(named: applicationName) {
                self.openAndActivate(url: url)
            }
        }

        // 最后一招：AppleScript activate（对微信非常有效）
        try? await Task.sleep(for: .milliseconds(60))
        await MainActor.run {
            let front = NSWorkspace.shared.frontmostApplication
            let matched: Bool = {
                if let bid = bundleIdentifier, !bid.isEmpty, front?.bundleIdentifier == bid { return true }
                if front?.localizedName?.caseInsensitiveCompare(applicationName) == .orderedSame { return true }
                if let preferredPID, front?.processIdentifier == preferredPID { return true }
                return false
            }()
            if !matched {
                self.activateViaAppleScript(
                    bundleIdentifier: bundleIdentifier,
                    applicationName: applicationName
                )
            }
        }
    }

    private func openAndActivate(url: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    private func applicationURL(named name: String) -> URL? {
        // 常见路径兜底（微信安装位置）
        let candidates = [
            "/Applications/\(name).app",
            "/Applications/WeChat.app",
            "/Applications/微信.app",
            "\(NSHomeDirectory())/Applications/\(name).app",
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        // 用 NSWorkspace 按名称搜索
        if let bid = bundleIdentifierHint(for: name),
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
            return url
        }
        return nil
    }

    private func bundleIdentifierHint(for name: String) -> String? {
        let lower = name.lowercased()
        if lower.contains("微信") || lower == "wechat" || lower == "weixin" {
            return "com.tencent.xinWeChat"
        }
        return nil
    }

    /// 用 Apple Events 激活（微信等对 NSRunningApplication.activate 不敏感时有效）。
    private func activateViaAppleScript(bundleIdentifier: String?, applicationName: String) {
        let script: String
        if let bid = bundleIdentifier, !bid.isEmpty {
            script = """
            try
                tell application id "\(bid)" to activate
            end try
            """
        } else {
            let escaped = applicationName.replacingOccurrences(of: "\"", with: "\\\"")
            script = """
            try
                tell application "\(escaped)" to activate
            end try
            """
        }
        var error: NSDictionary?
        if let appleScript = NSAppleScript(source: script) {
            appleScript.executeAndReturnError(&error)
            if let error {
                logger.debug("AppleScript activate failed: \(String(describing: error), privacy: .public)")
            } else {
                logger.info("AppleScript activated \(bundleIdentifier ?? applicationName, privacy: .public)")
            }
        }
    }

    /// 只恢复主窗口/标准窗口的最小化，不指定某一个会话窗口。
    private func restoreMainWindowsIfNeeded(for pid: pid_t) {
        guard AXWindowProvider.isTrusted() else { return }
        let appElement = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            appElement,
            kAXWindowsAttribute as CFString,
            &windowsRef
        ) == .success,
            let windows = windowsRef as? [AXUIElement]
        else { return }

        for window in windows {
            let role = AXWindowProvider.stringAttribute(window, kAXRoleAttribute as CFString) ?? ""
            guard role == (kAXWindowRole as String) else { continue }
            let sub = AXWindowProvider.stringAttribute(window, kAXSubroleAttribute as CFString) ?? ""
            // 优先标准窗口；跳过工具条/浮层
            if !sub.isEmpty,
               sub != (kAXStandardWindowSubrole as String),
               sub != (kAXDialogSubrole as String),
               sub != (kAXFloatingWindowSubrole as String) {
                continue
            }
            if AXWindowProvider.boolAttribute(window, kAXMinimizedAttribute as CFString) {
                AXUIElementSetAttributeValue(
                    window,
                    kAXMinimizedAttribute as CFString,
                    kCFBooleanFalse
                )
            }
        }
    }

    /// 把该应用的标准窗口按面积从大到小 raise（适配微信：主聊天窗未必是 kAXMainWindow）。
    private func raiseStandardWindows(of pid: pid_t) {
        guard AXWindowProvider.isTrusted() else { return }
        let appElement = AXUIElementCreateApplication(pid)

        // 先尝试官方 main / focused
        var mainRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            appElement,
            kAXMainWindowAttribute as CFString,
            &mainRef
        ) == .success,
            let mainWindow = mainRef {
            let el = mainWindow as! AXUIElement
            AXUIElementPerformAction(el, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(el, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        }

        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            appElement,
            kAXWindowsAttribute as CFString,
            &windowsRef
        ) == .success,
            let windows = windowsRef as? [AXUIElement]
        else { return }

        struct Ranked {
            let element: AXUIElement
            let area: CGFloat
            let isMain: Bool
        }

        var ranked: [Ranked] = []
        for window in windows {
            let role = AXWindowProvider.stringAttribute(window, kAXRoleAttribute as CFString) ?? ""
            guard role == (kAXWindowRole as String) else { continue }
            let sub = AXWindowProvider.stringAttribute(window, kAXSubroleAttribute as CFString) ?? ""
            if !sub.isEmpty,
               sub != (kAXStandardWindowSubrole as String),
               sub != (kAXDialogSubrole as String),
               sub != "" {
                // 仍允许空 subrole；跳过明确的工具条等
                if sub == (kAXFloatingWindowSubrole as String) {
                    // 微信小浮窗也允许 raise，但排在后面
                } else if sub != (kAXSystemDialogSubrole as String) {
                    continue
                }
            }
            let size = AXWindowProvider.sizeAttribute(window, kAXSizeAttribute as CFString) ?? .zero
            let area = max(0, size.width) * max(0, size.height)
            let isMain = AXWindowProvider.boolAttribute(window, kAXMainAttribute as CFString)
            ranked.append(Ranked(element: window, area: area, isMain: isMain))
        }

        // 主窗口优先，其次面积大的
        ranked.sort {
            if $0.isMain != $1.isMain { return $0.isMain && !$1.isMain }
            return $0.area > $1.area
        }

        // 先 raise 小的再 raise 大的，保证最大的在最前；或只 raise top 几个
        for item in ranked.prefix(6).reversed() {
            AXUIElementPerformAction(item.element, kAXRaiseAction as CFString)
        }
        if let top = ranked.first {
            AXUIElementSetAttributeValue(top.element, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(top.element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(top.element, kAXRaiseAction as CFString)
        }
    }

    private func activateOnMain(_ window: WindowItem) throws {
        guard AXWindowProvider.isTrusted() else {
            // 无权限时至少激活应用本体
            try activateApplicationOnMain(
                bundleIdentifier: window.bundleIdentifier,
                preferredPID: window.processID,
                applicationName: window.applicationName
            )
            return
        }

        guard let app = NSRunningApplication(processIdentifier: window.processID) else {
            throw SwitchError.applicationUnavailable
        }

        guard let axWindow = AXWindowProvider.resolveElement(for: window) else {
            // 兜底：仅激活应用本体
            logger.warning("AX window not found, activating app only. pid=\(window.processID)")
            try activateApplicationOnMain(
                bundleIdentifier: window.bundleIdentifier,
                preferredPID: window.processID,
                applicationName: window.applicationName
            )
            return
        }

        // 恢复最小化
        if AXWindowProvider.boolAttribute(axWindow, kAXMinimizedAttribute as CFString) {
            AXUIElementSetAttributeValue(
                axWindow,
                kAXMinimizedAttribute as CFString,
                kCFBooleanFalse
            )
        }

        // 若应用被隐藏，取消隐藏
        if app.isHidden {
            app.unhide()
        }

        NSApp.deactivate()
        NSApp.yieldActivation(to: app)
        var ok = app.activate()
        if !ok {
            ok = app.activate(options: [.activateAllWindows])
        }

        let raiseStatus = AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
        if raiseStatus != .success {
            logger.debug("Raise failed (\(raiseStatus.rawValue)), trying main/focused attributes")
            AXUIElementSetAttributeValue(axWindow, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(axWindow, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            _ = app.activate(options: [.activateAllWindows])
        }

        // 微信等：activate 后仍可能不在前台，补一刀 open
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier {
            if let bid = app.bundleIdentifier,
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                openAndActivate(url: url)
            } else if let url = app.bundleURL {
                openAndActivate(url: url)
            }
            // 再 raise 目标窗口
            AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
        }

        logger.info("Activated window for \(window.bundleIdentifier ?? "?", privacy: .public)")
    }

    // MARK: - 窗口控制(关闭 / 最小化 / 隐藏)

    /// 关闭目标窗口(AX "AXClose" action,失败时 AppleScript 兜底)。依赖辅助功能权限。
    nonisolated func close(_ window: WindowItem) async throws {
        try await MainActor.run {
            guard AXWindowProvider.isTrusted() else {
                throw SwitchError.accessibilityPermissionDenied
            }
            guard let element = AXWindowProvider.resolveElement(for: window) else {
                throw SwitchError.windowUnavailable
            }
            var status = AXUIElementPerformAction(element, "AXClose" as CFString)
            if status != .success {
                logger.warning("AXClose failed (\(status.rawValue)), trying AppleScript for pid \(window.processID)")
                closeViaAppleScript(window)
                // AppleScript 走系统事件，成功与否难以即时确认，视为已尝试
                status = .success
            }
            logger.info("Closed window for \(window.bundleIdentifier ?? "?", privacy: .public)")
        }
    }

    /// AppleScript 兜底关闭：System Events 点击目标窗口的关闭按钮(第 1 个按钮)。
    private func closeViaAppleScript(_ window: WindowItem) {
        let escapedTitle = window.title
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        try
            tell application "System Events" to tell process "\(window.applicationName)"
                click button 1 of (first window whose title is "\(escapedTitle)")
            end tell
        end try
        """
        var error: NSDictionary?
        if let appleScript = NSAppleScript(source: script) {
            appleScript.executeAndReturnError(&error)
            if let error {
                logger.debug("AppleScript close failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// 最小化目标窗口(设置 kAXMinimizedAttribute = true)。依赖辅助功能权限。
    nonisolated func minimize(_ window: WindowItem) async throws {
        try await MainActor.run {
            guard AXWindowProvider.isTrusted() else {
                throw SwitchError.accessibilityPermissionDenied
            }
            guard let element = AXWindowProvider.resolveElement(for: window) else {
                throw SwitchError.windowUnavailable
            }
            let status = AXUIElementSetAttributeValue(
                element,
                kAXMinimizedAttribute as CFString,
                kCFBooleanTrue
            )
            guard status == .success else {
                logger.warning("Minimize failed (\(status.rawValue)) for pid \(window.processID)")
                throw SwitchError.activationFailed
            }
            logger.info("Minimized window for \(window.bundleIdentifier ?? "?", privacy: .public)")
        }
    }

    /// 还原最小化的窗口(设置 kAXMinimizedAttribute = false)。依赖辅助功能权限。
    nonisolated func restore(_ window: WindowItem) async throws {
        try await MainActor.run {
            guard AXWindowProvider.isTrusted() else {
                throw SwitchError.accessibilityPermissionDenied
            }
            guard let element = AXWindowProvider.resolveElement(for: window) else {
                throw SwitchError.windowUnavailable
            }
            let status = AXUIElementSetAttributeValue(
                element,
                kAXMinimizedAttribute as CFString,
                kCFBooleanFalse
            )
            guard status == .success else {
                logger.warning("Restore failed (\(status.rawValue)) for pid \(window.processID)")
                throw SwitchError.activationFailed
            }
            logger.info("Restored window for \(window.bundleIdentifier ?? "?", privacy: .public)")
        }
    }

    /// 最大化/还原切换：优先 AX "AXZoom" action；部分应用不支持时
    /// 兜底点击窗口的绿色 zoom 按钮（kAXZoomButtonAttribute + press）。
    /// 依赖辅助功能权限。
    nonisolated func zoom(_ window: WindowItem) async throws {
        try await MainActor.run {
            guard AXWindowProvider.isTrusted() else {
                throw SwitchError.accessibilityPermissionDenied
            }
            guard let element = AXWindowProvider.resolveElement(for: window) else {
                throw SwitchError.windowUnavailable
            }
            var status = AXUIElementPerformAction(element, "AXZoom" as CFString)
            if status != .success {
                if let zoomButton = AXWindowProvider.zoomButton(of: element) {
                    status = AXUIElementPerformAction(zoomButton, kAXPressAction as CFString)
                }
            }
            guard status == .success else {
                logger.warning("Zoom failed (\(status.rawValue)) for pid \(window.processID)")
                throw SwitchError.activationFailed
            }
            logger.info("Zoomed window for \(window.bundleIdentifier ?? "?", privacy: .public)")
        }
    }
}
