import SwiftUI

/// 可自由拖动的圆点浮标。点击与拖动由 AppKit 命中层处理。
struct FloatingButtonView: View {
    let diameter: CGFloat
    let opacity: Double
    let windowCount: Int
    let isSwitcherVisible: Bool
    let isHovering: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var badgeText: String {
        windowCount > 99 ? "99+" : "\(windowCount)"
    }

    private var fill: Color {
        if isSwitcherVisible {
            return Color.accentColor
        }
        return colorScheme == .dark ? Color(white: 0.28) : Color(white: 0.18)
    }

    private var stroke: Color {
        Color.white.opacity(colorScheme == .dark ? 0.22 : 0.35)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(fill.opacity(opacity))
                .overlay {
                    Circle().strokeBorder(stroke, lineWidth: 1)
                }

            VStack(spacing: 1) {
                Image(systemName: "macwindow")
                    .font(.system(size: diameter * 0.28, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                if windowCount > 0 {
                    Text(badgeText)
                        .font(.system(size: max(9, diameter * 0.18), weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.86))
                        .monospacedDigit()
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .scaleEffect(isHovering ? 1.04 : 1.0)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
        .allowsHitTesting(false)
    }
}
