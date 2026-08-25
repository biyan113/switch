import AppKit
import Foundation
import OSLog

@MainActor
final class AppLifecycleController {
    let env: AppEnvironment
    private let logger = Logger.ui

    private var floatingController: FloatingButtonController?
    private var switcherController: SwitcherPanelController?
    private var refreshCoordinator: WindowRefreshCoordinator?
    private var settingsWindow: SettingsWindowController?
    private var idleTimer: Timer?
    private var globalClickMonitor: Any?
    private var switcherPresentationGeneration: UInt64 = 0

    init(env: AppEnvironment) {
        self.env = env
    }

    func start() {
        env.loadPersistedState()
        NSApp.setActivationPolicy(.accessory)

        floatingController = FloatingButtonController(
            env: env,
            onTap: { [weak self] in
                self?.toggleSwitcher()
            }
        )
        switcherController = SwitcherPanelController(env: env) { [weak self] window in
            Task { await self?.activate(window) }
        } onClose: { [weak self] in
            self?.hideSwitcher()
        }
        settingsWindow = SettingsWindowController(env: env)

        setupStatusBar()
        setupObservers()
        setupRefreshCoordinator()

        if env.state.isFloatingButtonVisible {
            floatingController?.show()
        }

        Task { await refreshWindows(reason: .manual) }
        startIdleRefresh()

        env.accessibilityPermission.startPolling { [weak self] state in
            guard let self else { return }
            self.env.state.permissionState.accessibility = state
            if state == .granted {
                self.env.accessibilityObserver.start()
                self.env.accessibilityObserver.rebuildObservers()
                Task { await self.refreshWindows(reason: .permissionChanged) }
            } else {
                self.env.accessibilityObserver.stop()
            }
        }

        logger.info("Switch lifecycle started")
    }

    func stop() {
        idleTimer?.invalidate()
        removeClickMonitor()
        env.accessibilityPermission.stopPolling()
        env.workspaceObserver.stop()
        env.displayObserver.stop()
        env.accessibilityObserver.stop()
        Task {
            await refreshCoordinator?.cancel()
        }
        floatingController?.hide()
        switcherController?.hide()
        env.saveSettings()
    }

    func toggleFloatingButton() {
        env.state.isFloatingButtonVisible.toggle()
        if env.state.isFloatingButtonVisible {
            floatingController?.show()
        } else {
            floatingController?.hide()
        }
        env.statusBarService.setFloatingButtonVisible(env.state.isFloatingButtonVisible)
    }

    func openSettings() {
        settingsWindow?.show()
    }

    func openAccessibilitySettings() {
        env.accessibilityPermission.requestAccess()
        env.accessibilityPermission.openSystemSettings()
    }

    // MARK: - Switcher

    func toggleSwitcher() {
        if env.state.isSwitcherVisible {
            hideSwitcher()
        } else {
            showSwitcher()
        }
    }

    func showSwitcher() {
        switcherPresentationGeneration &+= 1
        env.state.isSwitcherVisible = true
        env.state.ensureSelection()
        Task { await refreshWindows(reason: .panelOpened) }
        switcherController?.show(anchor: floatingController?.panelFrame)
        floatingController?.refreshAppearanceForSwitcher()
        installClickMonitor()
    }

    func hideSwitcher() {
        switcherPresentationGeneration &+= 1
        env.state.isSwitcherVisible = false
        switcherController?.hide()
        removeClickMonitor()
        floatingController?.refreshAppearanceForSwitcher()
    }

    private func hideSwitcherImmediately() {
        switcherPresentationGeneration &+= 1
        env.state.isSwitcherVisible = false
        switcherController?.hideImmediately()
        removeClickMonitor()
        floatingController?.refreshAppearanceForSwitcher()
    }

    func activate(_ window: WindowItem) async {
        hideSwitcherImmediately()
        do {
            try await env.activator.activate(window)
        } catch {
            env.state.lastErrorMessage = error.localizedDescription
            logger.error("Activate failed: \(error.localizedDescription, privacy: .public)")
        }
        Task { await refreshWindows(reason: .manual) }
    }

    func refreshWindows(reason: RefreshReason) async {
        if reason == .manual || reason == .panelOpened {
            env.state.isRefreshing = true
        }
        await env.snapshotService.updateSettings(env.state.settings)
        let snapshot = await env.snapshotService.createSnapshot()
        env.state.applySnapshot(snapshot)
        floatingController?.updateBadge(count: env.state.windows.count)
        env.state.isRefreshing = false
    }

    func requestRefresh(reason: RefreshReason) {
        Task {
            await refreshCoordinator?.requestRefresh(reason: reason)
        }
    }

    // MARK: - 窗口条目控制(关闭 / 最小化 / 隐藏)

