#if DEBUG
import Foundation
import RoomtoneCore

/// Development only. Release builds cannot select or instantiate this provider.
actor MockSonosProvider: SonosProvider {
    static let rooms: [Speaker] = [
        Speaker(id: "living", name: "Living Room", model: "Sonos Beam", baseURL: URL(string: "http://192.0.2.10:1400")!, groupID: "living:1", coordinatorID: "living", householdID: "preview"),
        Speaker(id: "kitchen", name: "Kitchen", model: "Sonos Era 100", baseURL: URL(string: "http://192.0.2.11:1400")!, groupID: "living:1", coordinatorID: "living", householdID: "preview"),
        Speaker(id: "bedroom", name: "Bedroom", model: "Sonos One", baseURL: URL(string: "http://192.0.2.12:1400")!, groupID: "bedroom:1", coordinatorID: "bedroom", householdID: "preview")
    ]
    static let initialPlayback = Playback(track: Track(title: "Evening Light", artist: "The Quiet Hours", album: "Somewhere Close", source: "Spotify", artworkURL: URL(string: "roomtone-preview://artwork")), state: "PLAYING", actions: [.pause, .previous, .next], volume: 32)
    private var household = Household(speakers: rooms)
    private var state = initialPlayback
    private var volumes = ["living": 36, "kitchen": 28, "bedroom": 20]
    private var settings = AudioSettings(values: [.bass: 2, .treble: 0, .loudness: 1, .nightSound: 0, .speechEnhancement: 1])
    private var timerDeadline: Date?
    func sleepTimer(for coordinator: Speaker) async throws -> SleepTimerState {
        guard let timerDeadline else { return .inactive }
        let seconds = max(0, Int(timerDeadline.timeIntervalSinceNow))
        return seconds == 0 ? .inactive : .active(seconds: seconds)
    }
    func setSleepTimer(seconds: Int?, on coordinator: Speaker) async throws {
        timerDeadline = seconds.map { Date().addingTimeInterval(Double($0)) }
    }
    func discover(manualHosts: [String]) async throws -> Household { household }
    func refreshTopology(from household: Household) async throws -> Household { self.household }
    func playback(for coordinator: Speaker) async throws -> Playback { state }
    func command(_ command: PlaybackCommand, on coordinator: Speaker) async throws {
        switch command {
        case .play: state.state = "PLAYING"; state.actions = [.pause, .previous, .next]
        case .pause, .stop: state.state = "PAUSED_PLAYBACK"; state.actions = [.play, .previous, .next]
        case .next: state.track.title = "Hours"
        case .previous: state.track.title = "A Walk"
        }
    }
    func snapshotGroupVolume(on coordinator: Speaker) async throws {}
    func setGroupVolume(_ volume: Int, on coordinator: Speaker) async throws { state.volume = volume }
    func setGroupMute(_ muted: Bool, on coordinator: Speaker) async throws { state.muted = muted }
    func volume(for room: Speaker) async throws -> Int { volumes[room.id] ?? 0 }
    func setVolume(_ volume: Int, on room: Speaker) async throws { volumes[room.id] = volume }
    func audioSettings(for room: Speaker) async throws -> AudioSettings {
        if room.id == "living" { return settings }
        return AudioSettings(values: settings.values.filter { [.bass, .treble, .loudness].contains($0.key) })
    }
    func setAudio(_ setting: AudioSetting, value: Int, settings: AudioSettings, on room: Speaker) async throws { self.settings.values[setting] = value }
    func regroup(household: Household, anchor: Speaker, memberIDs: Set<String>) async throws {
        let coordinator = memberIDs.contains(anchor.coordinatorID) ? anchor.coordinatorID : memberIDs.sorted().first!
        for index in self.household.speakers.indices {
            let id = self.household.speakers[index].id
            self.household.speakers[index].coordinatorID = memberIDs.contains(id) ? coordinator : id
            self.household.speakers[index].groupID = "\(self.household.speakers[index].coordinatorID):1"
        }
    }
}

extension RoomtoneStore {
    static func preview() -> RoomtoneStore {
        let store = RoomtoneStore(provider: MockSonosProvider(), defaults: UserDefaults(suiteName: "io.github.rileyloader7.Roomtone.preview")!, isMock: true)
        store.household = Household(speakers: MockSonosProvider.rooms)
        store.selectedID = "living"; store.playback = MockSonosProvider.initialPlayback; store.isConnected = true
        return store
    }
}
#endif
