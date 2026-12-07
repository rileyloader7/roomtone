import Foundation
import Testing
@testable import RoomtoneCore

@Suite("Customization and automation policy") struct CustomizationTests {
    @Test func defaultsAndMigrationKeepControlsOptIn() throws {
        let settings = try JSONDecoder().decode(RoomtonePreferences.self, from: Data("{\"volumeStep\":99,\"defaultSleepMinutes\":0}".utf8))
        #expect(!settings.keyboardEnabled && !settings.mediaKeysEnabled && !settings.automationsEnabled)
        #expect(settings.volumeStep == 10 && settings.defaultSleepMinutes == 1)
        #expect(settings.savedGroupsEnabled && settings.favoritesEnabled && settings.sleepTimerEnabled)
    }
    @MainActor @Test func localPreferencesRoundTripAndCorruptDataRecovery() throws {
        let suite = "roomtone.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var preferences = RoomtonePreferences()
        preferences.favoriteRoomIDs = ["B"]; preferences.roomOrder = ["C", "B", "A"]
        preferences.hotkeys["mute"] = Hotkey(keyCode: 46, modifiers: [.command, .option], keyLabel: "M")
        preferences.groups = [SavedGroup(name: "Downstairs", householdID: "home", anchorID: "A", memberIDs: ["A", "B"])]
        PreferencesStorage.save(preferences, to: defaults)
        #expect(PreferencesStorage.load(from: defaults) == preferences)
        PreferencesStorage.saveRooms(Fixtures.household.rooms, to: defaults)
        #expect(PreferencesStorage.rooms(from: defaults).map(\.id) == Fixtures.household.rooms.map(\.id))
        defaults.set(Data("bad JSON".utf8), forKey: "customization.v1")
        #expect(PreferencesStorage.load(from: defaults) == RoomtonePreferences())
    }
    @Test func favoriteAndCustomOrderCanBeDisabledIndependently() {
        var preferences = RoomtonePreferences()
        preferences.favoriteRoomIDs = ["B", "missing"]
        preferences.roomOrder = ["A", "C", "A", "missing"]
        #expect(preferences.ordered(Fixtures.household.rooms).map(\.id) == ["B", "A", "C"])
        preferences.favoritesEnabled = false
        #expect(preferences.ordered(Fixtures.household.rooms).map(\.id) == ["A", "C", "B"])
        preferences.customOrderEnabled = false
        #expect(preferences.ordered(Fixtures.household.rooms).map(\.id) == ["C", "B", "A"])
        #expect(preferences.favoriteRoomIDs == ["B", "missing"])
    }
    @Test func shortcutValidationAndConflictDetectionIgnoreDisplayLabel() {
        let key = Hotkey(keyCode: 49, modifiers: [.command, .option], keyLabel: "Space")
        var preferences = RoomtonePreferences()
        preferences.hotkeys["playPause"] = key
        #expect(key.isValid)
        #expect(!Hotkey(keyCode: 49, modifiers: [.shift], keyLabel: "Space").isValid)
        #expect(Hotkey(keyCode: 122, modifiers: [], keyLabel: "F1").isValid)
        #expect(!Hotkey(keyCode: 53, modifiers: [.command], keyLabel: "Esc").isValid)
        var renamed = key; renamed.keyLabel = "Espace"
        #expect(preferences.shortcutConflict(renamed) == "Play / Pause")
        #expect(preferences.shortcutConflict(key, excluding: .playPause) == nil)
        preferences.hotkeys = [:]
        let group = SavedGroup(name: "Evening", householdID: "home", anchorID: "A", memberIDs: ["A"], shortcut: key)
        preferences.groups = [group]
        #expect(preferences.shortcutConflict(key) == "Evening")
        #expect(preferences.shortcutConflict(key, groupID: group.id) == nil)
    }
    @Test func automationRequiresBothMasterAndCategorySwitches() {
        var preferences = RoomtonePreferences()
        #expect(!preferences.allowsAutomation(.playback))
        preferences.automationsEnabled = true
        #expect(preferences.allowsAutomation(.playback) && preferences.allowsAutomation(.groups))
        preferences.automationPlayback = false; preferences.savedGroupsEnabled = false; preferences.sleepTimerEnabled = false
        #expect(!preferences.allowsAutomation(.playback) && !preferences.allowsAutomation(.groups) && !preferences.allowsAutomation(.timers))
        #expect(preferences.allowsAutomation(.volume))
        preferences.automationVolume = false
        #expect(!preferences.allowsAutomation(.volume))
    }
    @Test func savedGroupRequiresCompleteVolumesOnlyWhenRestoring() throws {
        var group = SavedGroup(name: "Evening", householdID: "home", anchorID: "A", memberIDs: ["A", "B"])
        try group.validate()
        group.restoreVolumes = true
        #expect(throws: ControlError.invalidPreset) { try group.validate() }
        group.volumes = ["A": 35, "B": 20]; try group.validate()
        group.anchorID = "C"
        #expect(throws: ControlError.invalidPreset) { try group.validate() }
        group.anchorID = "A"; group.volumes["B"] = 101
        #expect(throws: ControlError.invalidPreset) { try group.validate() }
    }
}

