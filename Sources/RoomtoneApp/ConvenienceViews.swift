import SwiftUI
import RoomtoneCore

struct SleepTimerView: View {
    @Bindable var store: RoomtoneStore
    @State private var choice = 30
    @State private var customMinutes = "30"
    private let durations = [15, 30, 45, 60]
    private var minutes: Int? {
        guard let value = choice == 0 ? Int(customMinutes) : choice, (1...1439).contains(value) else { return nil }
        return value
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(store.groupTitle, systemImage: store.currentMembers.count > 1 ? "hifispeaker.2" : "hifispeaker")
                    .font(.subheadline).lineLimit(1)
                Spacer()
                if store.isLoadingTimer { ProgressView().controlSize(.small) }
            }
            if store.sleepTimer == .unsupported {
                Text("This speaker does not offer a sleep timer.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                if let deadline = store.sleepDeadline {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining = max(0, Int(deadline.timeIntervalSince(context.date)))
                        VStack(spacing: 5) {
                            Text(remaining > 0 ? remainingText(remaining) : "Finishing…")
                                .font(.system(size: 28, weight: .medium, design: .rounded)).monospacedDigit()
                                .contentTransition(.numericText(countsDown: true))
                                .accessibilityLabel("Time remaining").accessibilityValue(remainingText(remaining))
                            Text("Playback stops at \(deadline.formatted(date: .omitted, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    Divider()
                }
                if store.preferences.sleepTimerEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.sleepDeadline == nil ? "Stop playback after" : "Change duration").font(.subheadline)
                        Picker("Duration", selection: $choice) {
                            ForEach(durations, id: \.self) { value in Text(value == 60 ? "1 hr" : "\(value) min").tag(value) }
                            Text("Custom").tag(0)
                        }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Sleep timer duration")
                        if choice == 0 {
                            HStack {
                                TextField("Minutes", text: $customMinutes).textFieldStyle(.roundedBorder).frame(width: 70)
                                    .accessibilityLabel("Custom timer minutes")
                                Text("minutes").foregroundStyle(.secondary)
                                Spacer()
                                Text("1–1,439").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                HStack {
                    if store.sleepDeadline != nil { Button("Cancel Timer") { setTimer(nil) }.disabled(store.isBusy || !store.isConnected) }
                    Spacer()
                    if store.preferences.sleepTimerEnabled {
                        Button(store.sleepDeadline == nil ? "Start Timer" : "Update Timer") { if let minutes { setTimer(minutes * 60) } }
                            .buttonStyle(.borderedProminent).disabled(minutes == nil || store.isBusy || store.isLoadingTimer || !store.isConnected)
                    }
                }
            }
            Text("Stops this whole group. The timer keeps running on Sonos while your Mac sleeps.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .task(id: store.selectedID) {
            customMinutes = String(store.preferences.defaultSleepMinutes)
            choice = durations.contains(store.preferences.defaultSleepMinutes) ? store.preferences.defaultSleepMinutes : 0
            await store.loadSleepTimer(reportErrors: true)
        }
    }
    private func remainingText(_ seconds: Int) -> String {
        seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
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
                }.frame(height: min(CGFloat(store.preferences.groups.count) * 55, 260))
                Text("Applying a group uses its saved playback room’s session.").font(.caption).foregroundStyle(.secondary)
                Divider()
            }
            Button("Save Current Group…") { editing = store.draftGroup() }.disabled(store.selectedRoom == nil)
        }
        .disabled(store.isBusy || !store.preferences.savedGroupsEnabled)
        .sheet(item: $editing) { group in SavedGroupEditor(store: store, keyboard: keyboard, group: group) }
    }
}
