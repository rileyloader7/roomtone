import AppIntents
import RoomtoneCore

/// AudioPlaybackIntent routes the action to the host app and its single command gate.
struct WidgetPlaybackIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Roomtone Widget Playback"
    static let isDiscoverable = false
    static let openAppWhenRun = false
    @Parameter(title: "Room ID") var roomID: String
    @Parameter(title: "Command") var command: String
    init() {}
    init(roomID: String, command: String) { self.roomID = roomID; self.command = command }
    @MainActor func perform() async throws -> some IntentResult {
        #if !ROOMTONE_WIDGET_EXTENSION
        let store = ApplicationRuntime.store
        guard store.preferences.widgetEnabled, store.preferences.widgetControlsEnabled,
              !roomID.isEmpty, let action = PlaybackCommand(rawValue: command) else { return .result() }
        store.start()
        do {
            // An explicit command avoids reversing a newer playback state from a stale widget.
            try await store.execute(.command(action), roomID: roomID)
            await ApplicationRuntime.widgetPublisher.publish(force: true)
        } catch {
            await ApplicationRuntime.widgetPublisher.publish(force: true, error: error.localizedDescription)
        }
        #endif
        return .result()
    }
}
