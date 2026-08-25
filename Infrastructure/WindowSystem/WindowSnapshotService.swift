import AppKit
import Foundation
import OSLog

actor WindowSnapshotService: WindowRepository {
    private struct SnapshotFlight {
        let id: UInt64
        let settingsRevision: UInt64
        let task: Task<WindowSnapshot, Never>
    }

    private static let logger = Logger(subsystem: "com.switch.app", category: "WindowScan")
    private var settings: AppSettings = .default
    private var settingsRevision: UInt64 = 0
    private var nextFlightID: UInt64 = 0
    private var inFlight: SnapshotFlight?

    func updateSettings(_ settings: AppSettings) {
        guard self.settings != settings else { return }
        self.settings = settings
        settingsRevision &+= 1
    }

    func createSnapshot() async -> WindowSnapshot {
        while true {
            let flight: SnapshotFlight
            if let current = inFlight {
                // All callers share one physical CG/AX scan. Actor reentrancy can
                // no longer start a second task while the first one is awaiting.
                flight = current
            } else {
                nextFlightID &+= 1
                let id = nextFlightID
                let revision = settingsRevision
                let capturedSettings = settings
                let task = Task.detached(priority: .userInitiated) {
                    await Self.buildSnapshot(settings: capturedSettings)
                }
                flight = SnapshotFlight(id: id, settingsRevision: revision, task: task)
                inFlight = flight
            }

            let snapshot = await flight.task.value
            if inFlight?.id == flight.id {
                inFlight = nil
            }

            // Settings may change while AX is in flight. Never return a result
            // produced with an older filter configuration; start exactly one
            // replacement scan and let all waiting callers join it.
            guard flight.settingsRevision == settingsRevision else { continue }
            return snapshot
        }
    }

    private static func buildSnapshot(settings: AppSettings) async -> WindowSnapshot {
        let start = Date()
        let selfPID = ProcessInfo.processInfo.processIdentifier

        // CG 列表在后台线程读取
        let cgWindows = await Task.detached(priority: .userInitiated) {
            CGWindowProvider.fetchWindows()
        }.value

        let runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular || $0.activationPolicy == .accessory }

        let appByPID: [pid_t: NSRunningApplication] = Dictionary(
            uniqueKeysWithValues: runningApps.map { ($0.processIdentifier, $0) }
        )

        // 按应用并行读取 AX（带超时保护的串行分组，避免某应用卡死）
        var axByPID: [pid_t: [AXWindowInfo]] = [:]
        let pids = Set(cgWindows.map(\.ownerPID)).union(Set(runningApps.map(\.processIdentifier)))

        let ignored = Set(settings.ignoredBundleIdentifiers.map { $0.lowercased() })
        // 第一层就排除不可交互的系统 XPC / Remote Service，避免无意义的 AX 扫描，
        // 也避免它们稍后以无 bundle ID 的普通应用混入主面板。
        let systemHelperPIDs: Set<pid_t> = settings.ignoreSystemHelperWindows
            ? Set(pids.filter { pid in
                let app = appByPID[pid]
                let ownerName = app?.localizedName
                    ?? cgWindows.first(where: { $0.ownerPID == pid })?.ownerName
                return WindowFilter.shouldIgnoreSystemHelper(
                    ownerName: ownerName,
                    bundleIdentifier: app?.bundleIdentifier
                )
            })
            : []

        await withTaskGroup(of: (pid_t, [AXWindowInfo]).self) { group in
            for pid in pids {
                if pid == selfPID { continue }
                if systemHelperPIDs.contains(pid) { continue }
                // 忽略列表中的应用：不扫 AX、不监听，直接跳过
                if let bid = appByPID[pid]?.bundleIdentifier?.lowercased(),
                   ignored.contains(bid) {
                    continue
                }
                group.addTask {
                    let windows = AXWindowProvider.fetchWindows(for: pid, timeoutHint: 0.35)
                    return (pid, windows)
                }
            }
            for await (pid, windows) in group {
                if !windows.isEmpty {
                    axByPID[pid] = windows
                }
            }
        }

        // 按 PID 合并
        var items: [WindowItem] = []
        let allPIDs = Set(cgWindows.map(\.ownerPID)).union(Set(axByPID.keys))

        for pid in allPIDs {
            if pid == selfPID { continue }
            if systemHelperPIDs.contains(pid) { continue }
            let app = appByPID[pid]
            let bid = app?.bundleIdentifier
            if let bid, ignored.contains(bid.lowercased()) {
                continue
            }
            let cgList = cgWindows.filter { $0.ownerPID == pid }
            let axList = axByPID[pid] ?? []
            let matches = WindowMatcher.merge(cgWindows: cgList, axWindows: axList)
            let appName = app?.localizedName
                ?? cgList.first?.ownerName
                ?? axList.first.map { _ in "App \(pid)" }
                ?? "Unknown"

            for match in matches {
                let title = match.ax?.title.isEmpty == false
                    ? (match.ax?.title ?? "")
                    : (match.cg?.title ?? "")
                let frame = match.ax?.frame ?? match.cg?.bounds ?? .zero
                let layer = match.cg?.layer ?? 0
                let alpha = match.cg?.alpha ?? 1

                guard WindowFilter.shouldInclude(
                    ownerPID: pid,
                    ownerName: appName,
                    bundleIdentifier: bid,
                    title: title,
                    layer: layer,
                    bounds: frame,
                    alpha: alpha,
                    settings: settings,
                    selfPID: selfPID
                ) else { continue }

                // 无 CG 的 AX 窗口（最小化）允许通过
                if match.cg == nil, match.ax == nil { continue }

                let normalized = SearchScorer.normalize(title)
                let signature = WindowFilter.frameSignature(frame)
                let identity = WindowIdentity(
                    bundleIdentifier: bid ?? "",
                    processID: pid,
                    normalizedTitle: normalized,
                    frameSignature: signature,
                    cgWindowID: match.cg?.windowID
                )

                let isActive = app?.isActive == true && (match.ax?.isMain == true || match.ax?.isFocused == true)
                let displayID = match.cg.map { CGWindowProvider.displayID(containing: $0.bounds) } ?? nil

                items.append(
                    WindowItem(
                        id: identity,
                        processID: pid,
                        bundleIdentifier: bid,
                        applicationName: appName,
                        title: title,
                        normalizedTitle: normalized,
                        frame: frame,
                        cgWindowID: match.cg?.windowID,
                        displayID: displayID ?? nil,
                        isOnScreen: match.cg?.isOnScreen ?? !(match.ax?.isMinimized ?? false),
                        isMinimized: match.ax?.isMinimized ?? false,
                        isHidden: app?.isHidden ?? false,
                        isActive: isActive,
                        lastSeenAt: Date(),
                        lastActivatedAt: nil,
                        matchConfidence: match.confidence
                    )
                )
            }

            // 若无 AX 权限，至少展示 CG 窗口
            if !AXWindowProvider.isTrusted(), axList.isEmpty {
                for cg in cgList {
                    guard WindowFilter.shouldInclude(
                        ownerPID: pid,
                        ownerName: appName,
                        bundleIdentifier: bid,
                        title: cg.title,
                        layer: cg.layer,
                        bounds: cg.bounds,
                        alpha: cg.alpha,
                        settings: settings,
                        selfPID: selfPID
                    ) else { continue }

                    let normalized = SearchScorer.normalize(cg.title)
                    let signature = WindowFilter.frameSignature(cg.bounds)
                    items.append(
                        WindowItem(
                            id: WindowIdentity(
                                bundleIdentifier: bid ?? "",
                                processID: pid,
                                normalizedTitle: normalized,
                                frameSignature: signature,
                                cgWindowID: cg.windowID
                            ),
                            processID: pid,
                            bundleIdentifier: bid,
                            applicationName: appName,
                            title: cg.title,
                            normalizedTitle: normalized,
                            frame: cg.bounds,
                            cgWindowID: cg.windowID,
                            displayID: CGWindowProvider.displayID(containing: cg.bounds),
                            isOnScreen: cg.isOnScreen,
                            isMinimized: false,
                            isHidden: app?.isHidden ?? false,
                            isActive: app?.isActive == true,
                            lastSeenAt: Date(),
                            lastActivatedAt: nil,
                            matchConfidence: .low
                        )
                    )
                }
            }
        }

        // 去重
        var seen = Set<WindowIdentity>()
        var unique: [WindowItem] = []
        for item in items {
            if seen.insert(item.id).inserted {
                unique.append(item)
            }
        }

        // 只保留已经打开的桌面窗口：在屏或最小化。
        // 隐藏的应用窗口不显示——隐藏 = 从列表消失（用户不需要在列表里找它）。
        // 无 AX 权限时无法区分「最小化」与其它离屏窗口（如其它 Space 的窗口），
        // 保留全部离屏窗口，否则最小化窗口会在 CG-only 降级路径下全部丢失。
        unique = unique.filter { item in
            item.isOnScreen || item.isMinimized || !AXWindowProvider.isTrusted()
        }

        let elapsed = Date().timeIntervalSince(start) * 1000
        Self.logger.info("Snapshot: \(unique.count) windows in \(Int(elapsed))ms (AX trusted: \(AXWindowProvider.isTrusted()))")

        return WindowSnapshot(generatedAt: Date(), windows: unique)
    }
}
