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
    /// 窗口条目右侧的操作按钮(关闭/隐藏-显示切换/持久隐藏)是否显示
    var showCloseButton: Bool = true
    var showMinimizeButton: Bool = true
    var showHideButton: Bool = true

    static let `default` = AppSettings()

    enum CodingKeys: String, CodingKey {
        case showFloatingButtonOnLaunch
        case showMenuBarIcon
        case showInFullscreen
        case closeOnOutsideClick
        case buttonDiameter
        case buttonOpacity
        case ignoredBundleIdentifiers
        case ignoredTitleKeywords
        case ignoredApplicationNames
        case ignoreSystemHelperWindows
        case buttonPlacement
        case showCloseButton
        case showMinimizeButton
        case showHideButton
    }
}

// 容错解码：新增字段后旧 JSON 缺少该 key 时用默认值，
// 避免 decode 抛 keyNotFound 导致整个设置被重置为默认。
extension AppSettings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showFloatingButtonOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .showFloatingButtonOnLaunch) ?? true
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        showInFullscreen = try c.decodeIfPresent(Bool.self, forKey: .showInFullscreen) ?? true
        closeOnOutsideClick = try c.decodeIfPresent(Bool.self, forKey: .closeOnOutsideClick) ?? true
        buttonDiameter = try c.decodeIfPresent(Double.self, forKey: .buttonDiameter) ?? 52
        buttonOpacity = try c.decodeIfPresent(Double.self, forKey: .buttonOpacity) ?? 0.92
        ignoredBundleIdentifiers = try c.decodeIfPresent([String].self, forKey: .ignoredBundleIdentifiers) ?? []
        ignoredTitleKeywords = try c.decodeIfPresent([String].self, forKey: .ignoredTitleKeywords) ?? []
        ignoredApplicationNames = try c.decodeIfPresent([String].self, forKey: .ignoredApplicationNames) ?? []
        ignoreSystemHelperWindows = try c.decodeIfPresent(Bool.self, forKey: .ignoreSystemHelperWindows) ?? true
        buttonPlacement = try c.decodeIfPresent(FloatingButtonPlacement.self, forKey: .buttonPlacement) ?? .default
        showCloseButton = try c.decodeIfPresent(Bool.self, forKey: .showCloseButton) ?? true
        showMinimizeButton = try c.decodeIfPresent(Bool.self, forKey: .showMinimizeButton) ?? true
        showHideButton = try c.decodeIfPresent(Bool.self, forKey: .showHideButton) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(showFloatingButtonOnLaunch, forKey: .showFloatingButtonOnLaunch)
        try c.encode(showMenuBarIcon, forKey: .showMenuBarIcon)
        try c.encode(showInFullscreen, forKey: .showInFullscreen)
        try c.encode(closeOnOutsideClick, forKey: .closeOnOutsideClick)
        try c.encode(buttonDiameter, forKey: .buttonDiameter)
        try c.encode(buttonOpacity, forKey: .buttonOpacity)
        try c.encode(ignoredBundleIdentifiers, forKey: .ignoredBundleIdentifiers)
        try c.encode(ignoredTitleKeywords, forKey: .ignoredTitleKeywords)
        try c.encode(ignoredApplicationNames, forKey: .ignoredApplicationNames)
        try c.encode(ignoreSystemHelperWindows, forKey: .ignoreSystemHelperWindows)
        try c.encode(buttonPlacement, forKey: .buttonPlacement)
        try c.encode(showCloseButton, forKey: .showCloseButton)
        try c.encode(showMinimizeButton, forKey: .showMinimizeButton)
        try c.encode(showHideButton, forKey: .showHideButton)
    }
}
