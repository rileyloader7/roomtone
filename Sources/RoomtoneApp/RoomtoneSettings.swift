import SwiftUI
import ServiceManagement
import RoomtoneCore

struct RoomtoneSettings: View {
    @Bindable var store: RoomtoneStore
    @Bindable var keyboard: KeyboardControls
    @EnvironmentObject private var updates: SoftwareUpdates
    @State private var connectionSheet = false
    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            ControlsSettings(store: store, keyboard: keyboard).tabItem { Label("Controls", systemImage: "keyboard") }
            RoomOrderSettings(store: store).tabItem { Label("Rooms", systemImage: "star") }
            SavedGroupsSettings(store: store, keyboard: keyboard).tabItem { Label("Groups", systemImage: "hifispeaker.2") }
            automation.tabItem { Label("Shortcuts & Siri", systemImage: "square.stack.3d.up") }
        }
        .padding(.top, 8)
        .frame(width: 640, height: 570)
        .onAppear { NSApplication.shared.activate(ignoringOtherApps: true) }
        .sheet(isPresented: $connectionSheet) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Connect a Speaker").font(.headline)
                ManualConnectionView(store: store) { connectionSheet = false }
                Button("Cancel") { connectionSheet = false }.keyboardShortcut(.cancelAction)
            }.padding(20).frame(width: 340)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let error = store.errorMessage {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.triangle")
                    Text(error).font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                    Button { store.errorMessage = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain).accessibilityLabel("Dismiss message")
                }.foregroundStyle(.secondary).padding(12).background(.bar)
            }
        }
    }

    private var general: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(get: { store.launchAtLogin }, set: { store.setLaunchAtLogin($0) }))
                if store.loginNeedsApproval { Button("Allow in Login Items…") { SMAppService.openSystemSettingsLoginItems() } }
                Toggle("Remember the last selected room", isOn: $store.rememberRoom)
                Toggle("Larger album artwork", isOn: $store.preferences.largeArtwork)
                Text("Show the cover above the track details in the menu bar player.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Desktop widget") {
                Toggle("Enable desktop widget", isOn: $store.preferences.widgetEnabled)
                Toggle("Allow playback buttons", isOn: $store.preferences.widgetControlsEnabled).disabled(!store.preferences.widgetEnabled)
                Text("Right-click your desktop → Edit Widgets → Roomtone. Choose a small or medium widget. It follows the room selected in Roomtone.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Keep Roomtone running for fresh information. macOS schedules widget refreshes, so the display may lag behind the menu bar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Sleep timer") {
                Toggle("Show sleep timer", isOn: $store.preferences.sleepTimerEnabled)
                HStack {
                    Text("Default duration"); Spacer()
                    TextField("Minutes", value: Binding(get: { store.preferences.defaultSleepMinutes }, set: { store.preferences.defaultSleepMinutes = min(1439, max(1, $0)) }), format: .number)
                        .frame(width: 64).accessibilityLabel("Default sleep timer minutes")
                    Text("minutes").foregroundStyle(.secondary)
                    Stepper("Default duration", value: $store.preferences.defaultSleepMinutes, in: 1...1439).labelsHidden()
                }.disabled(!store.preferences.sleepTimerEnabled)
                Text("Timers run on Sonos and keep working while your Mac sleeps. Hiding the feature does not cancel an active timer; its Cancel control stays available in the menu.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Updates") {
                if updates.isConfigured {
                    Toggle("Check for updates automatically", isOn: Binding(get: { updates.automaticallyChecksForUpdates }, set: { updates.setAutomaticallyChecks($0) }))
                    Toggle("Install updates automatically", isOn: Binding(get: { updates.automaticallyDownloadsUpdates }, set: { updates.setAutomaticallyInstalls($0) }))
                        .disabled(!updates.automaticallyChecksForUpdates)
                    Button("Check for Updates…") { updates.checkForUpdates() }.disabled(!updates.canCheckForUpdates)
                } else {
                    Text("Automatic updates are available in official signed releases.").foregroundStyle(.secondary)
                }
            }
            Section("Connection") {
                HStack {
                    Button("Rediscover Speakers") { Task { await store.rediscover() } }.disabled(store.isDiscovering || store.isBusy)
                    Button("Connect by IP…") { connectionSheet = true }
                    if store.isDiscovering { ProgressView().controlSize(.small) }
                }
                Link("Source code, feedback & contributions", destination: URL(string: "https://github.com/rileyloader7/roomtone")!)
                    .font(.caption)
                Text("Roomtone is free and open source. Preferences stay on this Mac.").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }

    private var automation: some View {
        Form {
            Section {
                Toggle("Enable Apple Shortcuts and Siri", isOn: $store.preferences.automationsEnabled)
                Text("Apple Shortcuts lets you save actions such as pausing music or setting a room’s volume. Siri can run a shortcut when you say its name.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Try one: “Pause my speakers”") {
                setupStep(1, title: "Turn on the switch above", detail: "Keep Playback enabled below. Let Roomtone find your speakers first.")
                setupStep(2, title: "Create a shortcut in Apple Shortcuts", detail: "Click +, search for Roomtone, and add Control Sonos Playback. Set Action to Pause and choose your room.")
                setupStep(3, title: "Name it “Pause my speakers”", detail: "Save it. You can run it in Shortcuts, or say “Siri, Pause my speakers” on your Mac.")
                Button("Open Apple Shortcuts") {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
                }
            }
            Section("What shortcuts may control") {
                Toggle("Playback", isOn: $store.preferences.automationPlayback)
                Toggle("Group volume and mute", isOn: $store.preferences.automationVolume)
                Toggle("Apply saved groups", isOn: $store.preferences.automationGroups).disabled(!store.preferences.savedGroupsEnabled)
                Toggle("Sleep timers", isOn: $store.preferences.automationTimers).disabled(!store.preferences.sleepTimerEnabled)
            }.disabled(!store.preferences.automationsEnabled)
            Section {
                Text("Leave Room empty to follow the room selected in Roomtone. A named room always controls that room’s group. You can combine actions—for example, apply a saved group, lower its volume, and set a sleep timer.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Siri must be enabled in macOS System Settings. This runs on your Mac, on the same network as Sonos. Turning the switch off blocks these actions, even if they still appear in Shortcuts.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
    private func setupStep(_ number: Int, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "\(number).circle.fill").font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.vertical, 2).accessibilityElement(children: .combine)
    }
}

private struct ControlsSettings: View {
    @Bindable var store: RoomtoneStore
    @Bindable var keyboard: KeyboardControls
    @State private var shortcutError: String?
    var body: some View {
        Form {
            Section("Basic controls") {
                Text("One click sets up play/pause, skipping, mute, and volume. Hold Control + Option + Command, then use Space, the arrow keys, or M.")
                    .font(.subheadline)
                Button("Turn On Basic Controls") {
                    let conflicts = store.preferences.enableBasicControls()
                    shortcutError = conflicts.isEmpty ? nil : "Some suggested keys are already assigned. Choose alternatives below for: \(conflicts.map(\.title).joined(separator: ", "))."
                }
                Text("Keeps your existing custom shortcuts. You can change any key below or turn all keyboard controls off.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Enable global keyboard shortcuts", isOn: $store.preferences.keyboardEnabled)
                Text("Shortcuts work while Roomtone is running, even when another app is in front. Use ⌘, ⌥ or ⌃ with a key, or a function key.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Keyboard shortcuts") {
                Picker("Control", selection: $store.preferences.keyboardRoomID) {
                    Text("Selected room").tag(String?.none)
                    ForEach(store.cachedRooms) { room in Text(room.name).tag(Optional(room.id)) }
                    if let id = store.preferences.keyboardRoomID, !store.cachedRooms.contains(where: { $0.id == id }) {
                        Text("Unavailable room").tag(Optional(id))
                    }
                }
                ForEach(ControlAction.allCases) { action in
                    HStack {
                        Text(action.title); Spacer()
                        ShortcutRecorder(shortcut: store.preferences.hotkeys[action.rawValue], label: action.title, onChange: { key in
                            shortcutError = nil
                            if let key {
                                guard key.isValid else { shortcutError = "Add ⌘, ⌥ or ⌃, or choose a function key."; return }
                                if let conflict = store.preferences.shortcutConflict(key, excluding: action) { shortcutError = "That shortcut is already assigned to \(conflict)."; return }
                            }
                            store.preferences.hotkeys[action.rawValue] = key
                        }, onRecording: { keyboard.suspend($0) }).frame(width: 150, height: 24)
                    }
                }
                Stepper("Volume step: \(store.preferences.volumeStep)%", value: $store.preferences.volumeStep, in: 1...10)
                if let error = shortcutError { Text(error).font(.caption).foregroundStyle(.red) }
                ForEach(keyboard.registrationErrors, id: \.self) { Text($0).font(.caption).foregroundStyle(.red) }
            }.disabled(!store.preferences.keyboardEnabled)
            Section("Media keys") {
                Toggle("Allow media keys to control Roomtone", isOn: $store.preferences.mediaKeysEnabled)
                Group {
                    Toggle("Play and pause", isOn: $store.preferences.mediaPlayPause)
                    Toggle("Next track", isOn: $store.preferences.mediaNext)
                    Toggle("Previous track", isOn: $store.preferences.mediaPrevious)
                }.disabled(!store.preferences.mediaKeysEnabled)
                Text("Uses macOS Now Playing for the selected room. macOS chooses which active app receives playback keys. System volume keys still control your Mac; use the shortcuts above for Sonos volume. No Accessibility or Input Monitoring permission is needed.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
}

private struct RoomOrderSettings: View {
    @Bindable var store: RoomtoneStore
    var body: some View {
        Form {
            Section {
                Toggle("Show favorite rooms first", isOn: $store.preferences.favoritesEnabled)
                Toggle("Use a custom room order", isOn: $store.preferences.customOrderEnabled)
                Text("Star the rooms you use most. Move rooms within each section with the arrow buttons. Turning an option off keeps your choices for later.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Room order") {
                if store.orderedRooms.isEmpty { Text("Connect to Sonos to arrange your rooms.").foregroundStyle(.secondary) }
                ForEach(store.orderedRooms) { room in
                    HStack(spacing: 12) {
                        Button { store.toggleFavorite(room.id) } label: {
                            Image(systemName: store.preferences.favoriteRoomIDs.contains(room.id) ? "star.fill" : "star")
                                .foregroundStyle(store.preferences.favoriteRoomIDs.contains(room.id) ? Color.accentColor : .secondary)
                        }.buttonStyle(.plain).disabled(!store.preferences.favoritesEnabled)
                            .accessibilityLabel("\(store.preferences.favoriteRoomIDs.contains(room.id) ? "Unfavorite" : "Favorite") \(room.name)")
                        VStack(alignment: .leading, spacing: 2) { Text(room.name); Text(room.model).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        moveButton(room, by: -1, symbol: "chevron.up")
                        moveButton(room, by: 1, symbol: "chevron.down")
                    }
                }
                Button("Reset to Alphabetical Order") { store.preferences.roomOrder = [] }.disabled(store.preferences.roomOrder.isEmpty)
            }
        }.formStyle(.grouped)
    }
    private func moveButton(_ room: Speaker, by offset: Int, symbol: String) -> some View {
        let rooms = store.orderedRooms
        let index = rooms.firstIndex(where: { $0.id == room.id }) ?? 0
        let target = index + offset
        let favorites = Set(store.preferences.favoriteRoomIDs)
        let available = rooms.indices.contains(target) && (!store.preferences.favoritesEnabled || favorites.contains(room.id) == favorites.contains(rooms[target].id))
        return Button { store.moveRoom(room.id, by: offset) } label: { Image(systemName: symbol) }
            .disabled(!store.preferences.customOrderEnabled || !available)
            .accessibilityLabel("Move \(room.name) \(offset < 0 ? "up" : "down")")
    }
}

private struct SavedGroupsSettings: View {
    @Bindable var store: RoomtoneStore
    @Bindable var keyboard: KeyboardControls
    @State private var editing: SavedGroup?
    @State private var deleting: SavedGroup?
    var body: some View {
        Form {
            Section {
                Toggle("Enable saved speaker groups", isOn: $store.preferences.savedGroupsEnabled)
                Text("Save rooms you use together, with optional volume levels and a keyboard shortcut. Applying a group keeps the saved playback room’s session.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Saved groups") {
                if store.preferences.groups.isEmpty { Text("Save your first group from the rooms currently playing together.").foregroundStyle(.secondary) }
                ForEach(store.preferences.groups) { group in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(group.name)
                            Text("\(group.memberIDs.count) rooms · \(group.restoreVolumes ? "Saved volumes" : "Keep volumes")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let key = group.shortcut { Text(key.label).font(.caption).foregroundStyle(.secondary) }
                        Button("Apply") { Task { do { try await store.applyPreset(group.id) } catch { store.errorMessage = error.localizedDescription } } }
                            .disabled(store.isBusy || !store.preferences.savedGroupsEnabled)
                        Button { editing = group } label: { Image(systemName: "pencil") }.accessibilityLabel("Edit \(group.name)")
                        Button { deleting = group } label: { Image(systemName: "trash") }.accessibilityLabel("Delete \(group.name)")
                    }
                }
                Button("Save Current Group…") { editing = store.draftGroup() }
                    .disabled(store.selectedRoom == nil || !store.preferences.savedGroupsEnabled)
                Text("Saving or editing a group does not change playback. Apply changes room membership and, if enabled, its saved volumes.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
        .sheet(item: $editing) { group in SavedGroupEditor(store: store, keyboard: keyboard, group: group) }
        .confirmationDialog("Delete \(deleting?.name ?? "group")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete Saved Group", role: .destructive) { store.preferences.groups.removeAll { $0.id == deleting?.id }; deleting = nil }
        } message: { Text("This removes the preset. It does not ungroup your speakers.") }
    }
}

struct SavedGroupEditor: View {
    @Bindable var store: RoomtoneStore
    @Bindable var keyboard: KeyboardControls
    @Environment(\.dismiss) private var dismiss
    @State private var group: SavedGroup
    @State private var error: String?
    init(store: RoomtoneStore, keyboard: KeyboardControls, group: SavedGroup) {
        self.store = store; self.keyboard = keyboard; _group = State(initialValue: group)
    }
    private var roomIDs: [String] {
        Array(Set(store.cachedRooms.filter { $0.householdID == group.householdID }.map(\.id) + group.memberIDs))
            .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }
    private func name(_ id: String) -> String { store.cachedRooms.first { $0.id == id }?.name ?? group.roomNames[id] ?? "Unavailable room" }
    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $group.name, prompt: Text("Downstairs"))
                    Picker("Keep playback from", selection: $group.anchorID) {
                        ForEach(group.memberIDs, id: \.self) { Text(name($0)).tag($0) }
                    }
                    Text("The other rooms will join this room’s current session when you apply the group.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Rooms") {
                    ForEach(roomIDs, id: \.self) { id in
                        Toggle(isOn: Binding(get: { group.memberIDs.contains(id) }, set: { included in
                            if included { group.memberIDs.append(id); group.roomNames[id] = name(id); if group.restoreVolumes { group.volumes[id] = store.roomVolumes[id] ?? 20 } }
                            else { group.memberIDs.removeAll { $0 == id }; group.volumes[id] = nil; if group.anchorID == id { group.anchorID = group.memberIDs.first ?? "" } }
                            if group.anchorID.isEmpty { group.anchorID = group.memberIDs.first ?? "" }
                        })) {
                            HStack {
                                Text(name(id)); Spacer()
                                if !store.household.rooms.contains(where: { $0.id == id && $0.isReachable }) { Text("Unavailable").font(.caption).foregroundStyle(.secondary) }
                            }
                        }.toggleStyle(.checkbox)
                    }
                }
                Section("Volumes") {
                    Toggle("Restore saved room volumes", isOn: $group.restoreVolumes)
                        .onChange(of: group.restoreVolumes) { _, enabled in
                            if enabled { for id in group.memberIDs where group.volumes[id] == nil { group.volumes[id] = store.roomVolumes[id] ?? 20 } }
                        }
                    if group.restoreVolumes {
                        ForEach(group.memberIDs, id: \.self) { id in
                            HStack {
                                Text(name(id)).frame(width: 130, alignment: .leading).lineLimit(1)
                                Slider(value: Binding(get: { Double(group.volumes[id] ?? 20) }, set: { group.volumes[id] = Int($0.rounded()) }), in: 0...100)
                                    .accessibilityLabel("Saved volume for \(name(id))")
                                Text("\(group.volumes[id] ?? 20)%").monospacedDigit().frame(width: 38, alignment: .trailing)
                            }
                        }
                        Button("Read Current Volumes") {
                            Task {
                                await store.refreshRoomVolumes()
                                for id in group.memberIDs { if let volume = store.roomVolumes[id] { group.volumes[id] = volume } }
                            }
                        }.disabled(store.isBusy)
                    }
                    Text(group.restoreVolumes ? "These levels apply only when you apply the saved group." : "Each room keeps its current volume when the group is applied.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Keyboard shortcut") {
                    HStack {
                        Text("Apply this group"); Spacer()
                        ShortcutRecorder(shortcut: group.shortcut, label: "Saved group", onChange: { key in
                            if let key {
                                guard key.isValid else { error = "Add ⌘, ⌥ or ⌃, or choose a function key."; return }
                                if let conflict = store.preferences.shortcutConflict(key, groupID: group.id) { error = "That shortcut is assigned to \(conflict)."; return }
                            }
                            error = nil; group.shortcut = key
                        }, onRecording: { keyboard.suspend($0) }).frame(width: 150, height: 24)
                    }
                    if !store.preferences.keyboardEnabled { Text("Enable global keyboard shortcuts in Controls to use this shortcut.").font(.caption).foregroundStyle(.secondary) }
                }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Text("Saving does not change your speakers.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    group.name = group.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    for id in group.memberIDs { group.roomNames[id] = name(id) }
                    do { try store.savePreset(group); dismiss() } catch { self.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).disabled(group.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || group.memberIDs.isEmpty)
            }.padding(16)
        }.frame(width: 540, height: 600)
    }
}
