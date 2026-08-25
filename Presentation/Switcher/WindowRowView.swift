import SwiftUI

struct WindowRowView: View {
    let window: WindowItem
    let isSelected: Bool
    let onSelect: () -> Void

    @Environment(AppState.self) private var state
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 4) {
            selectButton
            controlButtons
        }
        .padding(.trailing, 8)
        .padding(.vertical, 2)
    }

    // MARK: - 选择主体

    private var selectButton: some View {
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
                    statusBadges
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

    private var statusBadges: some View {
        HStack(spacing: 6) {
            if window.isMinimized {
                Image(systemName: "minus.rectangle")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("已最小化")
            }
            if window.isHidden {
                Image(systemName: "eye.slash")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("已隐藏")
            }
            if window.isActive {
                Text("当前")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var rowFill: Color {
        if isSelected || isHovering {
            return Color.primary.opacity(0.08)
        }
        return .clear
    }

    // MARK: - 操作按钮(关闭 / 最小化 / 隐藏)

    @ViewBuilder
    private var controlButtons: some View {
        let settings = state.settings
        let axGranted = state.permissionState.accessibility == .granted
        HStack(spacing: 2) {
            if settings.showHideButton {
                controlButton("eye.slash", help: "从列表隐藏 \(window.applicationName)（可在设置中恢复）") {
                    AppDelegate.sharedLifecycle?.ignoreWindowApp(window)
                }
            }
            if settings.showMinimizeButton {
                // 显示/隐藏切换：正常→隐藏(最小化)，已最小化→显示(还原)
                if window.isMinimized {
                    controlButton("arrow.up.to.line", help: "显示窗口") {
                        AppDelegate.sharedLifecycle?.restoreWindow(window)
                    }
                    .disabled(!axGranted)
                } else {
                    controlButton("minus.rectangle", help: "隐藏窗口") {
                        AppDelegate.sharedLifecycle?.minimizeWindow(window)
                    }
                    .disabled(!axGranted)
                }
            }
            if settings.showCloseButton {
                controlButton("xmark", help: "关闭窗口") {
                    AppDelegate.sharedLifecycle?.closeWindow(window)
                }
                .disabled(!axGranted)
            }
        }
    }

    private func controlButton(
        _ symbol: String,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(.quaternary, in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
