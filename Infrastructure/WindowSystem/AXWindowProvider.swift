import ApplicationServices
import Foundation
import OSLog

struct AXWindowInfo: Sendable {
    let processID: pid_t
    let title: String
    let role: String
    let subrole: String
    let frame: CGRect
    let isMinimized: Bool
    let isMain: Bool
    let isFocused: Bool
    /// AXUIElement 不可跨 actor 安全传递，激活时按 PID+title+frame 重新解析。
    let axIdentifier: String
}

enum AXWindowProvider {
    private static let logger = Logger(subsystem: "com.switch.app", category: "AXWindow")

    static func isTrusted(prompt: Bool = false) -> Bool {
        if prompt {
            // 使用字面量避免 Swift 6 对 CF 全局常量的 concurrency 报错
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    static func fetchWindows(for pid: pid_t, timeoutHint: TimeInterval = 0.4) -> [AXWindowInfo] {
        guard isTrusted() else { return [] }

        let budget = min(max(timeoutHint, 0.05), 5.0)
        let deadline = Date().addingTimeInterval(budget)
        let appElement = AXUIElementCreateApplication(pid)
        applyMessagingTimeout(budget, to: appElement)
        var windowsRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            appElement,
            kAXWindowsAttribute as CFString,
            &windowsRef
        )

        guard status == .success, let windows = windowsRef as? [AXUIElement] else {
            if status != .success {
                logger.debug("AX windows failed for pid \(pid): \(status.rawValue)")
            }
            return []
        }

        var result: [AXWindowInfo] = []
        result.reserveCapacity(windows.count)

        for window in windows {
            // AX messaging timeout is stored on the exact AXUIElement instance.
            // Setting it only on the application element does not cover the
            // child window elements returned above.
            guard prepare(window, for: deadline) else { break }
            let role = stringAttribute(window, kAXRoleAttribute as CFString) ?? ""
            guard role == (kAXWindowRole as String) else { continue }

            guard prepare(window, for: deadline) else { break }
            let subrole = stringAttribute(window, kAXSubroleAttribute as CFString) ?? ""
            // 标准窗口 / 对话框
            let allowedSubroles: Set<String> = [
                kAXStandardWindowSubrole as String,
                kAXDialogSubrole as String,
                kAXFloatingWindowSubrole as String,
                kAXSystemDialogSubrole as String,
                ""
            ]
            if !allowedSubroles.contains(subrole) {
                // 仍允许未知 subrole 的 AXWindow
            }

            guard prepare(window, for: deadline) else { break }
            let title = stringAttribute(window, kAXTitleAttribute as CFString) ?? ""
            guard prepare(window, for: deadline) else { break }
            let isMinimized = boolAttribute(window, kAXMinimizedAttribute as CFString)
            guard prepare(window, for: deadline) else { break }
            let isMain = boolAttribute(window, kAXMainAttribute as CFString)
            guard prepare(window, for: deadline) else { break }
            let isFocused = boolAttribute(window, kAXFocusedAttribute as CFString)
            guard prepare(window, for: deadline) else { break }
            let position = pointAttribute(window, kAXPositionAttribute as CFString)
            guard prepare(window, for: deadline) else { break }
            let size = sizeAttribute(window, kAXSizeAttribute as CFString)
            let frame = CGRect(origin: position ?? .zero, size: size ?? .zero)

            let identifier = "\(pid)|\(title)|\(WindowFilter.frameSignature(frame))"

            result.append(
                AXWindowInfo(
                    processID: pid,
                    title: title,
                    role: role,
                    subrole: subrole,
                    frame: frame,
                    isMinimized: isMinimized,
                    isMain: isMain,
                    isFocused: isFocused,
                    axIdentifier: identifier
                )
            )
        }

        return result
    }

    /// 根据 WindowItem 重新查找对应 AX 窗口元素（用于激活）。
    static func resolveElement(for window: WindowItem) -> AXUIElement? {
        guard isTrusted() else { return nil }
        let appElement = AXUIElementCreateApplication(window.processID)
        applyMessagingTimeout(0.4, to: appElement)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            appElement,
            kAXWindowsAttribute as CFString,
            &windowsRef
        ) == .success,
            let windows = windowsRef as? [AXUIElement]
        else {
            return nil
        }

        var best: (AXUIElement, Int)?

        for element in windows {
            applyMessagingTimeout(0.4, to: element)
            let title = stringAttribute(element, kAXTitleAttribute as CFString) ?? ""
            let position = pointAttribute(element, kAXPositionAttribute as CFString) ?? .zero
            let size = sizeAttribute(element, kAXSizeAttribute as CFString) ?? .zero
            let frame = CGRect(origin: position, size: size)

            var score = 0
            if title == window.title { score += 50 }
            else if SearchScorer.normalize(title) == window.normalizedTitle { score += 40 }
            else if !title.isEmpty, !window.title.isEmpty, title.contains(window.title) || window.title.contains(title) {
                score += 15
            }

            let sig = WindowFilter.frameSignature(frame)
            if sig == window.id.frameSignature { score += 40 }
            else {
                let dx = abs(frame.midX - window.frame.midX)
                let dy = abs(frame.midY - window.frame.midY)
                if dx < 40 && dy < 40 { score += 20 }
            }

            if score > (best?.1 ?? 0) {
                best = (element, score)
            }
        }

        if let best, best.1 >= 20 {
            return best.0
        }

        // 唯一窗口兜底
        if windows.count == 1 {
            return windows[0]
        }
        return nil
    }

