import Foundation

/// A small local snapshot; never contains addresses, credentials or a music library.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public var enabled = false
    public var controlsEnabled = false
    public var roomID = ""
    public var roomName = "Roomtone"
    public var memberCount = 0
    public var title = "Nothing playing"
    public var artist = ""
    public var source = ""
    public var playing = false
    public var primaryAction = "Play"
    public var actions: Set<String> = []
    public var volume = 0
    public var connected = false
    public var updatedAt = Date.distantPast
    public var artwork: Data?
    public var error: String?
    public init() {}
    public func isFresh(at date: Date) -> Bool {
        date.timeIntervalSince(updatedAt) >= -60 && date.timeIntervalSince(updatedAt) < 300
    }
    public func canControl(_ action: String, at date: Date) -> Bool {
        enabled && controlsEnabled && connected && !roomID.isEmpty && isFresh(at: date) && actions.contains(action)
    }
    public static func decode(_ data: Data) -> Self? {
        guard data.count <= 512_000, let value = try? JSONDecoder().decode(Self.self, from: data),
              (0...100).contains(value.volume), (value.artwork?.count ?? 0) <= 200_000 else { return nil }
        return value
    }
}
