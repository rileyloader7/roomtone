import SwiftUI
import RoomtoneCore

@main
struct RoomtoneApp: App {
    @State private var store: RoomtoneStore
    @State private var keyboard: KeyboardControls
    @StateObject private var updates: SoftwareUpdates
    init() {
        let store = ApplicationRuntime.store
        #if DEBUG
        if store.isMock && ProcessInfo.processInfo.arguments.contains("--dark") { NSApplication.shared.appearance = NSAppearance(named: .darkAqua) }
        #endif
        _store = State(initialValue: store)
        _keyboard = State(initialValue: KeyboardControls(store: store))
        _updates = StateObject(wrappedValue: SoftwareUpdates(preview: store.isMock))
        store.start()
    }
    var body: some Scene {
        MenuBarExtra("Roomtone", systemImage: "speaker.wave.2.fill") {
            RoomtonePopover(store: store, keyboard: keyboard).environmentObject(updates)
        }
        .menuBarExtraStyle(.window)
        Settings {
            RoomtoneSettings(store: store, keyboard: keyboard).environmentObject(updates)
        }.windowResizability(.contentSize)
    }
}
