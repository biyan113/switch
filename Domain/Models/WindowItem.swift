import CoreGraphics
import Foundation

/// 窗口稳定身份。不单独依赖标题或 PID。
struct WindowIdentity: Hashable, Codable, Sendable {
    let bundleIdentifier: String
    let processID: pid_t
    let normalizedTitle: String
    let frameSignature: String
    let cgWindowID: CGWindowID?

    init(
        bundleIdentifier: String,
        processID: pid_t,
        normalizedTitle: String,
        frameSignature: String,
        cgWindowID: CGWindowID? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.processID = processID
        self.normalizedTitle = normalizedTitle
        self.frameSignature = frameSignature
        self.cgWindowID = cgWindowID
    }

    /// 用于固定记录匹配的弱身份（不含 PID）。
    var persistentKey: String {
        "\(bundleIdentifier)|\(normalizedTitle)|\(frameSignature)"
    }
}

/// 可切换的窗口条目。
struct WindowItem: Identifiable, Hashable, Sendable {
    let id: WindowIdentity
    let processID: pid_t
    let bundleIdentifier: String?
    let applicationName: String
    let title: String
    let normalizedTitle: String
    let frame: CGRect
    let cgWindowID: CGWindowID?
    let displayID: CGDirectDisplayID?
    let isOnScreen: Bool
    var isMinimized: Bool
    let isHidden: Bool
    let isActive: Bool
    let lastSeenAt: Date
    let lastActivatedAt: Date?
    let matchConfidence: WindowMatchConfidence
    /// 用户自定义名称（运行时叠加，不来自系统）
    var customAlias: String? = nil

    /// 列表主标题：优先自定义名称。
    var displayTitle: String {
        if let customAlias, !customAlias.isEmpty {
            return customAlias
        }
        return title.isEmpty ? "(无标题)" : title
    }

    /// 系统原始标题（有自定义名时作为副标题）。
    var systemTitle: String {
        title.isEmpty ? "(无标题)" : title
    }

    var hasCustomAlias: Bool {
        guard let customAlias else { return false }
        return !customAlias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var searchBlob: String {
        [applicationName, title, normalizedTitle, customAlias ?? "", bundleIdentifier ?? ""]
            .joined(separator: " ")
            .lowercased()
    }

    func withAlias(_ alias: String?) -> WindowItem {
        var copy = self
        copy.customAlias = alias
        return copy
    }

    /// 乐观更新最小化状态(控制按钮点击后本地即时生效,避免列表整体重建闪烁)
    func withMinimized(_ minimized: Bool) -> WindowItem {
        var copy = self
        copy.isMinimized = minimized
        return copy
    }

    /// 用于判断窗口快照是否需要替换。
    /// 不含采集时间，但必须包含会影响缩略图、屏幕分类和激活的实时字段。
    var stableContentKey: String {
        let frameKey = [frame.origin.x, frame.origin.y, frame.width, frame.height]
            .map { String(Int($0.rounded())) }
            .joined(separator: ",")
        return "\(bundleIdentifier ?? "")|\(processID)|\(normalizedTitle)|\(cgWindowID ?? 0)|\(frameKey)|\(displayID ?? 0)|\(isOnScreen)|\(isMinimized)|\(isHidden)|\(isActive)|\(customAlias ?? "")"
    }
}

enum WindowMatchConfidence: String, Hashable, Sendable, Codable {
    case exact
    case high
    case medium
    case low
}

struct WindowSnapshot: Sendable {
    let generatedAt: Date
    let windows: [WindowItem]

    static let empty = WindowSnapshot(generatedAt: .distantPast, windows: [])

    var isFresh: Bool {
        Date().timeIntervalSince(generatedAt) < 0.5
    }
}

struct ApplicationGroup: Identifiable, Hashable, Sendable {
    var id: String { bundleIdentifier ?? applicationName }
    let applicationName: String
    let bundleIdentifier: String?
    let windows: [WindowItem]
    var isCollapsed: Bool = false

    var windowCount: Int { windows.count }
}
