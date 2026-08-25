import Foundation

protocol WindowRepository: Sendable {
    func createSnapshot() async -> WindowSnapshot
}

protocol WindowActivator: Sendable {
    func activate(_ window: WindowItem) async throws
}

protocol ThumbnailProvider: Sendable {
    func thumbnail(for window: WindowItem) async -> Data?
}
