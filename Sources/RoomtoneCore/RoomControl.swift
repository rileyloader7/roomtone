import Foundation

public enum ControlError: Error, LocalizedError, Sendable, Equatable {
    case busy, disabled, unsupported, invalidVolume, invalidTimer, invalidPreset, missingRoom(String)
    public var errorDescription: String? {
        switch self {
        case .busy: "Roomtone is completing another change. Try again in a moment."
        case .disabled: "This control is turned off. Enable it in Roomtone Settings."
        case .unsupported: "This speaker or playback source does not support that action."
        case .invalidVolume: "Choose a volume from 0 to 100."
        case .invalidTimer: "Choose a sleep timer between 1 minute and 23 hours 59 minutes."
        case .invalidPreset: "Give the group a name, choose its rooms and playback room, and check its saved volumes."
        case .missingRoom(let name): "\(name) is unavailable. Reconnect the room before applying this change."
        }
    }
}

public enum RoomRequest: Equatable, Sendable {
    case togglePlayback, command(PlaybackCommand), toggleMute, mute(Bool), volume(Int), volumeChange(Int)
    case sleepTimer(Int?)
    public var category: AutomationCategory {
        switch self {
        case .togglePlayback, .command: .playback
        case .toggleMute, .mute, .volume, .volumeChange: .volume
        case .sleepTimer: .timers
        }
    }
}

public enum SleepTimerState: Equatable, Sendable {
    case unsupported, inactive, active(seconds: Int)
    public var isSupported: Bool { self != .unsupported }
    public static func parse(_ value: String) throws -> Self {
        if value.isEmpty { return .inactive }
        if value == "NOT_IMPLEMENTED" { return .unsupported }
        let pieces = value.split(separator: ":", omittingEmptySubsequences: false)
        guard pieces.count == 3, pieces.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              let hours = Int(pieces[0]), let minutes = Int(pieces[1]), let seconds = Int(pieces[2]),
              (0...23).contains(hours), (0...59).contains(minutes), (0...59).contains(seconds) else { throw SonosError.invalidXML }
        let total = hours * 3600 + minutes * 60 + seconds
        return total == 0 ? .inactive : .active(seconds: total)
    }
    public static func duration(_ seconds: Int?) throws -> String {
        guard let seconds else { return "" }
        guard (0...86399).contains(seconds) else { throw ControlError.invalidTimer }
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}

public enum RoomControl {
    public static func execute(_ request: RoomRequest, room: Speaker, household: Household, provider: any SonosProvider) async throws {
        guard room.isReachable else { throw ControlError.missingRoom(room.name) }
        let coordinator = try household.coordinator(for: room)
        guard coordinator.isReachable else { throw ControlError.missingRoom(room.name) }
        switch request {
        case .sleepTimer(let seconds):
            _ = try SleepTimerState.duration(seconds)
            guard try await provider.sleepTimer(for: coordinator).isSupported else { throw ControlError.unsupported }
            try await provider.setSleepTimer(seconds: seconds, on: coordinator)
        case .volume(let value):
            guard (0...100).contains(value) else { throw ControlError.invalidVolume }
            guard try await provider.playback(for: coordinator).volumeChangeable else { throw ControlError.unsupported }
            try await provider.snapshotGroupVolume(on: coordinator)
            try await provider.setGroupVolume(value, on: coordinator)
        case .mute(let value): try await provider.setGroupMute(value, on: coordinator)
        case .toggleMute:
            let state = try await provider.playback(for: coordinator)
            try await provider.setGroupMute(!state.muted, on: coordinator)
        case .volumeChange(let delta):
            guard (-100...100).contains(delta) else { throw ControlError.invalidVolume }
            let state = try await provider.playback(for: coordinator)
            guard state.volumeChangeable else { throw ControlError.unsupported }
            try await provider.snapshotGroupVolume(on: coordinator)
            try await provider.setGroupVolume(min(100, max(0, state.volume + delta)), on: coordinator)
        case .command(let requested):
            let state = try await provider.playback(for: coordinator)
            guard !state.track.isLiveInput else { throw ControlError.unsupported }
            if requested == .play && state.isPlaying { return }
            if requested == .pause && state.state == "PAUSED_PLAYBACK" { return }
            if requested == .stop && state.state == "STOPPED" { return }
            guard state.actions.contains(requested) else { throw ControlError.unsupported }
            try await provider.command(requested, on: coordinator)
        case .togglePlayback:
            let state = try await provider.playback(for: coordinator)
            guard state.actions.contains(state.primaryCommand) else { throw ControlError.unsupported }
            try await provider.command(state.primaryCommand, on: coordinator)
        }
    }

    public static func apply(_ preset: SavedGroup, household: Household, provider: any SonosProvider) async throws -> Household {
        try preset.validate()
        // Resolve stable room IDs against fresh topology before any write.
        let fresh = try await provider.refreshTopology(from: household)
        for id in preset.memberIDs {
            guard let room = fresh.rooms.first(where: { $0.id == id }), room.isReachable, room.householdID == preset.householdID else {
                throw ControlError.missingRoom(preset.roomNames[id] ?? "A saved room")
            }
        }
        guard let anchor = fresh.rooms.first(where: { $0.id == preset.anchorID }) else { throw ControlError.invalidPreset }
        try await provider.regroup(household: fresh, anchor: anchor, memberIDs: Set(preset.memberIDs))
        let updated = try await provider.refreshTopology(from: fresh)
        guard let groupedAnchor = updated.rooms.first(where: { $0.id == preset.anchorID }),
              Set(updated.members(of: groupedAnchor).map(\.id)) == Set(preset.memberIDs) else { throw SonosError.invalidGroup }
        if preset.restoreVolumes {
            for id in preset.memberIDs {
                try Task.checkCancellation()
                guard let room = updated.rooms.first(where: { $0.id == id && $0.isReachable }), let volume = preset.volumes[id] else {
                    throw ControlError.missingRoom(preset.roomNames[id] ?? "A saved room")
                }
                try await provider.setVolume(volume, on: room)
            }
        }
        return updated
    }
}
