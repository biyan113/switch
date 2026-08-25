import SwiftUI

@main
struct SwitchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            if let env = AppDelegate.sharedEnv {
                SettingsView(env: env)
                    .environment(env.state)
                    .frame(minWidth: 420, minHeight: 280)
            } else {
                Text("正在加载…")
                    .frame(width: 280, height: 160)
            }
        }
    }
}