    func closeWindow(_ window: WindowItem) {
        Task {
            do {
                try await env.activator.close(window)
            } catch {
                env.state.lastErrorMessage = error.localizedDescription
                logger.error("Close failed: \(error.localizedDescription, privacy: .public)")
            }
            await refreshWindows(reason: .manual)
        }
    }

    func minimizeWindow(_ window: WindowItem) {
        Task {
            do {
                try await env.activator.minimize(window)
            } catch {
                env.state.lastErrorMessage = error.localizedDescription
                logger.error("Minimize failed: \(error.localizedDescription, privacy: .public)")
            }
            await refreshWindows(reason: .manual)
        }
    }

    func restoreWindow(_ window: WindowItem) {
        Task {
            do {
                try await env.activator.restore(window)
            } catch {
                env.state.lastErrorMessage = error.localizedDescription
                logger.error("Restore failed: \(error.localizedDescription, privacy: .public)")
            }
            await refreshWindows(reason: .manual)
        }
    }

    func zoomWindow(_ window: WindowItem) {
        Task {
            do {
                try await env.activator.zoom(window)
            } catch {
                env.state.lastErrorMessage = error.localizedDescription
                logger.error("Zoom failed: \(error.localizedDescription, privacy: .public)")
            }
            await refreshWindows(reason: .manual)
        }
    }

    /// 把应用加入忽略列表（从窗口列表永久隐藏，应用照常运行）。
    /// 有 Bundle ID 走 ignoredBundleIdentifiers；无则用应用名进 ignoredTitleKeywords。
    /// 恢复入口：设置 → 已隐藏的应用 → 重新显示。
    func ignoreWindowApp(_ window: WindowItem) {
        var changed = false
        if let bid = window.bundleIdentifier, !bid.isEmpty {
            if !env.state.settings.ignoredBundleIdentifiers.contains(where: { $0.caseInsensitiveCompare(bid) == .orderedSame }) {
                env.state.settings.ignoredBundleIdentifiers.append(bid)
                changed = true
            }
        } else {
            let name = window.applicationName
            if !env.state.settings.ignoredApplicationNames.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                env.state.settings.ignoredApplicationNames.append(name)
                changed = true
            }
        }
        guard changed else { return }
        env.state.bumpSettingsRevision()
        env.settingsStore.save(env.state.settings)
        env.accessibilityObserver.updateIgnoredBundleIDs(env.state.settings.ignoredBundleIdentifiers)
        Task { await refreshWindows(reason: .ignoreListChanged) }
    }

    // MARK: - Setup

    private func setupStatusBar() {
        guard env.state.settings.showMenuBarIcon else { return }
        env.statusBarService.onOpenSwitcher = { [weak self] in self?.showSwitcher() }
        env.statusBarService.onToggleFloatingButton = { [weak self] in self?.toggleFloatingButton() }
        env.statusBarService.onOpenSettings = { [weak self] in self?.openSettings() }
        env.statusBarService.onCheckPermissions = { [weak self] in self?.openAccessibilitySettings() }
        env.statusBarService.onQuit = { NSApp.terminate(nil) }
        env.statusBarService.setup()
        env.statusBarService.setFloatingButtonVisible(env.state.isFloatingButtonVisible)
    }

    private func setupObservers() {
        env.workspaceObserver.onChange = { [weak self] in
            self?.requestRefresh(reason: .workspaceEvent)
        }
        env.displayObserver.onChange = { [weak self] in
            self?.floatingController?.handleDisplayChange()
            self?.requestRefresh(reason: .displayChanged)
        }
        env.accessibilityObserver.onChange = { [weak self] in
            self?.requestRefresh(reason: .axEvent)
        }
        env.workspaceObserver.start()
        env.displayObserver.start()
        if env.state.permissionState.accessibility == .granted {
            env.accessibilityObserver.start()
        }
    }

    private func setupRefreshCoordinator() {
        refreshCoordinator = WindowRefreshCoordinator { [weak self] reason in
            await self?.refreshWindows(reason: reason)
        }
    }

    private func startIdleRefresh() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.requestRefresh(reason: .timer)
            }
        }
    }

    private func installClickMonitor() {
        removeClickMonitor()
        guard env.state.settings.closeOnOutsideClick else { return }
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            Task { @MainActor in
                self?.handleOutsideClick(event)
            }
        }
    }

    private func handleOutsideClick(_ event: NSEvent) {
        guard env.state.isSwitcherVisible else { return }
        let location = NSEvent.mouseLocation
        if let switcherFrame = switcherController?.panelFrame, switcherFrame.contains(location) {
            return
        }
        if let buttonFrame = floatingController?.panelFrame, buttonFrame.contains(location) {
            return
        }
        hideSwitcher()
    }

    private func removeClickMonitor() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
    }
}