@Suite("Shortcut commands and saved groups with simulated speakers") struct ConvenienceControlTests {
    @Test func shortcutCommandsResolveGroupCoordinatorAndSnapshotRelativeVolumes() async throws {
        let transport = SimulatedTransport(); let provider = SonosClient(transport: transport)
        try await RoomControl.execute(.command(.pause), room: Fixtures.kitchen, household: Fixtures.household, provider: provider)
        try await RoomControl.execute(.volumeChange(2), room: Fixtures.kitchen, household: Fixtures.household, provider: provider)
        try await RoomControl.execute(.toggleMute, room: Fixtures.kitchen, household: Fixtures.household, provider: provider)
        let records = await transport.records
        #expect(records.allSatisfy { $0.host == Fixtures.base.host })
        let index = try #require(records.firstIndex { $0.action == "SetGroupVolume" })
        #expect(records[index - 1].action == "SnapshotGroupVolume")
        #expect(records[index].body?.value("DesiredVolume") == "32")
        #expect(records.last?.body?.value("DesiredMute") == "1")
    }
    @Test func unsupportedTVActionAndInvalidVolumeDoNotWrite() async throws {
        let transport = SimulatedTransport(); await transport.configure(uri: "x-sonos-htastream:A:spdif")
        let provider = SonosClient(transport: transport)
        await #expect(throws: ControlError.unsupported) {
            try await RoomControl.execute(.command(.play), room: Fixtures.living, household: Fixtures.household, provider: provider)
        }
        await #expect(throws: ControlError.invalidVolume) {
            try await RoomControl.execute(.volume(101), room: Fixtures.living, household: Fixtures.household, provider: provider)
        }
        #expect(await transport.records.allSatisfy { $0.action.hasPrefix("Get") })
    }
    @Test func savedGroupValidatesAllRoomsBeforeAnyWrite() async throws {
        let transport = SimulatedTransport(); let provider = SonosClient(transport: transport)
        let group = SavedGroup(name: "All Rooms", householdID: "home", anchorID: "A", memberIDs: ["A", "B", "missing"], roomNames: ["missing": "Office"])
        await #expect(throws: ControlError.missingRoom("Office")) { try await RoomControl.apply(group, household: Fixtures.household, provider: provider) }
        #expect(await transport.records.allSatisfy { $0.action.hasPrefix("Get") })
    }
    @Test func unavailableSavedRoomDoesNotPartiallyGroupOtherRooms() async throws {
        let transport = SimulatedTransport(); await transport.setUnavailableHosts(["192.168.1.12"])
        let provider = SonosClient(transport: transport)
        let group = SavedGroup(name: "All Rooms", householdID: "home", anchorID: "A", memberIDs: ["A", "B", "C"], roomNames: ["C": "Bedroom"])
        await #expect(throws: ControlError.missingRoom("Bedroom")) { try await RoomControl.apply(group, household: Fixtures.household, provider: provider) }
        #expect(await transport.records.allSatisfy { $0.action.hasPrefix("Get") })
    }
    @Test func appliesVolumesOnlyAfterConfirmedGrouping() async throws {
        let transport = SimulatedTransport(); let provider = SonosClient(transport: transport)
        let group = SavedGroup(name: "All Rooms", householdID: "home", anchorID: "B", memberIDs: ["A", "B", "C"], restoreVolumes: true, volumes: ["A": 32, "B": 18, "C": 24])
        let result = try await RoomControl.apply(group, household: Fixtures.household, provider: provider)
        let anchor = try #require(result.rooms.first { $0.id == "B" })
        #expect(result.members(of: anchor).count == 3)
        #expect(anchor.coordinatorID == "A")
        let records = await transport.records
        let lastGrouping = try #require(records.lastIndex { $0.action == "SetAVTransportURI" })
        let firstVolume = try #require(records.firstIndex { $0.action == "SetVolume" })
        #expect(firstVolume > lastGrouping)
        #expect(records[(lastGrouping + 1)..<firstVolume].contains { $0.action == "GetZoneGroupState" })
        #expect(records.filter { $0.action == "SetVolume" }.map { $0.body?.value("DesiredVolume") } == ["32", "18", "24"])
    }
    @Test func disabledSavedVolumesLeaveCurrentLevelsAlone() async throws {
        let transport = SimulatedTransport(); let provider = SonosClient(transport: transport)
        let group = SavedGroup(name: "Current", householdID: "home", anchorID: "A", memberIDs: ["A", "B"], volumes: ["A": 70])
        _ = try await RoomControl.apply(group, household: Fixtures.household, provider: provider)
        #expect(await !transport.records.contains { $0.action == "SetVolume" || $0.action == "SetGroupVolume" })
    }
    @Test func failedGroupingDoesNotRestoreVolumes() async throws {
        let transport = SimulatedTransport(); await transport.configure(faults: ["SetAVTransportURI"])
        let provider = SonosClient(transport: transport)
        let group = SavedGroup(name: "All", householdID: "home", anchorID: "A", memberIDs: ["A", "B", "C"], restoreVolumes: true, volumes: ["A": 30, "B": 20, "C": 20])
        await #expect(throws: SonosError.soap(401, "Unsupported action")) { try await RoomControl.apply(group, household: Fixtures.household, provider: provider) }
        #expect(await !transport.records.contains { $0.action == "SetVolume" })
    }
}