    /// 窗口的绿色最大化（zoom）按钮元素，用于不支持 AXZoom action 的应用。
    static func zoomButton(of window: AXUIElement) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXZoomButtonAttribute as CFString, &ref) == .success,
              let ref
        else { return nil }
        return unsafeDowncast(ref, to: AXUIElement.self)
    }

    // MARK: - Attribute helpers

    /// Swift task cancellation cannot interrupt a synchronous AX message.
    /// Configure the Accessibility framework's own timeout on every concrete
    /// element instead, so an unresponsive target process is bounded at the
    /// IPC layer rather than by an ineffective async race.
    private static func applyMessagingTimeout(_ seconds: TimeInterval, to element: AXUIElement) {
        let bounded = Float(min(max(seconds, 0.05), 5.0))
        let status = AXUIElementSetMessagingTimeout(element, bounded)
        if status != .success {
            logger.debug("AX timeout setup failed: \(status.rawValue)")
        }
    }

    /// Refresh the per-message limit from the remaining per-process budget.
    /// One blocked AX request can consume the remainder, after which the PID is
    /// abandoned instead of issuing another series of 350 ms calls.
    private static func prepare(_ element: AXUIElement, for deadline: Date) -> Bool {
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else { return false }
        applyMessagingTimeout(remaining, to: element)
        return true
    }

    static func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let str = value as? String
        else { return nil }
        return str
    }

    static func boolAttribute(_ element: AXUIElement, _ attribute: CFString) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else {
            return false
        }
        if let b = value as? Bool { return b }
        if let num = value as? NSNumber { return num.boolValue }
        return false
    }

    static func pointAttribute(_ element: AXUIElement, _ attribute: CFString) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let axValue = value
        else { return nil }
        var point = CGPoint.zero
        let ax = unsafeDowncast(axValue, to: AXValue.self)
        if AXValueGetValue(ax, .cgPoint, &point) {
            return point
        }
        return nil
    }

    static func sizeAttribute(_ element: AXUIElement, _ attribute: CFString) -> CGSize? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let axValue = value
        else { return nil }
        var size = CGSize.zero
        let ax = unsafeDowncast(axValue, to: AXValue.self)
        if AXValueGetValue(ax, .cgSize, &size) {
            return size
        }
        return nil
    }
}
