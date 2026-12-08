#if DEBUG
import Foundation

/// Development only. Release builds cannot select or instantiate this provider.
public actor MockSonosProvider: SonosProvider {
    public static let rooms: [Speaker] = [
        Speaker(id: "living", name: "Living Room", model: "Sonos Beam", baseURL: URL(string: "http://192.0.2.10:1400")!, groupID: "living:1", coordinatorID: "living", householdID: "preview"),
        Speaker(id: "kitchen", name: "Kitchen", model: "Sonos Era 100", baseURL: URL(string: "http://192.0.2.11:1400")!, groupID: "living:1", coordinatorID: "living", householdID: "preview"),
        Speaker(id: "bedroom", name: "Bedroom", model: "Sonos One", baseURL: URL(string: "http://192.0.2.12:1400")!, groupID: "bedroom:1", coordinatorID: "bedroom", householdID: "preview")
    ]
    public static let initialPlayback = Playback(track: Track(title: "Evening Light", artist: "The Quiet Hours", album: "Somewhere Close", source: "Spotify", artworkURL: URL(string: "roomtone-preview://artwork")), state: "PLAYING", actions: [.pause, .previous, .next], volume: 32)
    private var household = Household(speakers: rooms)
    private var state = initialPlayback
    private var volumes = ["living": 36, "kitchen": 28, "bedroom": 20]
    private var settings = AudioSettings(values: [.bass: 2, .treble: 0, .loudness: 1, .nightSound: 0, .speechEnhancement: 1])
    private var timerDeadline: Date?
    private var snapshots: [String: [String: Int]] = [:]
    public enum VolumeEvent: Sendable, Equatable {
        case snapshot([String: Int])
        case volume(Int)
    }
    public private(set) var volumeEvents: [VolumeEvent] = []
    public init(volumes: [String: Int] = ["living": 36, "kitchen": 28, "bedroom": 20]) {
        self.volumes = volumes.mapValues { min(100, max(0, $0)) }
    }
    private func groupLevels(for coordinator: Speaker) -> [String: Int] {
        let members = Set(household.members(of: coordinator).map(\.id))
        return volumes.filter { members.contains($0.key) }
    }
    private func average(_ levels: [String: Int]) -> Double {
        levels.isEmpty ? 0 : Double(levels.values.reduce(0, +)) / Double(levels.count)
    }
    public func sleepTimer(for coordinator: Speaker) async throws -> SleepTimerState {
        guard let timerDeadline else { return .inactive }
        let seconds = max(0, Int(timerDeadline.timeIntervalSinceNow))
        return seconds == 0 ? .inactive : .active(seconds: seconds)
    }
    public func setSleepTimer(seconds: Int?, on coordinator: Speaker) async throws {
        timerDeadline = seconds.map { Date().addingTimeInterval(Double($0)) }
    }
    public func discover(manualHosts: [String]) async throws -> Household { household }
    public func refreshTopology(from household: Household) async throws -> Household { self.household }
    public func playback(for coordinator: Speaker) async throws -> Playback {
        var result = state
        result.volume = Int(average(groupLevels(for: coordinator)).rounded())
        return result
    }
    public func command(_ command: PlaybackCommand, on coordinator: Speaker) async throws {
        switch command {
        case .play: state.state = "PLAYING"; state.actions = [.pause, .previous, .next]
        case .pause, .stop: state.state = "PAUSED_PLAYBACK"; state.actions = [.play, .previous, .next]
        case .next: state.track.title = "Hours"
        case .previous: state.track.title = "A Walk"
        }
    }
    public func snapshotGroupVolume(on coordinator: Speaker) async throws {
        let levels = groupLevels(for: coordinator)
        snapshots[coordinator.id] = levels
        volumeEvents.append(.snapshot(levels))
    }
    /// Deliberately simple test model, not a reproduction of Sonos firmware:
    /// scale each snapshotted level by target / snapshot mean, round, then clamp.
    /// The resulting mean can differ from the requested level when a room caps.
    public func setGroupVolume(_ volume: Int, on coordinator: Speaker) async throws {
        guard let snapshot = snapshots[coordinator.id], !snapshot.isEmpty else { throw SonosError.invalidGroup }
        volumeEvents.append(.volume(volume))
        let target = Double(min(100, max(0, volume)))
        let mean = average(snapshot)
        let members = groupLevels(for: coordinator)
        for (id, level) in snapshot where members[id] != nil {
            let scaled = mean == 0 ? target : Double(level) * target / mean
            volumes[id] = min(100, max(0, Int(scaled.rounded())))
        }
    }
    public func setGroupMute(_ muted: Bool, on coordinator: Speaker) async throws { state.muted = muted }
    public func volume(for room: Speaker) async throws -> Int { volumes[room.id] ?? 0 }
    public func setVolume(_ volume: Int, on room: Speaker) async throws { volumes[room.id] = volume }
    public func audioSettings(for room: Speaker) async throws -> AudioSettings {
        if room.id == "living" { return settings }
        return AudioSettings(values: settings.values.filter { [.bass, .treble, .loudness].contains($0.key) })
    }
    public func setAudio(_ setting: AudioSetting, value: Int, settings: AudioSettings, on room: Speaker) async throws { self.settings.values[setting] = value }
    public func regroup(household: Household, anchor: Speaker, memberIDs: Set<String>) async throws {
        snapshots = [:]
        let coordinator = memberIDs.contains(anchor.coordinatorID) ? anchor.coordinatorID : memberIDs.sorted().first!
        for index in self.household.speakers.indices {
            let id = self.household.speakers[index].id
            self.household.speakers[index].coordinatorID = memberIDs.contains(id) ? coordinator : id
            self.household.speakers[index].groupID = "\(self.household.speakers[index].coordinatorID):1"
        }
    }
}

#endif
