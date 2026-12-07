import SwiftUI
import ServiceManagement
import RoomtoneCore

struct RoomtonePopover: View {
    @Bindable var store: RoomtoneStore
    var keyboard: KeyboardControls
    @EnvironmentObject private var updates: SoftwareUpdates
    @Environment(\.openSettings) private var openSettings
    @State private var page: Page = .main
    enum Page { case main, group, audio, manual, about, savedGroups, timer }

    var body: some View {
        VStack(spacing: 0) {
            if page == .main { main }
            else {
                HStack {
                    Button { page = .main } label: { Image(systemName: "chevron.left").frame(width: 22, height: 24) }
                        .buttonStyle(.plain).help("Back").accessibilityLabel("Back")
                        .disabled(store.isBusy)
                    Text(pageTitle).font(.headline)
                    Spacer()
                    if store.isBusy { ProgressView().controlSize(.small) }
                }.padding(.bottom, 12)
                switch page {
                case .group: GroupView(store: store) { page = .main }
                case .audio: AudioSettingsView(store: store)
                case .manual: ManualConnectionView(store: store) { page = .main }
                case .about: about
                case .savedGroups: SavedGroupsPopover(store: store, keyboard: keyboard) { page = .main }
                case .timer: SleepTimerView(store: store)
                case .main: EmptyView()
                }
            }
            if let error = store.errorMessage {
                Divider().padding(.top, 10)
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.secondary)
                    Text(error).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button { store.errorMessage = nil } label: { Image(systemName: "xmark").font(.caption) }
                        .buttonStyle(.plain).accessibilityLabel("Dismiss message")
                }.padding(.top, 9)
            }
        }
        .padding(14)
        .frame(width: 344)
        .background(.regularMaterial)
        .onAppear { store.isVisible = true; Task { await store.refresh() } }
        .onDisappear { store.isVisible = false; store.isShowingGroups = false; store.isShowingAudio = false; page = .main }
        .onChange(of: page) { _, page in
            store.isShowingGroups = page == .group; store.isShowingAudio = page == .audio
        }
    }
    private var pageTitle: String {
        switch page { case .main: "Sound"; case .group: "Group Speakers"; case .audio: "Audio Settings"; case .manual: "Connect a Speaker"; case .about: "About Roomtone"; case .savedGroups: "Saved Groups"; case .timer: "Sleep Timer" }
    }
    private var main: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Sound").font(.headline)
                if store.isMock { Text("Preview").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                if store.isDiscovering { ProgressView().controlSize(.mini).help("Finding speakers") }
                settings
            }
            if store.household.rooms.isEmpty {
                emptyState
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(store.groupTitle).font(.subheadline).lineLimit(1)
                        Spacer()
                        if !store.isConnected { Text("Connecting…").font(.caption).foregroundStyle(.secondary) }
                    }
                    GroupVolumeView(store: store)
                }
                Divider()
                nowPlaying
                Divider()
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(store.orderedRooms) { room in
                            Button { store.select(room) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: room.symbol).font(.system(size: 20)).frame(width: 28)
                                        .foregroundStyle(room.id == store.selectedID ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(room.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                        Text(room.isReachable ? room.model : "Unavailable").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 2)
                                    if store.preferences.favoritesEnabled && store.preferences.favoriteRoomIDs.contains(room.id) {
                                        Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.secondary).accessibilityLabel("Favorite")
                                    }
                                    if room.id == store.selectedID { Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.accentColor) }
                                    else if store.currentMembers.contains(where: { $0.id == room.id }) { Image(systemName: "link").font(.caption).foregroundStyle(.tertiary) }
                                }
                                .padding(.horizontal, 7).padding(.vertical, 7)
                                .contentShape(RoundedRectangle(cornerRadius: 6))
                                .background(room.id == store.selectedID ? Color.primary.opacity(0.055) : .clear, in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain).disabled(store.isBusy)
                            .accessibilityLabel("\(room.name), \(room.model)")
                            .accessibilityAddTraits(room.id == store.selectedID ? .isSelected : [])
                            .help("\(room.name) · \(room.baseURL.host ?? "")")
                            .contextMenu {
                                if store.preferences.favoritesEnabled {
                                    Button(store.preferences.favoriteRoomIDs.contains(room.id) ? "Remove from Favorites" : "Add to Favorites", systemImage: "star") { store.toggleFavorite(room.id) }
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.automatic)
                .frame(height: min(CGFloat(store.household.rooms.count) * 49, 245))
                Divider()
                VStack(spacing: 2) {
                    navigationButton("Group Speakers…", symbol: "hifispeaker.2") { page = .group }
                    navigationButton("Audio Settings…", symbol: "slider.horizontal.3") { page = .audio }
                    if store.preferences.savedGroupsEnabled {
                        navigationButton("Saved Groups…", symbol: "bookmark") { page = .savedGroups }
                    }
                    if store.preferences.sleepTimerEnabled || store.sleepDeadline != nil {
                        navigationButton(store.sleepDeadline == nil ? "Sleep Timer…" : "Sleep Timer Is On…", symbol: "moon.zzz") { page = .timer }
                    }
                }.disabled(!store.isConnected || store.isBusy)
            }
        }
    }
    private var nowPlaying: some View {
        VStack(spacing: 9) {
            HStack(alignment: .center, spacing: 11) {
                ArtworkView(url: store.playback.track.artworkURL, source: store.playback.track.source)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.playback.track.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                    if !store.playback.track.artist.isEmpty { Text(store.playback.track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                    if !store.playback.track.album.isEmpty { Text(store.playback.track.album).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    if !store.playback.track.source.isEmpty { Text(store.playback.track.source).font(.system(size: 10, weight: .medium)).foregroundStyle(.tertiary).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 23) {
                transportButton(.previous, symbol: "backward.end.fill", label: "Previous track")
                primaryPlayback
                transportButton(.next, symbol: "forward.end.fill", label: "Next track")
            }.frame(maxWidth: .infinity)
        }
    }
    private var primaryPlayback: some View {
        let command = store.playback.primaryCommand
        return Button { store.playbackCommand(command) } label: {
            Image(systemName: command == .play ? "play.fill" : command == .stop ? "stop.fill" : "pause.fill")
                .font(.system(size: 17, weight: .semibold)).frame(width: 38, height: 32)
        }
        .modifier(PlaybackButtonMaterial())
        .disabled(!store.isConnected || store.isBusy || !store.playback.actions.contains(command))
        .accessibilityLabel(command.rawValue).help(command.rawValue)
    }
    private func transportButton(_ command: PlaybackCommand, symbol: String, label: String) -> some View {
        Button { store.playbackCommand(command) } label: { Image(systemName: symbol).font(.system(size: 15)).frame(width: 28, height: 28) }
            .buttonStyle(.plain).disabled(!store.isConnected || store.isBusy || !store.playback.actions.contains(command))
            .accessibilityLabel(label).help(label)
    }
    private func navigationButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) { Image(systemName: symbol).frame(width: 22); Text(title); Spacer(); Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                .padding(.vertical, 6).padding(.horizontal, 3).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "hifispeaker.2").font(.system(size: 30)).foregroundStyle(.secondary)
            Text(store.isDiscovering ? "Looking for your speakers…" : "Your speakers will appear here").font(.subheadline).fontWeight(.medium)
            Text("Connect to the same network as Sonos and allow Local Network access.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                Button("Try Again") { Task { await store.rediscover() } }.disabled(store.isDiscovering)
                Button("Connect by IP…") { page = .manual }
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 16)
    }
    private var settings: some View {
        Menu {
            Button("Settings…") { NSApplication.shared.activate(ignoringOtherApps: true); openSettings() }.keyboardShortcut(",")
            Divider()
            Button("Rediscover Speakers") { Task { await store.rediscover() } }.disabled(store.isDiscovering || store.isBusy)
            Button("Connect by IP Address…") { page = .manual }
            Button("Local Network Settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork") { NSWorkspace.shared.open(url) }
            }
            Divider()
            if updates.isConfigured {
                Button("Check for Updates…") { updates.checkForUpdates() }.disabled(!updates.canCheckForUpdates)
                Toggle("Check for Updates Automatically", isOn: Binding(get: { updates.automaticallyChecksForUpdates }, set: { updates.setAutomaticallyChecks($0) }))
                Toggle("Install Updates Automatically", isOn: Binding(get: { updates.automaticallyDownloadsUpdates }, set: { updates.setAutomaticallyInstalls($0) }))
                    .disabled(!updates.automaticallyChecksForUpdates)
                Divider()
            }
            Button("About Roomtone") { page = .about }
            Button("Quit Roomtone") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
        } label: { Image(systemName: "ellipsis.circle").font(.system(size: 16)).foregroundStyle(.secondary) }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("Roomtone settings").help("Roomtone settings")
    }
    private var about: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Roomtone", systemImage: "speaker.wave.2.fill").font(.title3).fontWeight(.semibold)
            Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")").font(.caption).foregroundStyle(.secondary)
            Text("A small controller for the speakers around you.").font(.subheadline)
            Text("Free and open source under the MIT licence. No account or analytics. Speaker control stays on your local network; artwork and optional updates use the internet.").font(.caption).foregroundStyle(.secondary)
            Link("Source Code & Contributions", destination: URL(string: "https://github.com/rileyloader7/roomtone")!).font(.caption)
            Text("Independent software. Not affiliated with Sonos, Inc.").font(.caption2).foregroundStyle(.tertiary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PlaybackButtonMaterial: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) { content.buttonStyle(.glass).buttonBorderShape(.capsule) }
        else { content.buttonStyle(.bordered).buttonBorderShape(.capsule) }
    }
}

struct GroupVolumeView: View {
    @Bindable var store: RoomtoneStore
    var body: some View {
        HStack(spacing: 9) {
            Button { store.toggleMute() } label: {
                Image(systemName: store.playback.muted ? "speaker.slash.fill" : "speaker.wave.1.fill").frame(width: 20, height: 24)
            }.buttonStyle(.plain).accessibilityLabel(store.playback.muted ? "Unmute group" : "Mute group")
                .help(store.playback.muted ? "Unmute" : "Mute")
            Slider(value: Binding(get: { Double(store.playback.volume) }, set: { store.setGroupVolume($0) }), in: 0...100, onEditingChanged: { store.groupVolumeEditing($0) })
                .accessibilityLabel("Group volume").accessibilityValue("\(store.playback.volume) percent")
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary).accessibilityHidden(true)
        }.disabled(!store.isConnected || store.isBusy || !store.playback.volumeChangeable)
    }
}

#if DEBUG
#Preview("Roomtone") {
    let store = RoomtoneStore.preview()
    RoomtonePopover(store: store, keyboard: KeyboardControls(store: store)).environmentObject(SoftwareUpdates(preview: true))
}
#endif
