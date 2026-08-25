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
                Toggle("显示最大化按钮", isOn: $bindable.settings.showMaximizeButton)
                Toggle("显示隐藏按钮", isOn: $bindable.settings.showHideButton)
            }

            Section("已隐藏的应用") {
                if ignoredApps.isEmpty {
                    Text("没有隐藏的应用")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(ignoredApps, id: \.self) { app in
                    HStack {
                        Text(displayName(for: app))
                        Spacer()
                        Button("重新显示") {
                            unignore(app)
                        }
                        .controlSize(.small)
                    }
                }
                Text("点击条目上的隐藏按钮后，应用不再出现在窗口列表；在此处可重新显示。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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

    // MARK: - 已隐藏的应用管理

    private var ignoredApps: [String] {
        var items = state.settings.ignoredBundleIdentifiers
        items.append(contentsOf: state.settings.ignoredApplicationNames)
        return items
    }

    private func displayName(for app: String) -> String {
        // 先按 Bundle ID 解析成应用名,失败则原样显示(本身是名字)
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
            return url.lastPathComponent.replacingOccurrences(of: ".app", with: "")
        }
        return app
    }

    private func unignore(_ app: String) {
        if state.settings.ignoredBundleIdentifiers.contains(app) {
            state.settings.ignoredBundleIdentifiers.removeAll { $0 == app }
        } else {
            state.settings.ignoredApplicationNames.removeAll { $0 == app }
        }
        state.bumpSettingsRevision()
        env.settingsStore.save(state.settings)
        env.accessibilityObserver.updateIgnoredBundleIDs(state.settings.ignoredBundleIdentifiers)
        Task { await AppDelegate.sharedLifecycle?.requestRefresh(reason: .ignoreListChanged) }
    }
}
