import AppKit
import CoreGraphics
import Foundation
import OSLog

struct CGWindowInfo: Sendable {
    let windowID: CGWindowID
    let ownerPID: pid_t
    let ownerName: String
    let title: String
    let bounds: CGRect
    let layer: Int
    let alpha: CGFloat
    let isOnScreen: Bool
    let memoryUsage: Int
}

enum CGWindowProvider {
    private static let logger = Logger(subsystem: "com.switch.app", category: "CGWindow")

    static func fetchWindows(options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]) -> [CGWindowInfo] {
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            logger.error("CGWindowListCopyWindowInfo returned nil")
            return []
        }

        // 同时包含离屏 / 最小化窗口（去掉 optionOnScreenOnly）
        let offlineList = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        var seen = Set<CGWindowID>()
        var result: [CGWindowInfo] = []

        for dict in infoList + offlineList {
            guard let windowID = dict[kCGWindowNumber as String] as? CGWindowID else { continue }
            if seen.contains(windowID) { continue }
            seen.insert(windowID)

            let ownerPID = dict[kCGWindowOwnerPID as String] as? pid_t ?? 0
            let ownerName = dict[kCGWindowOwnerName as String] as? String ?? ""
            let title = dict[kCGWindowName as String] as? String ?? ""
            let layer = dict[kCGWindowLayer as String] as? Int ?? 0
            let alpha = dict[kCGWindowAlpha as String] as? CGFloat ?? 1
            let isOnScreen = dict[kCGWindowIsOnscreen as String] as? Bool ?? false
            let memoryUsage = dict[kCGWindowMemoryUsage as String] as? Int ?? 0

            var bounds = CGRect.zero
            if let boundsDict = dict[kCGWindowBounds as String] as? [String: CGFloat] {
                bounds = CGRect(
                    x: boundsDict["X"] ?? 0,
                    y: boundsDict["Y"] ?? 0,
                    width: boundsDict["Width"] ?? 0,
                    height: boundsDict["Height"] ?? 0
                )
            } else if let boundsDict = dict[kCGWindowBounds as String] as? NSDictionary {
                let b = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) ?? .zero
                bounds = b
            }

            result.append(
                CGWindowInfo(
                    windowID: windowID,
                    ownerPID: ownerPID,
                    ownerName: ownerName,
                    title: title,
                    bounds: bounds,
                    layer: layer,
                    alpha: alpha,
                    isOnScreen: isOnScreen,
                    memoryUsage: memoryUsage
                )
            )
        }

        return result
    }

    static func displayID(containing frame: CGRect) -> CGDirectDisplayID? {
        // CG 坐标原点在左上，NSScreen 在左下，这里用 frame 中心点匹配最接近的屏幕
        let center = CGPoint(x: frame.midX, y: frame.midY)
        var best: (CGDirectDisplayID, CGFloat)?

        for screen in NSScreen.screens {
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            let displayID = CGDirectDisplayID(num.uint32Value)
            let screenFrame = CGDisplayBounds(displayID)
            if screenFrame.contains(center) {
                return displayID
            }
            let dx = max(screenFrame.minX - center.x, 0, center.x - screenFrame.maxX)
            let dy = max(screenFrame.minY - center.y, 0, center.y - screenFrame.maxY)
            let dist = dx * dx + dy * dy
            if best == nil || dist < best!.1 {
                best = (displayID, dist)
            }
        }
        return best?.0
    }
}
