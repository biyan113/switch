import ApplicationServices
import AppKit
import Foundation
import OSLog

@MainActor
final class AccessibilityPermissionService {
    private let logger = Logger(subsystem: "com.switch.app", category: "Permission")
    private var pollTask: Task<Void, Never>?

    var state: AccessibilityPermissionState {
        AXIsProcessTrusted() ? .granted : .denied
    }

    func refresh() -> AccessibilityPermissionState {
        let s = state
        logger.info("Accessibility permission: \(s.rawValue, privacy: .public)")
        return s
    }

    /// 弹出系统辅助功能授权提示。
    @discardableResult
    func requestAccess() -> AccessibilityPermissionState {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        return trusted ? .granted : .denied
    }

    func openSystemSettings() {
        // macOS 13+ 隐私面板深链
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.preference.security"
        ]
        for s in candidates {
            if let url = URL(string: s), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    /// 当前可执行文件路径，便于用户在系统设置中识别正确条目。
    var executablePath: String {
        Bundle.main.bundlePath
    }

    /// 轮询权限变化（用户从系统设置返回后）。
    func startPolling(interval: TimeInterval = 1.5, onChange: @escaping @MainActor (AccessibilityPermissionState) -> Void) {
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            var last = state
            onChange(last)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                let current = self.state
                if current != last {
                    last = current
                    onChange(current)
                }
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }
}
