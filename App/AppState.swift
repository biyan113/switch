import AppKit
import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class AppState {
    var isSwitcherVisible = false
    var selectedWindowID: WindowIdentity?
    var windows: [WindowItem] = []
    var snapshotGeneratedAt: Date = .distantPast
    var permissionState = PermissionState()
    var settings = AppSettings()
    var isFloatingButtonVisible = true
    var isRefreshing = false
    var lastErrorMessage: String?
    var settingsRevision: Int = 0

    private let logger = Logger.ui

    var groupedWindows: [ApplicationGroup] {
        var order: [String] = []
        var buckets: [String: [WindowItem]] = [:]
        for window in windows {
            let key = window.bundleIdentifier ?? window.applicationName
            if buckets[key] == nil {
                order.append(key)
            }
            buckets[key, default: []].append(window)
        }
        return order.compactMap { key in
            guard let list = buckets[key], let first = list.first else { return nil }
            return ApplicationGroup(
                applicationName: first.applicationName,
                bundleIdentifier: first.bundleIdentifier,
                windows: list
            )
        }
    }

    func bumpSettingsRevision() {
        settingsRevision &+= 1
    }

    func ensureSelection() {
        if let selectedWindowID, windows.contains(where: { $0.id == selectedWindowID }) {
            return
        }
        selectedWindowID = windows.first(where: { !$0.isActive })?.id ?? windows.first?.id
    }

    func applySnapshot(_ snapshot: WindowSnapshot) {
        let oldKeys = windows.map(\.stableContentKey)
        let newKeys = snapshot.windows.map(\.stableContentKey)
        guard oldKeys != newKeys else {
            snapshotGeneratedAt = snapshot.generatedAt
            return
        }

        let selectedCGWindowID = selectedWindowID.flatMap { selectedID in
            windows.first(where: { $0.id == selectedID })?.cgWindowID
        }
        windows = snapshot.windows
        if let selectedCGWindowID,
           let replacement = windows.first(where: { $0.cgWindowID == selectedCGWindowID }) {
            selectedWindowID = replacement.id
        }
        snapshotGeneratedAt = snapshot.generatedAt
        ensureSelection()
        logger.debug("Applied snapshot: \(snapshot.windows.count) windows")
    }
}
