import AppKit
import SwiftUI

/// 可自由拖动的圆点浮标。点击打开窗口列表。
struct FloatingButtonView: View {
    let diameter: CGFloat
    let opacity: Double
    let windowCount: Int
    let isSwitcherVisible: Bool
    let onTap: () -> Void
    let onDragChanged: (CGSize) -> Void
    let onDragEnded: (CGSize) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false
    @State private var isPressed = false
    @State private var isDragging = false
    @State private var dragTranslation: CGSize = .zero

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
        .scaleEffect(isDragging ? 1.0 : (isPressed ? 0.94 : (isHovering ? 1.04 : 1.0)))
        .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isPressed)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .animation(nil, value: isDragging)
        .contentShape(Circle())
        .help("点击显示已打开窗口 · 拖动可任意放置")
        .onHover { isHovering = $0 }
        .gesture(drag)
        .simultaneousGesture(
            TapGesture().onEnded {
                if hypot(dragTranslation.width, dragTranslation.height) < 6 {
                    onTap()
                }
            }
        )
        .contextMenu {
            Button("显示全部窗口") { onTap() }
            Button("隐藏圆点") {
                AppDelegate.sharedLifecycle?.toggleFloatingButton()
            }
            Divider()
            Button("打开辅助功能设置…") {
                AppDelegate.sharedLifecycle?.openAccessibilitySettings()
            }
            Button("设置…") {
                AppDelegate.sharedLifecycle?.openSettings()
            }
            Button("退出 Switch") {
                NSApp.terminate(nil)
            }
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                isDragging = true
                isPressed = false
                dragTranslation = value.translation
                onDragChanged(value.translation)
            }
            .onEnded { value in
                isDragging = false
                isPressed = false
                onDragEnded(value.translation)
                dragTranslation = .zero
            }
    }
}
