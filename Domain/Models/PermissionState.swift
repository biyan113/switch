import Foundation

enum AccessibilityPermissionState: String, Sendable, Codable {
    case unknown
    case denied
    case granted
}

enum ScreenCapturePermissionState: String, Sendable, Codable {
    case unknown
    case denied
    case granted
}

struct PermissionState: Sendable, Equatable {
    var accessibility: AccessibilityPermissionState = .unknown
    var screenCapture: ScreenCapturePermissionState = .unknown

    var canSwitchWindows: Bool {
        accessibility == .granted
    }

    var canShowThumbnails: Bool {
        screenCapture == .granted
    }
}

enum SwitchError: LocalizedError, Sendable {
    case accessibilityPermissionDenied
    case screenCapturePermissionDenied
    case applicationUnavailable
    case windowUnavailable
    case activationFailed
    case snapshotFailed
    case invalidShortcut
    case persistenceFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityPermissionDenied:
            return "未获得辅助功能权限，暂时不能切换具体窗口。"
        case .screenCapturePermissionDenied:
            return "未获得屏幕录制权限，无法显示窗口缩略图。"
        case .applicationUnavailable:
            return "目标应用当前不可用。"
        case .windowUnavailable:
            return "无法切换到这个窗口，窗口可能已经关闭。"
        case .activationFailed:
            return "窗口切换失败，请重试或重新扫描窗口。"
        case .snapshotFailed:
            return "窗口列表刷新失败。"
        case .invalidShortcut:
            return "快捷键无效或与其他应用冲突。"
        case .persistenceFailed:
            return "设置保存失败。"
        }
    }
}
