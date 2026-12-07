import SwiftUI
import RoomtoneCore

struct SleepTimerView: View {
    @Bindable var store: RoomtoneStore
    @State private var minutes = 30
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.groupTitle).font(.subheadline).fontWeight(.medium)
            if store.isLoadingTimer { ProgressView().controlSize(.small) }
            if store.sleepTimer == .unsupported {
                Text("This speaker does not offer a sleep timer.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                if let deadline = store.sleepDeadline {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining = max(0, Int(deadline.timeIntervalSince(context.date)))
                        Label(remaining > 0 ? "Stops in \(remaining / 60):\(String(format: "%02d", remaining % 60))" : "Timer finishing…", systemImage: "moon.zzz.fill")
                            .monospacedDigit().font(.subheadline)
                    }
                    Button("Cancel Timer") { setTimer(nil) }.disabled(store.isBusy || !store.isConnected)
                    Divider()
                }
                if store.preferences.sleepTimerEnabled {
                    HStack {
                        Text("Stop after")
                        TextField("Minutes", value: $minutes, format: .number).textFieldStyle(.roundedBorder).frame(width: 60).accessibilityLabel("Sleep timer minutes")
                        Text("minutes").foregroundStyle(.secondary)
                        Stepper("Minutes", value: $minutes, in: 1...1439).labelsHidden().accessibilityLabel("Adjust sleep timer minutes")
                    }
                    HStack {
                        ForEach([15, 30, 60, 90], id: \.self) { duration in
                            Button("\(duration)m") { minutes = duration }.controlSize(.small).accessibilityLabel("Choose \(duration) minutes")
                        }
                    }
                    HStack {
                        Spacer()
                        Button(store.sleepDeadline == nil ? "Start Timer" : "Replace Timer") { setTimer(minutes * 60) }
                            .buttonStyle(.borderedProminent)
                            .disabled(!(1...1439).contains(minutes) || store.isBusy || store.isLoadingTimer || !store.isConnected)
                    }
                }
            }
            Text("Applies to this playback group. Sonos keeps the timer running while your Mac sleeps or Roomtone is closed.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .task(id: store.selectedID) { minutes = store.preferences.defaultSleepMinutes; await store.loadSleepTimer(reportErrors: true) }
    }
    private func setTimer(_ seconds: Int?) {
        Task { do { try await store.execute(.sleepTimer(seconds)) } catch { store.errorMessage = error.localizedDescription } }
    }
}

struct SavedGroupsPopover: View {
    @Bindable var store: RoomtoneStore
    var keyboard: KeyboardControls
    var dismiss: () -> Void
    @State private var editing: SavedGroup?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.preferences.groups.isEmpty {
                Text("Save rooms you often use together. You can edit the rooms and optional volumes before saving.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(store.preferences.groups) { group in
                            HStack {
                                Button {
                                    Task { do { try await store.applyPreset(group.id); dismiss() } catch { store.errorMessage = error.localizedDescription } }
                                } label: {
                                    HStack(spacing: 9) {
                                        Image(systemName: "hifispeaker.2")
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(group.name).fontWeight(.medium)
                                            Text("\(group.memberIDs.count) rooms · \(group.restoreVolumes ? "Restore volumes" : "Keep volumes")").font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }.padding(.vertical, 7).contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityLabel("Apply \(group.name)")
                                Button { editing = group } label: { Image(systemName: "pencil") }.buttonStyle(.plain).help("Edit group").accessibilityLabel("Edit \(group.name)")
                            }
                        }
                    }
                }.frame(maxHeight: 260)
                Text("Applying a group uses its saved playback room’s session.").font(.caption).foregroundStyle(.secondary)
                Divider()
            }
            Button("Save Current Group…") { editing = store.draftGroup() }.disabled(store.selectedRoom == nil)
        }
        .disabled(store.isBusy || !store.preferences.savedGroupsEnabled)
        .sheet(item: $editing) { group in SavedGroupEditor(store: store, keyboard: keyboard, group: group) }
    }
}
