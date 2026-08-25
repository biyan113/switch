import CoreGraphics
import Foundation

enum WindowFilter {
    /// 系统 / 辅助进程，通常不是用户可切换窗口。
    static let systemBundlePrefixes: [String] = [
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.SystemUIServer",
        "com.apple.dock",
        "com.apple.loginwindow",
        "com.apple.Spotlight",
        "com.apple.WindowManager",
        "com.apple.screencaptureui",
        "com.apple.TextInputUI",
        "com.apple.accessibility",
        "com.apple.universalcontrol",
        "com.apple.AirPlayUIAgent",
        "com.apple.viewbridge",
        "com.apple.WebKit.WebContent",
        "com.apple.appkit.xpc.openAndSavePanelService",
        "com.apple.quicklook.QuickLookUIService",
        "com.apple.LocalAuthenticationRemoteService",
        // AutoFill / 密码 / 凭据辅助（不该出现在切换列表）
        "com.apple.PasswordManager",
        "com.apple.Passwords",
        "com.apple.AuthKitUI",
        "com.apple.LocalAuthentication",
        "com.apple.CoreAuthentication",
        "com.apple.CredentialProvider",
        "com.apple.Safari.Password",
        "com.apple.SafariPlatformSupport",
        "com.apple.inputmethod",
        "com.apple.TextInputMenuAgent",
        "com.apple.chronod",
        "com.apple.WidgetKit",
        "com.apple.CoreServicesUIAgent",
        "com.apple.UserNotificationCenter",
        "com.apple.SoftwareUpdate",
        "com.apple.installer",
        "com.apple.AppStoreDaemon",
        "com.1password",
        "com.agilebits",
        "com.bitwarden",
        "com.lastpass",
        "com.dashlane",
        "app.proton.pass",
    ]

    /// 内置：标题 / 应用名包含这些词则默认过滤（不依赖用户设置）
    static let builtInIgnoreKeywords: [String] = [
        "autofill",
        "auto fill",
        "auto-fill",
        "自动填充",
        "密码自动填充",
        "password autofill",
        "credential",
        "strong password",
        "强密码",
        "verification code",
        "验证码",
        "passkey",
        "通行密钥",
        "touch id",
        "face id",
        "opt+enter", // 部分输入法浮层
    ]

    /// 按应用显示名精确/前缀忽略
    static let builtInIgnoredOwnerNames: [String] = [
        "Dock",
        "Control Center",
        "Notification Center",
        "Window Server",
        "Wallpaper",
        "AutoFill",
        "AutoFillCredentialProvider",
        "Password AutoFill",
        "Passwords",
        "密码",
        "SystemUIServer",
        "TextInputMenuAgent",
        "Universal Control",
        "Spotlight",
        "loginwindow",
        "CoreServicesUIAgent",
        "UserNotificationCenter",
        "LocalAuthenticationRemoteService",
        "Open and Save Panel Service",
        "QuickLookUIService",
        "1Password",
        "Bitwarden",
        "LastPass",
        "Dashlane",
    ]

    static let minWidth: CGFloat = 50
    static let minHeight: CGFloat = 50
    static let minAlpha: CGFloat = 0.05

    static func shouldInclude(
        ownerPID: pid_t,
        ownerName: String?,
        bundleIdentifier: String?,
        title: String?,
        layer: Int,
        bounds: CGRect,
        alpha: CGFloat,
        settings: AppSettings,
        selfPID: pid_t
    ) -> Bool {
        if ownerPID == selfPID { return false }

        if let bid = bundleIdentifier {
            if bid == Bundle.main.bundleIdentifier { return false }
            if settings.ignoredBundleIdentifiers.contains(where: { $0.caseInsensitiveCompare(bid) == .orderedSame }) {
                return false
            }
        }

        if settings.ignoreSystemHelperWindows,
           shouldIgnoreSystemHelper(ownerName: ownerName, bundleIdentifier: bundleIdentifier) {
            return false
        }

        if layer != 0 {
            // 保留 layer 0 普通窗口；部分工具可能非 0，MVP 严格过滤
            return false
        }

        if bounds.width < minWidth || bounds.height < minHeight {
            return false
        }

        if alpha < minAlpha {
            return false
        }

        // 内置关键词（AutoFill 等）— 默认始终生效
        if settings.ignoreSystemHelperWindows {
            if matchesBuiltInNoise(title: title, ownerName: ownerName) {
                return false
            }
        }

        if let title, !title.isEmpty {
            let lower = title.lowercased()
            for keyword in settings.ignoredTitleKeywords where lower.contains(keyword.lowercased()) {
                return false
            }
        }

        // 按应用名忽略（无 Bundle ID 时从列表点「忽略」会写入关键词）
        if let ownerName, !ownerName.isEmpty {
            let lowerName = ownerName.lowercased()
            for keyword in settings.ignoredTitleKeywords where lowerName == keyword.lowercased()
                || lowerName.contains(keyword.lowercased()) {
                return false
            }
        }

        return true
    }

    /// 在读取 AX 窗口之前即可判定的系统辅助进程。
    /// 同时检查 bundle ID 和 CGWindow ownerName，因为 XPC 服务通常不会出现在
    /// `NSWorkspace.runningApplications` 中，因而可能拿不到 bundle ID。
    static func shouldIgnoreSystemHelper(
        ownerName: String?,
        bundleIdentifier: String?
    ) -> Bool {
        if let bundleIdentifier, !bundleIdentifier.isEmpty {
            let lowerBid = bundleIdentifier.lowercased()
            for prefix in systemBundlePrefixes {
                let lowerPrefix = prefix.lowercased()
                if lowerBid == lowerPrefix || lowerBid.hasPrefix(lowerPrefix) {
                    return true
                }
            }
            if lowerBid.contains("autofill")
                || lowerBid.contains("credentialprovider")
                || lowerBid.contains("passwordmanager")
                || lowerBid.contains("authkit") {
                return true
            }
        }

        return matchesBuiltInNoise(title: nil, ownerName: ownerName)
    }

    private static func matchesBuiltInNoise(title: String?, ownerName: String?) -> Bool {
        if let ownerName {
            for name in builtInIgnoredOwnerNames {
                if ownerName.caseInsensitiveCompare(name) == .orderedSame
                    || ownerName.localizedCaseInsensitiveContains(name) {
                    // 避免「密码」误伤普通含「密码」的文档名作为 ownerName 较少见
                    if name == "密码" {
                        if ownerName.caseInsensitiveCompare("密码") == .orderedSame
                            || ownerName.localizedCaseInsensitiveContains("密码自动") {
                            return true
                        }
                        continue
                    }
                    return true
                }
            }
            let lowerOwner = ownerName.lowercased()
            if lowerOwner.contains("autofill") || lowerOwner.contains("auto fill") {
                return true
            }
        }

        if let title, !title.isEmpty {
            let lower = title.lowercased()
            for keyword in builtInIgnoreKeywords where lower.contains(keyword) {
                return true
            }
        }
        return false
    }

    static func frameSignature(_ frame: CGRect) -> String {
        let x = Int(frame.origin.x.rounded())
        let y = Int(frame.origin.y.rounded())
        let w = Int(frame.size.width.rounded())
        let h = Int(frame.size.height.rounded())
        return "\(x),\(y),\(w),\(h)"
    }
}
