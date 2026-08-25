import Foundation

@MainActor
final class AppEnvironment {
    let state: AppState
    let snapshotService: WindowSnapshotService
    let activator: SystemWindowActivator
    let settingsStore: SettingsStore
    let accessibilityPermission: AccessibilityPermissionService
    let statusBarService: StatusBarService
    let workspaceObserver: WorkspaceObserver
    let displayObserver: DisplayObserver
    let accessibilityObserver: AccessibilityObserver

    init() {
        state = AppState()
        snapshotService = WindowSnapshotService()
        activator = SystemWindowActivator()
        settingsStore = SettingsStore()
        accessibilityPermission = AccessibilityPermissionService()
        statusBarService = StatusBarService()
        workspaceObserver = WorkspaceObserver()
        displayObserver = DisplayObserver()
        accessibilityObserver = AccessibilityObserver()
    }

    func loadPersistedState() {
        state.settings = settingsStore.load()
        state.isFloatingButtonVisible = state.settings.showFloatingButtonOnLaunch
        refreshPermissions()
    }

    func saveSettings() {
        settingsStore.save(state.settings)
    }

    func refreshPermissions() {
        state.permissionState.accessibility = accessibilityPermission.refresh()
    }
}
