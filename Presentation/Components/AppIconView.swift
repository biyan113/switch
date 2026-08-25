import AppKit
import SwiftUI

/// 固定方格里的应用图标，所有列表项同一尺寸、同一圆角。
struct AppIconView: View {
    let bundleIdentifier: String?
    let applicationName: String
    let processID: pid_t
    var size: CGFloat = 32

    private var cornerRadius: CGFloat { size * 0.22 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Image(nsImage: IconCache.shared.icon(
            forBundleIdentifier: bundleIdentifier,
            applicationName: applicationName,
            processID: processID
        ))
        .resizable()
        .interpolation(.high)
        .scaledToFill()
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
        .frame(width: size, height: size)
        .fixedSize()
        .accessibilityHidden(true)
    }
}
