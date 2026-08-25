import ApplicationServices
import AppKit
import Foundation
import OSLog

/// 监听运行中应用的 AX 窗口事件（低频、可忽略列表）。
@MainActor
final class AccessibilityObserver {
    private let logger = Logger(subsystem: "com.switch.app", category: "AXObserver")
    private var observers: [pid_t: AXObserver] = [:]
    private var boxes: [pid_t: CallbackBox] = [:]
    private var isRunning = false
    /// 忽略的 Bundle ID，这些应用不建立监听
    private var ignoredBundleIDs: Set<String> = []

    var onChange: (() -> Void)?

    /// 只关心「有没有新窗口 / 关了 / 最小化」，不监听移动缩放（太吵）
    private let watchedNotifications: [String] = [
        kAXWindowCreatedNotification,
        kAXUIElementDestroyedNotification,
        kAXWindowMiniaturizedNotification,
        kAXWindowDeminiaturizedNotification,
        kAXFocusedWindowChangedNotification
        // 故意不听 kAXMovedNotification / kAXResizedNotification / kAXTitleChangedNotification
        // 标题变化在打开面板时再扫即可，避免角标狂跳
    ]

    func start() {
        guard !isRunning else { return }
        isRunning = true
        rebuildObservers()
    }

    func stop() {
        isRunning = false
        removeAllObservers()
    }

    func updateIgnoredBundleIDs(_ ids: [String]) {
        let next = Set(ids.map { $0.lowercased() })
        guard next != ignoredBundleIDs else { return }
        ignoredBundleIDs = next
        if isRunning {
            rebuildObservers()
        }
    }

    func rebuildObservers() {
        guard isRunning, AXIsProcessTrusted() else {
            removeAllObservers()
            return
        }

        let selfPID = ProcessInfo.processInfo.processIdentifier
        let running = NSWorkspace.shared.runningApplications.filter { app in
            guard app.processIdentifier != selfPID else { return false }
            guard app.activationPolicy == .regular || app.activationPolicy == .accessory else {
                return false
            }
            if let bid = app.bundleIdentifier?.lowercased(), ignoredBundleIDs.contains(bid) {
                return false
            }
            return true
        }
        let pids = Set(running.map(\.processIdentifier))

        for pid in observers.keys where !pids.contains(pid) {
            removeObserver(for: pid)
        }

        for app in running where observers[app.processIdentifier] == nil {
            addObserver(for: app.processIdentifier)
        }
    }

    private func addObserver(for pid: pid_t) {
        let box = CallbackBox(owner: self)
        boxes[pid] = box

        var observer: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(refcon).takeUnretainedValue()
            DispatchQueue.main.async {
                box.owner?.handleAXEvent()
            }
        }

        let result = AXObserverCreate(pid, callback, &observer)
        guard result == .success, let observer else {
            logger.debug("AXObserverCreate failed for pid \(pid): \(result.rawValue)")
            boxes.removeValue(forKey: pid)
            return
        }

        let appElement = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(box).toOpaque()

        for name in watchedNotifications {
            AXObserverAddNotification(observer, appElement, name as CFString, refcon)
        }

        let source = AXObserverGetRunLoopSource(observer)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        observers[pid] = observer
    }

    fileprivate func handleAXEvent() {
        onChange?()
    }

    private func removeObserver(for pid: pid_t) {
        if let observer = observers[pid] {
            let appElement = AXUIElementCreateApplication(pid)
            for name in watchedNotifications {
                AXObserverRemoveNotification(observer, appElement, name as CFString)
            }
            let source = AXObserverGetRunLoopSource(observer)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
            observers.removeValue(forKey: pid)
        }
        boxes.removeValue(forKey: pid)
    }

    private func removeAllObservers() {
        for pid in Array(observers.keys) {
            removeObserver(for: pid)
        }
    }
}

private final class CallbackBox: @unchecked Sendable {
    weak var owner: AccessibilityObserver?
    init(owner: AccessibilityObserver) {
        self.owner = owner
    }
}
