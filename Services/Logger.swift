import OSLog

extension Logger {
    static let windowScan = Logger(subsystem: "com.switch.app", category: "WindowScan")
    static let activation = Logger(subsystem: "com.switch.app", category: "Activation")
    static let permission = Logger(subsystem: "com.switch.app", category: "Permission")
    static let ui = Logger(subsystem: "com.switch.app", category: "UI")
    static let hotkey = Logger(subsystem: "com.switch.app", category: "Hotkey")
}
