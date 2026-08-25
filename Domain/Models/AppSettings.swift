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
    /// 按应用名忽略(无 Bundle ID 的应用,如 XPC 服务),设置面板可恢复
    var ignoredApplicationNames: [String] = []
    var ignoreSystemHelperWindows: Bool = true
    var buttonPlacement: FloatingButtonPlacement = .default
    /// 窗口条目右侧的操作按钮(关闭/最大化-最小化-还原切换/隐藏)是否显示
    var showCloseButton: Bool = true
    var showMaximizeButton: Bool = true
    var showHideButton: Bool = true

    static let `default` = AppSettings()
}
