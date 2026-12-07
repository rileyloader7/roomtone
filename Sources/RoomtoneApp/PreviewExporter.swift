#if DEBUG
import AppKit
import SwiftUI
import RoomtoneCore

/// Offscreen documentation captures. Uses only a mock provider and never starts discovery.
@MainActor enum PreviewExporter {
    static func export(to directory: URL) async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let defaults = UserDefaults(suiteName: "io.github.rileyloader7.Roomtone.screenshots")!
        defaults.removePersistentDomain(forName: "io.github.rileyloader7.Roomtone.screenshots")
        defer { defaults.removePersistentDomain(forName: "io.github.rileyloader7.Roomtone.screenshots") }
        let provider = MockSonosProvider()
        let store = RoomtoneStore(provider: provider, defaults: defaults, isMock: true)
        await store.rediscover()
        store.selectedID = "living"
        await store.refresh()
        let keyboard = KeyboardControls(store: store)
        let updates = SoftwareUpdates(preview: true)
        for (name, page, large, dark) in [
            ("compact", RoomtonePopover.Page.main, false, true),
            ("large-artwork", .main, true, true),
            ("sleep-timer", .timer, false, true),
            ("group-volume", .group, false, true)
        ] {
            store.preferences.largeArtwork = large
            if page == .timer {
                try await provider.setSleepTimer(seconds: 1800, on: MockSonosProvider.rooms[0])
                await store.loadSleepTimer()
            }
            NSApplication.shared.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = RoomtonePopover(store: store, keyboard: keyboard, initialPage: page)
                .environmentObject(updates).environment(\.colorScheme, dark ? .dark : .light)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 344, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            window.appearance = NSApplication.shared.appearance
            // Give SwiftUI layout, geometry preferences and mock-only tasks time to settle.
            for _ in 0..<8 {
                host.setFrameSize(host.fittingSize)
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(80))
            }
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
            try png.write(to: directory.appendingPathComponent(name + ".png"))
            window.contentView = nil
        }
        print("Exported four native SwiftUI previews using simulated speakers only.")
    }
}

enum PreviewArtwork {
    static var image: NSImage {
        NSImage(size: NSSize(width: 640, height: 640), flipped: false) { rect in
            NSColor(calibratedRed: 0.09, green: 0.21, blue: 0.26, alpha: 1).setFill()
            NSBezierPath(rect: rect).fill()
            NSColor(calibratedRed: 0.86, green: 0.75, blue: 0.52, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 110, y: 180, width: 420, height: 420)).fill()
            NSColor(calibratedRed: 0.27, green: 0.49, blue: 0.48, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: -180, y: -350, width: 1000, height: 700)).fill()
            NSColor(calibratedRed: 0.16, green: 0.34, blue: 0.37, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: -250, y: -440, width: 900, height: 720)).fill()
            return true
        }
    }
}
#endif
