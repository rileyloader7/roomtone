import AppIntents
import Foundation
import RoomtoneCore

/// In-process intents and the menu bar share one store and one command gate.
/// Entity queries below only read the local catalogue, never live speakers.
@MainActor enum ApplicationRuntime {
    static var isPreview: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--mock") || ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        #else
        false
        #endif
    }
    static var preferencesDefaults: UserDefaults {
        isPreview ? UserDefaults(suiteName: "io.github.rileyloader7.Roomtone.preview")! : .standard
    }
    static let store: RoomtoneStore = {
        #if DEBUG
        if isPreview { return RoomtoneStore(provider: MockSonosProvider(), defaults: preferencesDefaults, isMock: true) }
        #endif
        return RoomtoneStore()
    }()
    static func perform(_ request: RoomRequest, room: SonosRoomEntity?) async throws {
        guard store.preferences.allowsAutomation(request.category) else { throw ControlError.disabled }
        store.start()
        try await store.execute(request, roomID: room?.id, automation: true)
    }
}

struct SonosRoomEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Sonos Room")
    static let defaultQuery = SonosRoomQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}
struct SonosRoomQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [SonosRoomEntity] {
        catalogue().filter { identifiers.contains($0.id) }
    }
    @MainActor func suggestedEntities() async throws -> [SonosRoomEntity] { catalogue() }
    @MainActor func entities(matching string: String) async throws -> [SonosRoomEntity] {
        catalogue().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }
    @MainActor private func catalogue() -> [SonosRoomEntity] {
        PreferencesStorage.rooms(from: ApplicationRuntime.preferencesDefaults).map { SonosRoomEntity(id: $0.id, name: $0.name) }
    }
}

struct SavedGroupEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Saved Speaker Group")
    static let defaultQuery = SavedGroupQuery()
    let id: UUID
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}
struct SavedGroupQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [SavedGroupEntity] { catalogue().filter { identifiers.contains($0.id) } }
    @MainActor func suggestedEntities() async throws -> [SavedGroupEntity] { catalogue() }
    @MainActor func entities(matching string: String) async throws -> [SavedGroupEntity] {
        catalogue().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }
    @MainActor private func catalogue() -> [SavedGroupEntity] {
        PreferencesStorage.load(from: ApplicationRuntime.preferencesDefaults).groups.map { SavedGroupEntity(id: $0.id, name: $0.name) }
    }
}

enum PlaybackIntentAction: String, AppEnum {
    case play, pause, toggle, stop, next, previous
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Playback Action")
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .play: "Play", .pause: "Pause", .toggle: "Play / Pause", .stop: "Stop", .next: "Next Track", .previous: "Previous Track"
    ]
    var request: RoomRequest {
        switch self {
        case .play: .command(.play)
        case .pause: .command(.pause)
        case .toggle: .togglePlayback
        case .stop: .command(.stop)
        case .next: .command(.next)
        case .previous: .command(.previous)
        }
    }
}

struct ControlPlaybackIntent: AppIntent {
    static let title: LocalizedStringResource = "Control Sonos Playback"
    static let description = IntentDescription("Control an existing Sonos session. Leave Room empty to use Roomtone’s selected room. Enable Shortcuts & Siri in Roomtone Settings first.")
    static let openAppWhenRun = false
    @Parameter(title: "Action", default: .toggle) var action: PlaybackIntentAction
    @Parameter(title: "Room") var room: SonosRoomEntity?
    static var parameterSummary: some ParameterSummary { Summary("\(\.$action) in \(\.$room)") }
    init() {}
    init(action: PlaybackIntentAction) { self.action = action }
    @MainActor func perform() async throws -> some IntentResult {
        try await ApplicationRuntime.perform(action.request, room: room)
        return .result()
    }
}