@Suite("Sonos sleep timers") struct SleepTimerTests {
    @Test func durationParsingAndCancellation() throws {
        #expect(try SleepTimerState.parse("") == .inactive)
        #expect(try SleepTimerState.parse("00:00:00") == .inactive)
        #expect(try SleepTimerState.parse("1:02:03") == .active(seconds: 3723))
        #expect(try SleepTimerState.parse("NOT_IMPLEMENTED") == .unsupported)
        #expect(try SleepTimerState.duration(nil) == "")
        #expect(try SleepTimerState.duration(86399) == "23:59:59")
        #expect(throws: ControlError.invalidTimer) { try SleepTimerState.duration(86400) }
    }
    @Test(arguments: ["24:00:00", "1:60:00", "1:00:60", "-1:00:00", "soon", "00::00", "00:01:00:00"])
    func malformedDurationIsNotMistakenForInactive(_ value: String) {
        #expect(throws: SonosError.invalidXML) { try SleepTimerState.parse(value) }
    }
    @Test func configureReadAndCancelUseTheCoordinator() async throws {
        let transport = SimulatedTransport(); let provider = SonosClient(transport: transport)
        try await RoomControl.execute(.sleepTimer(1800), room: Fixtures.kitchen, household: Fixtures.household, provider: provider)
        #expect(try await provider.sleepTimer(for: Fixtures.living) == .active(seconds: 1800))
        try await RoomControl.execute(.sleepTimer(nil), room: Fixtures.kitchen, household: Fixtures.household, provider: provider)
        #expect(try await provider.sleepTimer(for: Fixtures.living) == .inactive)
        let records = await transport.records
        #expect(records.allSatisfy { $0.host == Fixtures.base.host })
        #expect(records.filter { $0.action == "ConfigureSleepTimer" }.map { $0.body?.value("NewSleepTimerDuration") } == ["00:30:00", ""])
    }
    @Test func unsupportedTimerDoesNotSendWrite() async throws {
        let transport = SimulatedTransport(); await transport.configure(faults: ["GetRemainingSleepTimerDuration"])
        let provider = SonosClient(transport: transport)
        await #expect(throws: ControlError.unsupported) { try await RoomControl.execute(.sleepTimer(60), room: Fixtures.living, household: Fixtures.household, provider: provider) }
        #expect(await !transport.records.contains { $0.action == "ConfigureSleepTimer" })
    }
}
