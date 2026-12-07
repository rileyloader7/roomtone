import SwiftUI
import ImageIO

private actor ArtworkCache {
    static let shared = ArtworkCache()
    private let cache = NSCache<NSURL, NSData>()
    private let session: URLSession
    private var pending: [URL: Task<Data?, Never>] = [:]
    init() {
        cache.totalCostLimit = 24 * 1_024 * 1_024
        cache.countLimit = 100
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 8 * 1_024 * 1_024, diskCapacity: 40 * 1_024 * 1_024, diskPath: "RoomtoneArtwork")
        configuration.timeoutIntervalForRequest = 8
        session = URLSession(configuration: configuration)
    }
    func data(for url: URL) async -> Data? {
        if let data = cache.object(forKey: url as NSURL) { return data as Data }
        if let task = pending[url] { return await task.value }
        let task = Task<Data?, Never> { [session] in
            guard ["http", "https"].contains(url.scheme ?? ""),
                  let (data, response) = try? await session.data(from: url),
                  let response = response as? HTTPURLResponse, response.statusCode == 200,
                  data.count <= 6 * 1_024 * 1_024 else { return nil }
            return data
        }
        pending[url] = task
        let data = await task.value
        pending[url] = nil
        if let data { cache.setObject(data as NSData, forKey: url as NSURL, cost: data.count) }
        return data
    }
}

struct ArtworkView: View {
    let url: URL?
    let source: String
    @State private var artwork: NSImage?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(.quaternary)
            if let artwork { Image(nsImage: artwork).resizable().scaledToFill() }
            else {
                Image(systemName: source == "TV" ? "tv" : source == "Line-In" ? "cable.connector" : source == "Radio" ? "antenna.radiowaves.left.and.right" : "music.note")
                    .font(.system(size: 24, weight: .regular)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 58, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
        .task(id: url) {
            artwork = nil
            guard let url, let data = await ArtworkCache.shared.data(for: url), !Task.isCancelled,
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 174,
                    kCGImageSourceCreateThumbnailWithTransform: true
                  ] as CFDictionary) else { return }
            artwork = NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
        }
    }
}