struct SetGroupVolumeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Sonos Group Volume"
    static let description = IntentDescription("Set group volume from 0 to 100, preserving the relative room volumes. Leave Room empty to use the selected room.")
    static let openAppWhenRun = false
    @Parameter(title: "Volume", inclusiveRange: (0, 100)) var volume: Int
    @Parameter(title: "Room") var room: SonosRoomEntity?
    static var parameterSummary: some ParameterSummary { Summary("Set \(\.$room) group volume to \(\.$volume)") }
    @MainActor func perform() async throws -> some IntentResult {
        guard (0...100).contains(volume) else { throw ControlError.invalidVolume }
        try await ApplicationRuntime.perform(.volume(volume), room: room)
        return .result()
    }
}

struct SetGroupMuteIntent: AppIntent {
    static let title: LocalizedStringResource = "Mute Sonos Group"
    static let description = IntentDescription("Mute or unmute a Sonos group. Leave Room empty to use the selected room.")
    static let openAppWhenRun = false
    @Parameter(title: "Muted", default: true) var muted: Bool
    @Parameter(title: "Room") var room: SonosRoomEntity?
    static var parameterSummary: some ParameterSummary { Summary("Set mute for \(\.$room) to \(\.$muted)") }
    @MainActor func perform() async throws -> some IntentResult {
        try await ApplicationRuntime.perform(.mute(muted), room: room)
        return .result()
    }
}

struct ApplySavedGroupIntent: AppIntent {
    static let title: LocalizedStringResource = "Apply Saved Speaker Group"
    static let description = IntentDescription("Apply a group saved in Roomtone. The saved playback room supplies the session; saved volumes are restored only when that group’s option is enabled.")
    static let openAppWhenRun = false
    @Parameter(title: "Group") var group: SavedGroupEntity
    static var parameterSummary: some ParameterSummary { Summary("Apply \(\.$group)") }
    @MainActor func perform() async throws -> some IntentResult {
        let store = ApplicationRuntime.store
        guard store.preferences.allowsAutomation(.groups) else { throw ControlError.disabled }
        store.start()
        try await store.applyPreset(group.id, automation: true)
        return .result()
    }
}

struct SetSleepTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Sonos Sleep Timer"
    static let description = IntentDescription("Stop the group after 1 to 1439 minutes. The timer runs on Sonos, even when your Mac sleeps.")
    static let openAppWhenRun = false
    @Parameter(title: "Minutes", default: 30, inclusiveRange: (1, 1439)) var minutes: Int
    @Parameter(title: "Room") var room: SonosRoomEntity?
    static var parameterSummary: some ParameterSummary { Summary("Stop \(\.$room) after \(\.$minutes) minutes") }
    @MainActor func perform() async throws -> some IntentResult {
        guard (1...1439).contains(minutes) else { throw ControlError.invalidTimer }
        try await ApplicationRuntime.perform(.sleepTimer(minutes * 60), room: room)
        return .result()
    }
}

struct CancelSleepTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Cancel Sonos Sleep Timer"
    static let description = IntentDescription("Cancel the selected room’s group timer, or choose a specific room.")
    static let openAppWhenRun = false
    @Parameter(title: "Room") var room: SonosRoomEntity?
    static var parameterSummary: some ParameterSummary { Summary("Cancel the sleep timer for \(\.$room)") }
    @MainActor func perform() async throws -> some IntentResult {
        try await ApplicationRuntime.perform(.sleepTimer(nil), room: room)
        return .result()
    }
}

struct RoomtoneShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ControlPlaybackIntent(action: .toggle), phrases: ["Toggle playback with \(.applicationName)"], shortTitle: "Play / Pause", systemImageName: "playpause.fill")
        AppShortcut(intent: ControlPlaybackIntent(action: .pause), phrases: ["Pause speakers with \(.applicationName)"], shortTitle: "Pause Speakers", systemImageName: "pause.fill")
        AppShortcut(intent: ApplySavedGroupIntent(), phrases: ["Apply \(\.$group) with \(.applicationName)"], shortTitle: "Apply Speaker Group", systemImageName: "hifispeaker.2.fill")
        AppShortcut(intent: SetSleepTimerIntent(), phrases: ["Set a sleep timer with \(.applicationName)"], shortTitle: "Sleep Timer", systemImageName: "moon.zzz.fill")
    }
}
