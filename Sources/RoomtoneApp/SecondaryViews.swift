import SwiftUI
import RoomtoneCore

struct GroupView: View {
    @Bindable var store: RoomtoneStore
    let dismiss: () -> Void
    @State private var selection = Set<String>()
    @State private var original = Set<String>()
    @State private var saving = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.currentMembers.count > 1 ? "All \(store.currentMembers.count) rooms" : store.groupTitle).font(.subheadline).fontWeight(.medium)
                Spacer()
                Text("Group volume").font(.caption).foregroundStyle(.secondary)
            }
            GroupVolumeView(store: store)
            Text("Moves the current group together, keeping each room’s relative level.").font(.caption).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(store.orderedRooms) { room in
                        VStack(spacing: 4) {
                            Toggle(isOn: Binding(get: { selection.contains(room.id) }, set: { selected in
                                if selected { selection.insert(room.id) } else { selection.remove(room.id) }
                            })) {
                                HStack(spacing: 8) {
                                    Image(systemName: room.symbol).frame(width: 22).foregroundStyle(.secondary)
                                    Text(room.name).fontWeight(.medium)
                                    Spacer()
                                    if !room.isReachable { Text("Unavailable").font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                            .toggleStyle(.checkbox)
                            .disabled(!room.isReachable || room.householdID != store.selectedRoom?.householdID || saving)
                            .accessibilityLabel("Include \(room.name)")
                            HStack(spacing: 8) {
                                Image(systemName: "speaker.fill").font(.caption2).foregroundStyle(.secondary)
                                Slider(value: Binding(get: { Double(store.roomVolumes[room.id] ?? 0) }, set: { store.setRoomVolume($0, room: room) }), in: 0...100)
                                    .accessibilityLabel("\(room.name) volume")
                                    .disabled(store.roomVolumes[room.id] == nil || !room.isReachable || saving)
                                Text(store.roomVolumes[room.id].map(String.init) ?? "—").font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 24, alignment: .trailing)
                            }.padding(.leading, 22)
                        }
                    }
                }.padding(.vertical, 2)
            }.frame(height: min(CGFloat(store.household.rooms.count) * 58, 348))
            Divider()
            Text("Room selections apply when you choose Done.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Text(selection.isEmpty ? "Select at least one room." : "\(selection.count) \(selection.count == 1 ? "room" : "rooms") selected")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", action: dismiss).disabled(saving)
                Button("Done") {
                    if selection == original { dismiss(); return }
                    saving = true
                    Task {
                        if await store.applyGroup(selection) { dismiss() }
                        else { resetSelection() }
                        saving = false
                    }
                }.buttonStyle(.borderedProminent).disabled(selection.isEmpty || saving || !store.isConnected)
            }
        }
        .task { resetSelection(); await store.refreshRoomVolumes() }
        .onChange(of: store.selectedID) { _, _ in resetSelection() }
    }
    private func resetSelection() { original = Set(store.currentMembers.map(\.id)); selection = original }
}

struct AudioSettingsView: View {
    @Bindable var store: RoomtoneStore
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let room = store.selectedRoom {
                HStack { Image(systemName: room.symbol); Text(room.name).fontWeight(.medium); Spacer(); Text(room.model).foregroundStyle(.secondary) }.font(.subheadline)
            }
            if store.isAudioLoading && store.audio.values.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20) }
            else if store.audio.values.isEmpty {
                Text("No audio settings are available for this speaker.").font(.subheadline).foregroundStyle(.secondary)
                Button("Try Again") { Task { await store.loadAudio() } }
            } else {
                if store.audio.values[.bass] != nil { equalizerSlider("Bass", setting: .bass) }
                if store.audio.values[.treble] != nil { equalizerSlider("Treble", setting: .treble) }
                if store.audio.values[.loudness] != nil { audioToggle("Loudness", setting: .loudness) }
                if store.audio.values[.nightSound] != nil || store.audio.values[.speechEnhancement] != nil {
                    Divider()
                    if store.audio.values[.nightSound] != nil { audioToggle("Night Sound", setting: .nightSound) }
                    if store.audio.values[.speechEnhancement] != nil { audioToggle("Speech Enhancement", setting: .speechEnhancement) }
                }
                Divider()
                Button("Reset Equaliser") { Task { await store.resetEqualizer() } }
                    .disabled(store.isBusy || [.bass, .treble, .loudness].allSatisfy { store.audio.values[$0] == nil })
                Text("Resets bass and treble to zero and turns loudness on.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .disabled(!store.isConnected || store.isBusy)
        .task(id: store.selectedID) { await store.loadAudio() }
    }
    private func equalizerSlider(_ title: String, setting: AudioSetting) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(String(store.audio.values[setting] ?? 0)).monospacedDigit().foregroundStyle(.secondary)
            }.font(.subheadline)
            Slider(value: Binding(get: { Double(store.audio.values[setting] ?? 0) }, set: { store.setAudio(setting, value: Int($0.rounded())) }), in: -10...10)
                .accessibilityLabel(title)
            HStack { Text("−10"); Spacer(); Text("+10") }.font(.caption2).foregroundStyle(.tertiary)
        }
    }
    private func audioToggle(_ title: String, setting: AudioSetting) -> some View {
        Toggle(isOn: Binding(get: { (store.audio.values[setting] ?? 0) != 0 }, set: { store.setAudio(setting, value: $0 ? 1 : 0) })) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }.toggleStyle(.switch).controlSize(.small)
    }
}

struct ManualConnectionView: View {
    @Bindable var store: RoomtoneStore
    let dismiss: () -> Void
    @State private var host = ""
    @FocusState private var focused: Bool
    private var valid: Bool { (try? NetworkAddress.manualURL(host)) != nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enter the IP address shown for a speaker in the Sonos app’s system information.").font(.subheadline).foregroundStyle(.secondary)
            TextField("192.168.1.20", text: $host).textFieldStyle(.roundedBorder).focused($focused)
                .accessibilityLabel("Speaker IP address").onSubmit { connect() }
            Text("Roomtone will find the other rooms in that household automatically.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                if store.isDiscovering { ProgressView().controlSize(.small) }
                Button("Connect", action: connect).buttonStyle(.borderedProminent).disabled(!valid || store.isDiscovering)
            }
        }.onAppear { focused = true }
    }
    private func connect() {
        guard valid, !store.isDiscovering else { return }
        Task {
            await store.rediscover(addHost: host.trimmingCharacters(in: .whitespacesAndNewlines))
            if store.errorMessage == nil { dismiss() }
        }
    }
}
