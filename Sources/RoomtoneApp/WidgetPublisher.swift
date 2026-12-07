import AppKit
import ImageIO
import Observation
import RoomtoneCore
import WidgetKit

@MainActor final class WidgetPublisher {
    private weak var store: RoomtoneStore?
    private var started = false
    private var lastReload = Date.distantPast
    private var lastSnapshot: WidgetSnapshot?
    private var artworkURL: URL?
    private var artwork: Data?
    private var revision = 0
    private var pendingReload: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    init(store: RoomtoneStore) { self.store = store }
    func start() {
        guard !started, store?.isMock == false else { return }
        started = true
        observe()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                await self?.publish()
            }
        }
    }
    private func observe() {
        withObservationTracking {
            guard let store else { return }
            _ = store.preferences; _ = store.playback; _ = store.selectedID
            _ = store.household; _ = store.isConnected
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        Task { await publish() }
    }
    func publish(force: Bool = false, error: String? = nil) async {
        guard let store, !store.isMock, WidgetStorage.url != nil else { return }
        revision += 1
        let currentRevision = revision
        var value = WidgetSnapshot()
        if store.preferences.widgetEnabled {
            value.enabled = true
            value.controlsEnabled = store.preferences.widgetControlsEnabled
            value.roomID = store.selectedID ?? ""
            value.roomName = store.selectedRoom?.name ?? "Choose a room"
            value.memberCount = store.currentMembers.count
            value.title = store.playback.track.title
            value.artist = store.playback.track.artist
            value.source = store.playback.track.source
            value.playing = store.playback.isPlaying
            value.primaryAction = store.playback.primaryCommand.rawValue
            value.actions = Set(store.playback.actions.map(\.rawValue))
            value.volume = store.playback.volume
            value.connected = store.isConnected
            value.updatedAt = Date()
            value.error = error
            let url = store.playback.track.artworkURL
            if artworkURL != url || artwork == nil {
                artworkURL = url; artwork = nil
                if let url, let data = await ArtworkCache.shared.data(for: url),
                   let source = CGImageSourceCreateWithData(data as CFData, nil),
                   let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 256,
                    kCGImageSourceCreateThumbnailWithTransform: true
                   ] as CFDictionary) {
                    guard currentRevision == revision else { return }
                    let encoded = NSBitmapImageRep(cgImage: thumbnail).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
                    if let encoded, encoded.count <= 200_000 { artwork = encoded }
                }
            }
            guard currentRevision == revision else { return }
            value.artwork = artwork
        } else { artworkURL = nil; artwork = nil }
        // Keep the cache fresh without spending a WidgetKit reload on every poll.
        var comparable = value
        comparable.updatedAt = lastSnapshot?.updatedAt ?? value.updatedAt
        let changed = comparable != lastSnapshot
        do { try WidgetStorage.write(value) } catch { return }
        lastSnapshot = value
        if force || changed || Date().timeIntervalSince(lastReload) > 240 { reload(force: force || !value.enabled) }
    }
    private func reload(force: Bool) {
        let delay = max(0, 30 - Date().timeIntervalSince(lastReload))
        if force || delay == 0 {
            pendingReload?.cancel(); pendingReload = nil
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetStorage.kind)
            lastReload = Date()
        } else if pendingReload == nil {
            pendingReload = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                self?.pendingReload = nil
                self?.reload(force: true)
            }
        }
    }
}
