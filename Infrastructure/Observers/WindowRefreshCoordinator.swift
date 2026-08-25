import Foundation

enum RefreshReason: String, Sendable {
    case manual
    case panelOpened
    case workspaceEvent
    case axEvent
    case timer
    case permissionChanged
    case displayChanged
    case ignoreListChanged
}

actor WindowRefreshCoordinator {
    private var pendingTask: Task<Void, Never>?
    private let perform: @Sendable (RefreshReason) async -> Void

    init(perform: @escaping @Sendable (RefreshReason) async -> Void) {
        self.perform = perform
    }

    /// 按原因使用不同防抖，避免角标/列表狂闪。
    func requestRefresh(reason: RefreshReason, debounceMs: UInt64? = nil) {
        let delay = debounceMs ?? Self.defaultDebounce(for: reason)
        pendingTask?.cancel()
        pendingTask = Task {
            if delay > 0 {
                try? await Task.sleep(for: .milliseconds(delay))
            }
            guard !Task.isCancelled else { return }
            await perform(reason)
        }
    }

    func cancel() {
        pendingTask?.cancel()
        pendingTask = nil
    }

    private static func defaultDebounce(for reason: RefreshReason) -> UInt64 {
        switch reason {
        case .manual, .panelOpened, .ignoreListChanged, .permissionChanged:
            return 40
        case .displayChanged:
            return 200
        case .workspaceEvent:
            return 600
        case .axEvent:
            return 900 // 窗口移动/改标题等合并
        case .timer:
            return 0
        }
    }
}
