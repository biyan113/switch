import SwiftUI

struct SwitcherView: View {
    let onSelect: (WindowItem) -> Void
    let onClose: () -> Void

    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().opacity(0.35)
            if state.windows.isEmpty {
                emptyState
            } else {
                windowList
            }
            if state.permissionState.accessibility != .granted {
                permissionBanner
            }
        }
        .frame(width: 360, height: 480)
        .background { GlassPanelBackground(cornerRadius: 18) }
        .padding(2)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.on.rectangle")
                .foregroundStyle(.secondary)
            Text("已打开窗口")
                .font(.headline)
            Text("\(state.windows.count)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
            Spacer()
            if state.isRefreshing {
                ProgressView().controlSize(.small)
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(.quaternary, in: Circle())
            }
            .buttonStyle(.plain)
            .help("关闭")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "macwindow")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(.tertiary)
            Text("没有已打开的桌面窗口")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var windowList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(state.groupedWindows) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            AppIconView(
                                bundleIdentifier: group.bundleIdentifier,
                                applicationName: group.applicationName,
                                processID: group.windows.first?.processID ?? 0,
                                size: 20
                            )
                            Text(group.applicationName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(group.windowCount)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 6)

                        ForEach(group.windows) { window in
                            WindowRowView(
                                window: window,
                                isSelected: state.selectedWindowID == window.id,
                                onSelect: { onSelect(window) }
                            )
                        }
                    }
                }
            }
            .padding(12)
        }
    }

    private var permissionBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text("需要辅助功能权限才能可靠切换窗口")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("授权") {
                AppDelegate.sharedLifecycle?.openAccessibilitySettings()
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(.yellow.opacity(0.12))
    }
}
