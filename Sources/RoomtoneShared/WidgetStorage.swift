import Foundation
import RoomtoneCore

enum WidgetStorage {
    static let kind = "RoomtoneNowPlaying"
    static var url: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "RoomtoneAppGroup") as? String,
              let prefix = group.split(separator: ".").first, prefix.count == 10,
              !group.contains("$("),
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return container.appendingPathComponent("now-playing.json")
    }
    static func read() -> WidgetSnapshot {
        guard let url, let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= 512_000, let data = try? Data(contentsOf: url),
              let value = WidgetSnapshot.decode(data) else { return WidgetSnapshot() }
        return value
    }
    static func write(_ value: WidgetSnapshot) throws {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
