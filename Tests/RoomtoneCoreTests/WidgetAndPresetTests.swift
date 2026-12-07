import Foundation
import Testing
@testable import RoomtoneCore

@Suite("Widget privacy and basic controls") struct WidgetAndPresetTests {
    @Test func olderPreferencesKeepNewFeaturesOptIn() throws {
        let value = try JSONDecoder().decode(RoomtonePreferences.self, from: Data("{}".utf8))
        #expect(!value.widgetEnabled && !value.largeArtwork && !value.keyboardEnabled)
        var changed = value
        changed.widgetEnabled = true; changed.widgetControlsEnabled = false; changed.largeArtwork = true
        #expect(try JSONDecoder().decode(RoomtonePreferences.self, from: JSONEncoder().encode(changed)) == changed)
    }
    @Test func basicPresetIsValidDistinctAndIdempotent() {
        var value = RoomtonePreferences()
        #expect(value.enableBasicControls().isEmpty)
        #expect(value.keyboardEnabled)
        #expect(value.hotkeys.count == ControlAction.allCases.count)
        #expect(value.hotkeys.values.allSatisfy { $0.isValid })
        #expect(Set(value.hotkeys.values).count == value.hotkeys.count)
        let original = value
        #expect(value.enableBasicControls().isEmpty)
        #expect(value == original)
    }
    @Test func basicPresetPreservesCustomKeysAndSkipsGroupConflicts() {
        var value = RoomtonePreferences()
        let custom = Hotkey(keyCode: 40, modifiers: [.command, .option], keyLabel: "K")
        value.hotkeys[ControlAction.playPause.rawValue] = custom
        value.groups = [SavedGroup(name: "Evening", householdID: "home", anchorID: "A", memberIDs: ["A"], shortcut: RoomtonePreferences.basicHotkeys[.mute])]
        #expect(value.enableBasicControls() == [.mute])
        #expect(value.hotkeys[ControlAction.playPause.rawValue] == custom)
        #expect(value.hotkeys[ControlAction.mute.rawValue] == nil)
        #expect(value.groups[0].shortcut == RoomtonePreferences.basicHotkeys[.mute])
    }
    @Test func widgetRequiresFreshConnectedEnabledSupportedSession() {
        let now = Date(timeIntervalSince1970: 1_000)
        var value = WidgetSnapshot()
        value.enabled = true; value.controlsEnabled = true; value.connected = true
        value.roomID = "A"; value.actions = ["Pause"]; value.updatedAt = now
        #expect(value.canControl("Pause", at: now))
        #expect(!value.canControl("Next", at: now))
        #expect(!value.canControl("Pause", at: now.addingTimeInterval(300)))
        #expect(!value.canControl("Pause", at: now.addingTimeInterval(-61)))
        value.controlsEnabled = false; #expect(!value.canControl("Pause", at: now))
        value.controlsEnabled = true; value.connected = false; #expect(!value.canControl("Pause", at: now))
        value.connected = true; value.enabled = false; #expect(!value.canControl("Pause", at: now))
    }
    @Test func widgetRejectsCorruptOversizedAndInvalidSnapshots() throws {
        var value = WidgetSnapshot()
        #expect(WidgetSnapshot.decode(try JSONEncoder().encode(value)) == value)
        #expect(WidgetSnapshot.decode(Data("not JSON".utf8)) == nil)
        #expect(WidgetSnapshot.decode(Data(repeating: 0, count: 512_001)) == nil)
        value.volume = 101; #expect(WidgetSnapshot.decode(try JSONEncoder().encode(value)) == nil)
        value.volume = 30; value.artwork = Data(repeating: 0, count: 200_001)
        #expect(WidgetSnapshot.decode(try JSONEncoder().encode(value)) == nil)
    }
}
