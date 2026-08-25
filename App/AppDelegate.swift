import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var env: AppEnvironment?
    private var lifecycle: AppLifecycleController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let env = AppEnvironment()
        let lifecycle = AppLifecycleController(env: env)
        self.env = env
        self.lifecycle = lifecycle
        lifecycle.start()

        AppDelegate.sharedLifecycle = lifecycle
        AppDelegate.sharedEnv = env
    }

    func applicationWillTerminate(_ notification: Notification) {
        lifecycle?.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        return true
    }

    static var sharedLifecycle: AppLifecycleController?
    static var sharedEnv: AppEnvironment?
}
