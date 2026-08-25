import SwiftUI

struct SettingsView: View {
    let env: AppEnvironment
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var bindable = state
        Form {
            Section("圆点浮标") {
                Toggle("启动时显示圆点", isOn: $bindable.settings.showFloatingButtonOnLaunch)
                Slider(value: $bindable.settings.buttonDiameter, in: 40...72, step: 2) {
                    Text("大小")
                }
                Slider(value: $bindable.settings.buttonOpacity, in: 0.4...1.0) {
                    Text("不透明度")
                }
            }

            Section("窗口列表") {
                Toggle("点击外部关闭列表", isOn: $bindable.settings.closeOnOutsideClick)
                Toggle("全屏时也显示圆点", isOn: $bindable.settings.showInFullscreen)
            }

            Section("窗口条目操作") {
                Toggle("显示关闭按钮", isOn: $bindable.settings.showCloseButton)
                Toggle("显示最小化按钮", isOn: $bindable.settings.showMinimizeButton)
                Toggle("显示隐藏按钮", isOn: $bindable.settings.showHideButton)
            }

            Section("权限") {
                HStack {
                    Text("辅助功能")
                    Spacer()
                    Text(state.permissionState.accessibility == .granted ? "已授权" : "未授权")
                        .foregroundStyle(state.permissionState.accessibility == .granted ? .green : .orange)
                }
                Button("打开系统设置授权…") {
                    AppDelegate.sharedLifecycle?.openAccessibilitySettings()
                }
            }

            Section {
                Text("Switch 只列出已经打开的桌面窗口。点击圆点展开列表，再点某一窗口即可切换。圆点可拖到屏幕任意位置。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(8)
        .onChange(of: state.settings) { _, newValue in
            env.settingsStore.save(newValue)
            env.state.bumpSettingsRevision()
        }
    }
}
