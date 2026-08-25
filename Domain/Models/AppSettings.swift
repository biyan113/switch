import CoreGraphics
import Foundation

/// 圆点浮标在某块屏幕上的自由位置（相对 visibleFrame 的 0...1）。
struct FloatingButtonPlacement: Codable, Sendable, Equatable {
    var displayUUID: String
    var xRatio: Double
    var yRatio: Double

    static let `default` = FloatingButtonPlacement(
        displayUUID: "main",
        xRatio: 0.92,
        yRatio: 0.55
    )
}

struct AppSettings: Codable, Sendable, Equatable {
    var showFloatingButtonOnLaunch: Bool = true
    var showMenuBarIcon: Bool = true
    var showInFullscreen: Bool = true
    var closeOnOutsideClick: Bool = true
    var buttonDiameter: Double = 52
    var buttonOpacity: Double = 0.92
    var ignoredBundleIdentifiers: [String] = []
    var ignoredTitleKeywords: [String] = []
    var ignoreSystemHelperWindows: Bool = true
    var buttonPlacement: FloatingButtonPlacement = .default
    /// 窗口条目右侧的操作按钮(关闭/最小化/隐藏)是否显示
    var showCloseButton: Bool = true
    var showMinimizeButton: Bool = true
    var showHideButton: Bool = true

    static let `default` = AppSettings()
}
