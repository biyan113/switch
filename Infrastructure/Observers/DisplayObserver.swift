import AppKit
import Foundation

@MainActor
final class DisplayObserver {
    private var token: NSObjectProtocol?
    var onChange: (() -> Void)?

    func start() {
        stop()
        token = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onChange?()
            }
        }
    }

    func stop() {
        if let token {
            NotificationCenter.default.removeObserver(token)
            self.token = nil
        }
    }
}
