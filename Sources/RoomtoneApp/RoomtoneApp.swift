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
        #if DEBUG
        if store.isMock, let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--export-previews"),
           ProcessInfo.processInfo.arguments.indices.contains(index + 1) {
            let directory = URL(fileURLWithPath: ProcessInfo.processInfo.arguments[index + 1])
            Task { @MainActor in
                do { try await PreviewExporter.export(to: directory); exit(0) }
                catch { print("Preview export failed: \(error)"); exit(1) }
            }
            return
        }
        #endif
        store.start()
        ApplicationRuntime.widgetPublisher.start()
    }
    var body: some Scene {
        MenuBarExtra("Roomtone", systemImage: "speaker.wave.2.fill", isInserted: .constant(!Self.exportingPreviews)) {
            RoomtonePopover(store: store, keyboard: keyboard).environmentObject(updates)
        }
        .menuBarExtraStyle(.window)
        Settings {
            RoomtoneSettings(store: store, keyboard: keyboard).environmentObject(updates)
        }.windowResizability(.contentSize)
    }
    private static var exportingPreviews: Bool {
        #if DEBUG
        ApplicationRuntime.isPreview && ProcessInfo.processInfo.arguments.contains("--export-previews")
        #else
        false
        #endif
    }
}
