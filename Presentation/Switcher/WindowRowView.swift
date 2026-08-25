import SwiftUI

struct WindowRowView: View {
    let window: WindowItem
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                AppIconView(
                    bundleIdentifier: window.bundleIdentifier,
                    applicationName: window.applicationName,
                    processID: window.processID,
                    size: 32
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(window.displayTitle)
                        .font(.body)
                        .lineLimit(1)
                        .foregroundStyle(window.isActive ? .secondary : .primary)
                    HStack(spacing: 6) {
                        if window.isMinimized {
                            Label("最小化", systemImage: "minus.rectangle")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .labelStyle(.titleAndIcon)
                        }
                        if window.isHidden {
                            Label("已隐藏", systemImage: "eye.slash")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .labelStyle(.titleAndIcon)
                        }
                        if window.isActive {
                            Text("当前")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(rowFill)
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("切换到 \(window.applicationName)：\(window.displayTitle)")
    }

    private var rowFill: Color {
        if isSelected || isHovering {
            return Color.primary.opacity(0.08)
        }
        return .clear
    }
}
