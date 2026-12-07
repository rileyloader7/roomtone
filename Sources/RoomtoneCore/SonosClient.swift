import Foundation

public actor SonosClient: SonosProvider {
    private let soap: SOAPClient
    private let discovery: any SpeakerDiscovery
    private var descriptions: [URL: (Speaker, Date)] = [:]
    private let instance = [("InstanceID", "0")]
    public init(transport: any HTTPTransport = URLSessionTransport(), discovery: any SpeakerDiscovery = SSDPDiscovery()) {
        soap = SOAPClient(transport: transport); self.discovery = discovery
    }

    public func discover(manualHosts: [String]) async throws -> Household {
        let manual = try manualHosts.map(NetworkAddress.manualURL)
        let found: [URL]
        do { found = try await discovery.locations() }
        catch { if manual.isEmpty { throw error }; found = [] }
        let known = descriptions.keys.map { $0.appendingPathComponent("xml/device_description.xml") }
        let locations = Array(Set(found + manual + known))
        var seeds: [Speaker] = []
        await withTaskGroup(of: Speaker?.self) { group in
            for location in locations.prefix(128) { group.addTask { try? await self.describe(location, force: true) } }
            for await speaker in group { if let speaker { seeds.append(speaker) } }
        }
        guard !seeds.isEmpty else { throw SonosError.noSpeakers }
        return try await topology(seeds: seeds)
    }

    public func refreshTopology(from household: Household) async throws -> Household {
        try await topology(seeds: household.speakers.sorted { $0.isReachable && !$1.isReachable })
    }

    private func describe(_ location: URL, force: Bool = false) async throws -> Speaker {
        guard let base = NetworkAddress.baseURL(location) else { throw SonosError.invalidAddress }
        if !force, let cached = descriptions[base], Date().timeIntervalSince(cached.1) < 120 { return cached.0 }
        let response = try await soap.transport.send(URLRequest(url: location))
        guard response.status == 200 else { throw SonosError.http(response.status) }
        let speaker = try SonosXML.device(response.data, location: location)
        descriptions[base] = (speaker, Date())
        return speaker
    }

    private func topology(seeds: [Speaker]) async throws -> Household {
        var merged: [String: Speaker] = [:]
        var reachedHouseholds = Set<String>()
        var lastError: (any Error)?
        for seed in seeds {
            try Task.checkCancellation()
            if merged[seed.id] != nil || (!seed.householdID.isEmpty && reachedHouseholds.contains(seed.householdID)) { continue }
            do {
                async let state = soap.call(seed, .topology, "GetZoneGroupState")
                async let identity = try? soap.call(seed, .properties, "GetHouseholdID")
                var householdID = await identity?.value("CurrentHouseholdID") ?? seed.householdID
                var result = try await SonosXML.topology(state.value("ZoneGroupState"), householdID: householdID)
                if householdID.isEmpty {
                    householdID = "topology:\(result.speakers.map(\.id).sorted().first ?? seed.id)"
                    for index in result.speakers.indices { result.speakers[index].householdID = householdID }
                }
                for room in result.speakers { merged[room.id] = room }
                if !householdID.isEmpty { reachedHouseholds.insert(householdID) }
            } catch { lastError = error }
        }
        guard !merged.isEmpty else { throw lastError ?? SonosError.noSpeakers }
        // Descriptions provide exact model names and advertised control/event URLs.
        let members = Array(merged.values)
        var enriched: [Speaker] = []
        await withTaskGroup(of: Speaker.self) { group in
            for room in members {
                group.addTask {
                    var result = room
                    do {
                        let description = try await self.describe(room.baseURL.appendingPathComponent("xml/device_description.xml"))
                        guard description.id == room.id else { result.isReachable = false; return result }
                        result.model = description.model; result.services = description.services
                    } catch { result.isReachable = false }
                    return result
                }
            }
            for await room in group { enriched.append(room) }
        }
        return Household(speakers: enriched)
    }

    public func playback(for coordinator: Speaker) async throws -> Playback {
        async let transport = soap.call(coordinator, .transport, "GetTransportInfo", instance)
        async let position = try? soap.call(coordinator, .transport, "GetPositionInfo", instance)
        async let media = try? soap.call(coordinator, .transport, "GetMediaInfo", instance)
        async let actions = try? soap.call(coordinator, .transport, "GetCurrentTransportActions", instance)
        async let volume = soap.call(coordinator, .groupRendering, "GetGroupVolume", instance)
        async let mute = soap.call(coordinator, .groupRendering, "GetGroupMute", instance)
        let (state, pos, source, allowed, level, muted) = try await (transport, position, media, actions, volume, mute)
        let trackURI = pos?.value("TrackURI") ?? ""
        let sourceURI = source?.value("CurrentURI") ?? ""
        let uri = sourceURI.hasPrefix("x-sonos-htastream:") || sourceURI.hasPrefix("x-rincon-stream:") ? sourceURI : (trackURI.isEmpty ? sourceURI : trackURI)
        let track = SonosXML.track(metadata: pos?.value("TrackMetaData") ?? "", uri: uri,
                                  transportMetadata: source?.value("CurrentURIMetaData") ?? "", baseURL: coordinator.baseURL)
        var supported = Set((allowed?.value("Actions") ?? "").split(separator: ",").compactMap { PlaybackCommand(rawValue: $0.trimmingCharacters(in: .whitespaces)) })
        if track.isLiveInput { supported = [] }
        guard let groupVolume = Int(level.value("CurrentVolume")), (0...100).contains(groupVolume) else { throw SonosError.invalidXML }
        return Playback(track: track, state: state.value("CurrentTransportState"), actions: supported,
                        volume: groupVolume, muted: muted.value("CurrentMute") == "1")
    }
    public func command(_ command: PlaybackCommand, on coordinator: Speaker) async throws {
        try await soap.call(coordinator, .transport, command.rawValue, instance + (command == .play ? [("Speed", "1")] : []))
    }
    public func sleepTimer(for coordinator: Speaker) async throws -> SleepTimerState {
        do {
            let response = try await soap.call(coordinator, .transport, "GetRemainingSleepTimerDuration", instance)
            guard response.first("RemainingSleepTimerDuration") != nil else { throw SonosError.invalidXML }
            return try SleepTimerState.parse(response.value("RemainingSleepTimerDuration"))
        } catch SonosError.soap(let code, _) where [401, 501, 600].contains(code) { return .unsupported }
    }
    public func setSleepTimer(seconds: Int?, on coordinator: Speaker) async throws {
        let duration = try SleepTimerState.duration(seconds)
        try await soap.call(coordinator, .transport, "ConfigureSleepTimer", instance + [("NewSleepTimerDuration", duration)])
    }
    public func snapshotGroupVolume(on coordinator: Speaker) async throws {
        try await soap.call(coordinator, .groupRendering, "SnapshotGroupVolume", instance)
    }
    public func setGroupVolume(_ volume: Int, on coordinator: Speaker) async throws {
        try await soap.call(coordinator, .groupRendering, "SetGroupVolume", instance + [("DesiredVolume", String(min(100, max(0, volume))))])
    }
    public func setGroupMute(_ muted: Bool, on coordinator: Speaker) async throws {
        try await soap.call(coordinator, .groupRendering, "SetGroupMute", instance + [("DesiredMute", muted ? "1" : "0")])
    }
    public func volume(for room: Speaker) async throws -> Int {
        let result = try await soap.call(room, .rendering, "GetVolume", instance + [("Channel", "Master")])
        guard let volume = Int(result.value("CurrentVolume")) else { throw SonosError.invalidXML }
        return volume
    }
    public func setVolume(_ volume: Int, on room: Speaker) async throws {
        try await soap.call(room, .rendering, "SetVolume", instance + [("Channel", "Master"), ("DesiredVolume", String(min(100, max(0, volume))))])
    }

    private func optionalValue(_ room: Speaker, action: String, field: String, arguments: [(String, String)] = []) async throws -> Int? {
        do {
            let response = try await soap.call(room, .rendering, action, instance + arguments)
            return Int(response.value(field))
        } catch SonosError.soap(let code, _) where [401, 402, 501, 600, 601, 701].contains(code) { return nil }
    }
    public func audioSettings(for room: Speaker) async throws -> AudioSettings {
        async let bass = optionalValue(room, action: "GetBass", field: "CurrentBass")
        async let treble = optionalValue(room, action: "GetTreble", field: "CurrentTreble")
        async let loudness = optionalValue(room, action: "GetLoudness", field: "CurrentLoudness", arguments: [("Channel", "Master")])
        let (b, t, l) = try await (bass, treble, loudness)
        var settings = AudioSettings()
        settings.values[.bass] = b; settings.values[.treble] = t
        settings.values[.loudness] = l
        // Some non-theater products accept GetEQ but return a default zero for
        // irrelevant EQ types. Combine product capability with read-only probes.
        guard room.isHomeTheater else { return settings }
        async let night = optionalValue(room, action: "GetEQ", field: "CurrentValue", arguments: [("EQType", "NightMode")])
        async let speech = optionalValue(room, action: "GetEQ", field: "CurrentValue", arguments: [("EQType", "SpeechEnhanceEnabled")])
        let (n, s) = try await (night, speech)
        settings.values[.nightSound] = n
        if let s { settings.values[.speechEnhancement] = s; settings.speechEQType = "SpeechEnhanceEnabled" }
        else {
            settings.values[.speechEnhancement] = try await optionalValue(room, action: "GetEQ", field: "CurrentValue", arguments: [("EQType", "DialogLevel")])
        }
        return settings
    }
    public func setAudio(_ setting: AudioSetting, value: Int, settings: AudioSettings, on room: Speaker) async throws {
        guard settings.values[setting] != nil else { throw SonosError.unavailable }
        switch setting {
        case .bass, .treble:
            let name = setting == .bass ? "Bass" : "Treble"
            try await soap.call(room, .rendering, "Set\(name)", instance + [("Desired\(name)", String(min(10, max(-10, value))))])
        case .loudness:
            try await soap.call(room, .rendering, "SetLoudness", instance + [("Channel", "Master"), ("DesiredLoudness", value == 0 ? "0" : "1")])
        case .nightSound, .speechEnhancement:
            try await soap.call(room, .rendering, "SetEQ", instance + [("EQType", setting == .nightSound ? "NightMode" : settings.speechEQType), ("DesiredValue", value == 0 ? "0" : "1")])
        }
    }

    public func regroup(household: Household, anchor: Speaker, memberIDs: Set<String>) async throws {
        let fresh = try await refreshTopology(from: household)
        guard let freshAnchor = fresh.rooms.first(where: { $0.id == anchor.id }),
              Set(fresh.members(of: freshAnchor).map(\.id)) == Set(household.members(of: anchor).map(\.id)),
              freshAnchor.coordinatorID == anchor.coordinatorID else { throw SonosError.invalidGroup }
        let plan = try GroupPlanner.plan(household: fresh, anchor: freshAnchor, memberIDs: memberIDs)
        for operation in plan {
            try Task.checkCancellation()
            switch operation.action {
            case .join(let coordinator):
                try await soap.call(operation.speaker, .transport, "SetAVTransportURI", instance + [("CurrentURI", "x-rincon:\(coordinator)"), ("CurrentURIMetaData", "")])
            case .standalone:
                try await soap.call(operation.speaker, .transport, "BecomeCoordinatorOfStandaloneGroup", instance)
            case .delegate(let successor):
                try await soap.call(operation.speaker, .transport, "DelegateGroupCoordinationTo", instance + [("NewCoordinator", successor), ("RejoinGroup", "0")])
            }
            // Topology propagation is asynchronous; don't issue the next dependent
            // operation until the affected room reports its new coordinator.
            var confirmed = false
            for _ in 0..<20 {
                try await Task.sleep(for: .milliseconds(250))
                let state = try await soap.call(operation.speaker, .topology, "GetZoneGroupState")
                let observed = try SonosXML.topology(state.value("ZoneGroupState"))
                guard let room = observed.speakers.first(where: { $0.id == operation.speaker.id }) else { continue }
                switch operation.action {
                case .join(let target): confirmed = room.coordinatorID == target
                case .standalone: confirmed = room.coordinatorID == room.id
                case .delegate(let target):
                    confirmed = room.coordinatorID == room.id && observed.speakers.first(where: { $0.id == target })?.coordinatorID == target
                }
                if confirmed { break }
            }
            guard confirmed else { throw SonosError.network("Sonos is still updating the group. Refresh before making more changes.") }
        }
    }
}
