import AppKit
import Foundation

@MainActor
final class IconCache {
    static let shared = IconCache()

    private let cache = NSCache<NSString, NSImage>()
    private static let logicalIconSize = NSSize(width: 64, height: 64)
    private static let pixelDimension = 128

    private init() {
        cache.name = "Switch.IconCache"
        cache.countLimit = 128
        cache.totalCostLimit = 16 * 1_024 * 1_024
    }

    func icon(forBundleIdentifier bid: String?, applicationName: String, processID: pid_t) -> NSImage {
        let runningApp = processID > 0 ? NSRunningApplication(processIdentifier: processID) : nil
        let resolvedBundleIdentifier = bid ?? runningApp?.bundleIdentifier
        let normalizedName = applicationName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let key = NSString(string: resolvedBundleIdentifier ?? "name:\(normalizedName)")
        if let cached = cache.object(forKey: key) {
            return cached
        }

        var image: NSImage?
        if let resolvedBundleIdentifier,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: resolvedBundleIdentifier) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        }
        if image == nil {
            image = runningApp?.icon
        }
        if image == nil {
            let config = NSImage.SymbolConfiguration(pointSize: 28, weight: .regular)
            image = NSImage(systemSymbolName: "app", accessibilityDescription: applicationName)?
                .withSymbolConfiguration(config)
        }

        let result = normalizedIcon(image ?? NSImage(size: Self.logicalIconSize))
        let cost = Self.pixelDimension * Self.pixelDimension * 4
        cache.setObject(result, forKey: key, cost: cost)
        return result
    }

    func clear() {
        cache.removeAllObjects()
    }

    /// 把不同来源的图标画成同一块 64pt 画布：
    /// 去掉透明边距，再居中铺满，避免有的图标「缩在格子里」、有的顶满。
    private func normalizedIcon(_ source: NSImage) -> NSImage {
        let px = Self.pixelDimension
        let logical = Self.logicalIconSize
        guard let bitmap = makeBitmap(pixels: px, logical: logical) else {
            return fallbackImage(from: source)
        }

        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: bitmap) {
            NSGraphicsContext.current = context
            context.imageInterpolation = .high
            context.cgContext.clear(CGRect(origin: .zero, size: logical))
            drawSourceIgnoringAlignment(source, in: CGRect(origin: .zero, size: logical))
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        let content = opaqueBounds(in: bitmap) ?? CGRect(origin: .zero, size: logical)
        let inset = logical.width * 0.06
        let target = CGRect(
            x: inset,
            y: inset,
            width: logical.width - inset * 2,
            height: logical.height - inset * 2
        )

        guard let output = makeBitmap(pixels: px, logical: logical) else {
            return image(from: bitmap, logical: logical)
        }
        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: output) {
            NSGraphicsContext.current = context
            context.imageInterpolation = .high
            context.cgContext.clear(CGRect(origin: .zero, size: logical))
            bitmap.draw(in: target, from: content, operation: .copy, fraction: 1, respectFlipped: false, hints: nil)
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        return image(from: output, logical: logical)
    }

    private func drawSourceIgnoringAlignment(_ source: NSImage, in rect: CGRect) {
        let hintRect = NSRect(origin: .zero, size: NSSize(width: Self.pixelDimension, height: Self.pixelDimension))
        if let rep = source.bestRepresentation(for: hintRect, context: nil, hints: [
            .interpolation: NSNumber(value: NSImageInterpolation.high.rawValue),
        ]) {
            rep.draw(in: rect)
            return
        }
        let copy = source.copy() as? NSImage ?? NSImage(size: rect.size)
        copy.size = rect.size
        copy.alignmentRect = NSRect(origin: .zero, size: rect.size)
        copy.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func opaqueBounds(in bitmap: NSBitmapImageRep, alphaThreshold: UInt8 = 24) -> CGRect? {
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        guard width > 0, height > 0, let data = bitmap.bitmapData else { return nil }

        let spp = bitmap.samplesPerPixel
        let bpp = max(bitmap.bitsPerPixel / 8, 1)
        let rowBytes = bitmap.bytesPerRow
        let alphaOffset: Int
        if bitmap.hasAlpha {
            alphaOffset = (spp >= 4) ? spp - 1 : 0
        } else {
            return nil
        }

        var minX = width
        var minY = height
        var maxX = 0
        var maxY = 0

        for y in 0..<height {
            let row = data.advanced(by: y * rowBytes)
            for x in 0..<width {
                let alpha = row[x * bpp + alphaOffset]
                if alpha >= alphaThreshold {
                    if x < minX { minX = x }
                    if y < minY { minY = y }
                    if x > maxX { maxX = x }
                    if y > maxY { maxY = y }
                }
            }
        }

        guard maxX >= minX, maxY >= minY else { return nil }

        let scaleX = bitmap.size.width / CGFloat(width)
        let scaleY = bitmap.size.height / CGFloat(height)
        // bitmap 像素原点在左上，logical 绘制原点在左下
        let flippedMinY = CGFloat(height - 1 - maxY)
        let flippedMaxY = CGFloat(height - 1 - minY)
        return CGRect(
            x: CGFloat(minX) * scaleX,
            y: flippedMinY * scaleY,
            width: CGFloat(maxX - minX + 1) * scaleX,
            height: (flippedMaxY - flippedMinY + 1) * scaleY
        )
    }

    private func makeBitmap(pixels: Int, logical: NSSize) -> NSBitmapImageRep? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        bitmap.size = logical
        return bitmap
    }

    private func image(from bitmap: NSBitmapImageRep, logical: NSSize) -> NSImage {
        let result = NSImage(size: logical)
        result.addRepresentation(bitmap)
        result.isTemplate = false
        result.alignmentRect = NSRect(origin: .zero, size: logical)
        result.resizingMode = .stretch
        return result
    }

    private func fallbackImage(from source: NSImage) -> NSImage {
        let fallback = (source.copy() as? NSImage) ?? source
        fallback.size = Self.logicalIconSize
        fallback.alignmentRect = NSRect(origin: .zero, size: Self.logicalIconSize)
        fallback.isTemplate = false
        return fallback
    }
}
