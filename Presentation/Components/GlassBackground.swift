import AppKit
import SwiftUI

/// 系统毛玻璃底（NSVisualEffectView），比 SwiftUI Material 更稳、更接近原生浮层。
struct GlassBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var emphasized: Bool = true

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = emphasized
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = emphasized
    }
}

/// 圆角玻璃卡片：接近 iOS 浮层 — 薄边、浅阴影、continuous 圆角。
struct GlassPanelBackground: View {
    var cornerRadius: CGFloat = 22

    @Environment(\.colorScheme) private var colorScheme

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    var body: some View {
        ZStack {
            // 系统毛玻璃（popover 更接近 iOS 卡片）
            GlassBackground(material: .popover, blendingMode: .behindWindow)
            // 极轻衬底，避免死白/死黑 flat 块
            shape.fill(
                colorScheme == .dark
                    ? Color.white.opacity(0.06)
                    : Color.white.opacity(0.42)
            )
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? 0.22 : 0.65),
                        Color.white.opacity(colorScheme == .dark ? 0.05 : 0.22),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.75
            )
        }
        // iOS 风：大而淡的环境阴影 + 极轻接触阴影（避免又黑又硬）
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 32, y: 14)
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.04), radius: 2, y: 1)
    }
}
