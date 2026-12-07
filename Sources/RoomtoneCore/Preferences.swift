import Foundation

public enum ControlAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case playPause, previous, next, mute, volumeDown, volumeUp
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .playPause: "Play / Pause"
        case .previous: "Previous Track"
        case .next: "Next Track"
        case .mute: "Mute / Unmute"
        case .volumeDown: "Volume Down"
        case .volumeUp: "Volume Up"
        }
    }
}

public struct ShortcutModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let command = Self(rawValue: 1)
    public static let option = Self(rawValue: 2)
    public static let control = Self(rawValue: 4)
    public static let shift = Self(rawValue: 8)
}

public struct Hotkey: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    public var modifiers: ShortcutModifiers
    public var keyLabel: String
    public init(keyCode: UInt16, modifiers: ShortcutModifiers, keyLabel: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.keyLabel = keyLabel
    }
    public var isValid: Bool {
        let functionKeys: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
        return keyCode < 128 && ![53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63].contains(keyCode)
            && modifiers.rawValue & ~15 == 0
            && (!modifiers.intersection([.command, .option, .control]).isEmpty || functionKeys.contains(keyCode))
    }
    public func matches(_ other: Hotkey) -> Bool { keyCode == other.keyCode && modifiers == other.modifiers }
    public var label: String {
        (modifiers.contains(.control) ? "⌃" : "") + (modifiers.contains(.option) ? "⌥" : "")
        + (modifiers.contains(.shift) ? "⇧" : "") + (modifiers.contains(.command) ? "⌘" : "") + keyLabel
    }
}

public struct SavedGroup: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var householdID: String
    public var anchorID: String
    public var memberIDs: [String]
    public var roomNames: [String: String]
    public var restoreVolumes: Bool
    public var volumes: [String: Int]
    public var shortcut: Hotkey?
    public init(id: UUID = UUID(), name: String, householdID: String, anchorID: String,
                memberIDs: [String], roomNames: [String: String] = [:], restoreVolumes: Bool = false,
                volumes: [String: Int] = [:], shortcut: Hotkey? = nil) {
        self.id = id; self.name = name; self.householdID = householdID; self.anchorID = anchorID
        self.memberIDs = memberIDs; self.roomNames = roomNames; self.restoreVolumes = restoreVolumes
        self.volumes = volumes; self.shortcut = shortcut
    }
    public func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 60,
              !memberIDs.isEmpty, Set(memberIDs).count == memberIDs.count, memberIDs.contains(anchorID),
              volumes.keys.allSatisfy({ memberIDs.contains($0) }), volumes.values.allSatisfy({ (0...100).contains($0) }),
              !restoreVolumes || Set(volumes.keys) == Set(memberIDs), shortcut?.isValid != false else {
            throw ControlError.invalidPreset
        }
    }
}

public struct CachedRoom: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var model: String
    public var householdID: String
    public init(_ speaker: Speaker) {
        id = speaker.id; name = speaker.name; model = speaker.model; householdID = speaker.householdID
    }
}

