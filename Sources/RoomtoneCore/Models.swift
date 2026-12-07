import Foundation

public enum SonosError: Error, LocalizedError, Sendable, Equatable {
    case invalidAddress, invalidXML, invalidDevice, noSpeakers, unavailable, invalidGroup
    case http(Int), soap(Int, String), network(String)
    public var errorDescription: String? {
        switch self {
        case .invalidAddress: "Enter a speaker’s IPv4 address, such as 192.168.1.20."
        case .invalidXML: "The speaker returned an unreadable response."
        case .invalidDevice: "This address did not return a Sonos speaker."
        case .noSpeakers: "No speakers found. Check Local Network access and connect to the same network as your Sonos system."
        case .unavailable: "The speaker is unavailable. Roomtone will reconnect automatically."
        case .invalidGroup: "The group changed. Refresh and try again."
        case .http(let code): "The speaker returned HTTP \(code)."
        case .soap(let code, let message): "Sonos: \(message) (\(code))."
        case .network(let message): message
        }
    }
}

public enum Service: String, Sendable, CaseIterable {
    case transport = "AVTransport", rendering = "RenderingControl"
    case groupRendering = "GroupRenderingControl", topology = "ZoneGroupTopology"
    case properties = "DeviceProperties"
    public var type: String { "urn:schemas-upnp-org:service:\(rawValue):1" }
    public var path: String {
        switch self {
        case .transport, .rendering, .groupRendering: "/MediaRenderer/\(rawValue)"
        case .topology, .properties: "/\(rawValue)"
        }
    }
}

public struct ServiceEndpoint: Sendable, Equatable {
    public let type: String
    public let control: URL
    public let event: URL
}

public struct Speaker: Identifiable, Sendable, Equatable {
    public var id: String
    public var name: String
    public var model: String
    public var baseURL: URL
    public var groupID: String
    public var coordinatorID: String
    public var householdID: String
    public var isVisible: Bool
    public var isReachable: Bool
    public var services: [Service: ServiceEndpoint]
    public init(id: String, name: String, model: String = "Sonos", baseURL: URL,
                groupID: String = "", coordinatorID: String = "", householdID: String = "",
                isVisible: Bool = true, isReachable: Bool = true,
                services: [Service: ServiceEndpoint] = [:]) {
        self.id = id; self.name = name; self.model = model; self.baseURL = baseURL
        self.groupID = groupID; self.coordinatorID = coordinatorID.isEmpty ? id : coordinatorID
        self.householdID = householdID; self.isVisible = isVisible
        self.isReachable = isReachable; self.services = services
    }
    public func endpoint(_ service: Service) -> ServiceEndpoint {
        services[service] ?? ServiceEndpoint(type: service.type,
            control: baseURL.appendingPathComponent(service.path + "/Control"),
            event: baseURL.appendingPathComponent(service.path + "/Event"))
    }
    public var symbol: String {
        if isHomeTheater { return "tv" }
        return "hifispeaker.fill"
    }
    public var isHomeTheater: Bool {
        ["arc", "beam", "ray", "playbar", "playbase", "amp"].contains(where: model.lowercased().contains)
    }
}

public struct Household: Sendable, Equatable {
    public var speakers: [Speaker]
    public init(speakers: [Speaker] = []) { self.speakers = speakers }
    public var rooms: [Speaker] {
        speakers.filter(\.isVisible).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    public func coordinator(for room: Speaker) throws -> Speaker {
        guard let speaker = speakers.first(where: { $0.id == room.coordinatorID }) else { throw SonosError.invalidGroup }
        return speaker
    }
    public func members(of room: Speaker) -> [Speaker] { rooms.filter { $0.groupID == room.groupID && $0.householdID == room.householdID } }
}

public struct Track: Sendable, Equatable {
    public var title: String
    public var artist: String
    public var album: String
    public var source: String
    public var artworkURL: URL?
    public var isLiveInput: Bool
    public init(title: String = "Nothing playing", artist: String = "Start music in Sonos or Spotify",
                album: String = "", source: String = "", artworkURL: URL? = nil, isLiveInput: Bool = false) {
        self.title = title; self.artist = artist; self.album = album; self.source = source
        self.artworkURL = artworkURL; self.isLiveInput = isLiveInput
    }
}

public enum PlaybackCommand: String, Sendable, CaseIterable { case play = "Play", pause = "Pause", stop = "Stop", previous = "Previous", next = "Next" }
public struct Playback: Sendable, Equatable {
    public var track: Track
    public var state: String
    public var actions: Set<PlaybackCommand>
    public var volume: Int
    public var muted: Bool
    public var volumeChangeable: Bool
    public init(track: Track = Track(), state: String = "STOPPED", actions: Set<PlaybackCommand> = [], volume: Int = 0, muted: Bool = false, volumeChangeable: Bool = true) {
        self.track = track; self.state = state; self.actions = actions
        self.volume = volume; self.muted = muted; self.volumeChangeable = volumeChangeable
    }
    public var isPlaying: Bool { state == "PLAYING" || state == "TRANSITIONING" }
    public var primaryCommand: PlaybackCommand { isPlaying ? (actions.contains(.pause) ? .pause : .stop) : .play }
}

public enum AudioSetting: String, CaseIterable, Sendable {
    case bass, treble, loudness, nightSound, speechEnhancement
}
public struct AudioSettings: Sendable, Equatable {
    public var values: [AudioSetting: Int]
    public var speechEQType: String
    public init(values: [AudioSetting: Int] = [:], speechEQType: String = "DialogLevel") {
        self.values = values; self.speechEQType = speechEQType
    }
}

public protocol SonosProvider: Sendable {
    func discover(manualHosts: [String]) async throws -> Household
    func refreshTopology(from household: Household) async throws -> Household
    func playback(for coordinator: Speaker) async throws -> Playback
    func command(_ command: PlaybackCommand, on coordinator: Speaker) async throws
    func snapshotGroupVolume(on coordinator: Speaker) async throws
    func setGroupVolume(_ volume: Int, on coordinator: Speaker) async throws
    func setGroupMute(_ muted: Bool, on coordinator: Speaker) async throws
    func volume(for room: Speaker) async throws -> Int
    func setVolume(_ volume: Int, on room: Speaker) async throws
    func audioSettings(for room: Speaker) async throws -> AudioSettings
    func setAudio(_ setting: AudioSetting, value: Int, settings: AudioSettings, on room: Speaker) async throws
    func regroup(household: Household, anchor: Speaker, memberIDs: Set<String>) async throws
    func sleepTimer(for coordinator: Speaker) async throws -> SleepTimerState
    func setSleepTimer(seconds: Int?, on coordinator: Speaker) async throws
}

public extension SonosProvider {
    func sleepTimer(for coordinator: Speaker) async throws -> SleepTimerState { .unsupported }
    func setSleepTimer(seconds: Int?, on coordinator: Speaker) async throws { throw ControlError.unsupported }
}
