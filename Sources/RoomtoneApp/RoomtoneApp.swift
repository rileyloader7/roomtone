import SwiftUI
import RoomtoneCore

@main
struct RoomtoneApp: App {
    @State private var store: RoomtoneStore
    @StateObject private var updates: SoftwareUpdates
    init() {
        let store: RoomtoneStore
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--mock") || ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            store = RoomtoneStore(provider: MockSonosProvider(), defaults: UserDefaults(suiteName: "io.github.rileyloader7.Roomtone.preview")!, isMock: true)
            if ProcessInfo.processInfo.arguments.contains("--dark") { NSApplication.shared.appearance = NSAppearance(named: .darkAqua) }
        } else { store = RoomtoneStore() }
        #else
        store = RoomtoneStore()
        #endif
        _store = State(initialValue: store)
        _updates = StateObject(wrappedValue: SoftwareUpdates(preview: store.isMock))
        store.start()
    }
    var body: some Scene {
        MenuBarExtra("Roomtone", systemImage: "speaker.wave.2.fill") {
            RoomtonePopover(store: store).environmentObject(updates)
        }
        .menuBarExtraStyle(.window)
    }
}