public struct RoomtonePreferences: Codable, Equatable, Sendable {
    public var largeArtwork = false
    public var widgetEnabled = false
    public var widgetControlsEnabled = true
    public var keyboardEnabled = false
    public var hotkeys: [String: Hotkey] = [:]
    public var keyboardRoomID: String?
    public var volumeStep = 2
    public var mediaKeysEnabled = false
    public var mediaPlayPause = true
    public var mediaNext = true
    public var mediaPrevious = true
    public var savedGroupsEnabled = true
    public var groups: [SavedGroup] = []
    public var automationsEnabled = false
    public var automationPlayback = true
    public var automationVolume = true
    public var automationGroups = true
    public var automationTimers = true
    public var sleepTimerEnabled = true
    public var defaultSleepMinutes = 30
    public var favoritesEnabled = true
    public var favoriteRoomIDs: [String] = []
    public var customOrderEnabled = true
    public var roomOrder: [String] = []
    public init() {}

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case largeArtwork, widgetEnabled, widgetControlsEnabled
        case keyboardEnabled, hotkeys, keyboardRoomID, volumeStep, mediaKeysEnabled, mediaPlayPause, mediaNext, mediaPrevious
        case savedGroupsEnabled, groups, automationsEnabled, automationPlayback, automationVolume, automationGroups, automationTimers
        case sleepTimerEnabled, defaultSleepMinutes, favoritesEnabled, favoriteRoomIDs, customOrderEnabled, roomOrder
    }
    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        largeArtwork = try c.decodeIfPresent(Bool.self, forKey: .largeArtwork) ?? largeArtwork
        widgetEnabled = try c.decodeIfPresent(Bool.self, forKey: .widgetEnabled) ?? widgetEnabled
        widgetControlsEnabled = try c.decodeIfPresent(Bool.self, forKey: .widgetControlsEnabled) ?? widgetControlsEnabled
        keyboardEnabled = try c.decodeIfPresent(Bool.self, forKey: .keyboardEnabled) ?? keyboardEnabled
        hotkeys = try c.decodeIfPresent([String: Hotkey].self, forKey: .hotkeys) ?? hotkeys
        keyboardRoomID = try c.decodeIfPresent(String.self, forKey: .keyboardRoomID)
        volumeStep = min(10, max(1, try c.decodeIfPresent(Int.self, forKey: .volumeStep) ?? volumeStep))
        mediaKeysEnabled = try c.decodeIfPresent(Bool.self, forKey: .mediaKeysEnabled) ?? mediaKeysEnabled
        mediaPlayPause = try c.decodeIfPresent(Bool.self, forKey: .mediaPlayPause) ?? mediaPlayPause
        mediaNext = try c.decodeIfPresent(Bool.self, forKey: .mediaNext) ?? mediaNext
        mediaPrevious = try c.decodeIfPresent(Bool.self, forKey: .mediaPrevious) ?? mediaPrevious
        savedGroupsEnabled = try c.decodeIfPresent(Bool.self, forKey: .savedGroupsEnabled) ?? savedGroupsEnabled
        groups = try c.decodeIfPresent([SavedGroup].self, forKey: .groups) ?? groups
        automationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .automationsEnabled) ?? automationsEnabled
        automationPlayback = try c.decodeIfPresent(Bool.self, forKey: .automationPlayback) ?? automationPlayback
        automationVolume = try c.decodeIfPresent(Bool.self, forKey: .automationVolume) ?? automationVolume
        automationGroups = try c.decodeIfPresent(Bool.self, forKey: .automationGroups) ?? automationGroups
        automationTimers = try c.decodeIfPresent(Bool.self, forKey: .automationTimers) ?? automationTimers
        sleepTimerEnabled = try c.decodeIfPresent(Bool.self, forKey: .sleepTimerEnabled) ?? sleepTimerEnabled
        defaultSleepMinutes = min(1439, max(1, try c.decodeIfPresent(Int.self, forKey: .defaultSleepMinutes) ?? defaultSleepMinutes))
        favoritesEnabled = try c.decodeIfPresent(Bool.self, forKey: .favoritesEnabled) ?? favoritesEnabled
        favoriteRoomIDs = try c.decodeIfPresent([String].self, forKey: .favoriteRoomIDs) ?? favoriteRoomIDs
        customOrderEnabled = try c.decodeIfPresent(Bool.self, forKey: .customOrderEnabled) ?? customOrderEnabled
        roomOrder = try c.decodeIfPresent([String].self, forKey: .roomOrder) ?? roomOrder
        hotkeys = hotkeys.filter { ControlAction(rawValue: $0.key) != nil && $0.value.isValid }
    }
    public func ordered(_ rooms: [Speaker]) -> [Speaker] {
        let ranks = Dictionary(roomOrder.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: min)
        let favorites = favoritesEnabled ? Set(favoriteRoomIDs) : []
        return rooms.sorted {
            if favorites.contains($0.id) != favorites.contains($1.id) { return favorites.contains($0.id) }
            if customOrderEnabled {
                let a = ranks[$0.id] ?? Int.max, b = ranks[$1.id] ?? Int.max
                if a != b { return a < b }
            }
            let comparison = $0.name.localizedStandardCompare($1.name)
            return comparison == .orderedSame ? $0.id < $1.id : comparison == .orderedAscending
        }
    }
    public func shortcutConflict(_ key: Hotkey, excluding action: ControlAction? = nil, groupID: UUID? = nil) -> String? {
        if let other = ControlAction.allCases.first(where: { $0 != action && hotkeys[$0.rawValue]?.matches(key) == true }) { return other.title }
        return groups.first { $0.id != groupID && $0.shortcut?.matches(key) == true }?.name
    }
    public static var basicHotkeys: [ControlAction: Hotkey] {
        let modifiers: ShortcutModifiers = [.control, .option, .command]
        return [.playPause: Hotkey(keyCode: 49, modifiers: modifiers, keyLabel: "Space"),
                .previous: Hotkey(keyCode: 123, modifiers: modifiers, keyLabel: "←"),
                .next: Hotkey(keyCode: 124, modifiers: modifiers, keyLabel: "→"),
                .volumeDown: Hotkey(keyCode: 125, modifiers: modifiers, keyLabel: "↓"),
                .volumeUp: Hotkey(keyCode: 126, modifiers: modifiers, keyLabel: "↑"),
                .mute: Hotkey(keyCode: 46, modifiers: modifiers, keyLabel: "M")]
    }
    /// Fills unassigned controls without overwriting a custom key or a group key.
    @discardableResult public mutating func enableBasicControls() -> [ControlAction] {
        var conflicts: [ControlAction] = []
        for action in ControlAction.allCases where hotkeys[action.rawValue] == nil {
            guard let key = Self.basicHotkeys[action] else { continue }
            if shortcutConflict(key, excluding: action) == nil { hotkeys[action.rawValue] = key }
            else { conflicts.append(action) }
        }
        keyboardEnabled = true
        return conflicts
    }
    public func allowsAutomation(_ category: AutomationCategory) -> Bool {
        guard automationsEnabled else { return false }
        switch category {
        case .playback: return automationPlayback
        case .volume: return automationVolume
        case .groups: return automationGroups && savedGroupsEnabled
        case .timers: return automationTimers && sleepTimerEnabled
        }
    }
}

public enum AutomationCategory: Sendable { case playback, volume, groups, timers }

/// Local preferences shared by the app and App Intents. Entity queries only read
/// the cached room catalogue; they never scan the network or control speakers.
@MainActor public enum PreferencesStorage {
    public static func load(from defaults: UserDefaults) -> RoomtonePreferences {
        guard let data = defaults.data(forKey: "customization.v1"),
              let value = try? JSONDecoder().decode(RoomtonePreferences.self, from: data) else { return .init() }
        return value
    }
    public static func save(_ value: RoomtonePreferences, to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: "customization.v1") }
    }
    public static func rooms(from defaults: UserDefaults) -> [CachedRoom] {
        guard let data = defaults.data(forKey: "roomCatalogue.v1") else { return [] }
        return (try? JSONDecoder().decode([CachedRoom].self, from: data)) ?? []
    }
    public static func saveRooms(_ rooms: [Speaker], to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(rooms.map(CachedRoom.init)) { defaults.set(data, forKey: "roomCatalogue.v1") }
    }
}
