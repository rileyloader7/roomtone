import SwiftUI
import ServiceManagement
import RoomtoneCore

struct RoomtonePopover: View {
    @Bindable var store: RoomtoneStore
    var keyboard: KeyboardControls
    @EnvironmentObject private var updates: SoftwareUpdates
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Page = .main
    @State private var movingForward = true
    @State private var contentHeight: CGFloat?
    @State private var pageHeights: [Page: CGFloat] = [:]
    enum Page: Hashable, Sendable { case main, group, audio, manual, about, savedGroups, timer }

    init(store: RoomtoneStore, keyboard: KeyboardControls, initialPage: Page = .main) {
        self.store = store; self.keyboard = keyboard; _page = State(initialValue: initialPage)
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.bottom, 11)
            ZStack(alignment: .top) {
                pageContent
                    .fixedSize(horizontal: false, vertical: true)
                    .background {
                        GeometryReader { proxy in Color.clear.preference(key: PageHeightKey.self, value: [page: proxy.size.height]) }
                    }
                    .id(page)
                    .transition(pageTransition)
            }
            .frame(height: contentHeight, alignment: .top)
            .clipped()
            .onPreferenceChange(PageHeightKey.self) { heights in
                for (key, value) in heights where value > 0 { pageHeights[key] = value }
                guard let height = heights[page], height > 0, abs((contentHeight ?? 0) - height) > 0.5 else { return }
                if contentHeight == nil { contentHeight = height }
                else { withAnimation(navigationAnimation) { contentHeight = height } }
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
        .onDisappear { store.isVisible = false; store.isShowingGroups = false; store.isShowingAudio = false; page = .main; contentHeight = nil }
        .onChange(of: page) { _, page in
            store.isShowingGroups = page == .group; store.isShowingAudio = page == .audio
        }
    }
    private var navigationAnimation: Animation { .easeInOut(duration: reduceMotion ? 0.12 : 0.22) }
    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .offset(x: movingForward ? 22 : -22).combined(with: .opacity),
                           removal: .offset(x: movingForward ? -14 : 14).combined(with: .opacity))
    }
    private func navigate(to destination: Page) {
        guard !store.isBusy else { return }
        movingForward = destination != .main
        withAnimation(navigationAnimation) {
            page = destination
            if let height = pageHeights[destination] { contentHeight = height }
        }
    }
    private var header: some View {
        HStack(spacing: 7) {
            if page != .main {
                Button { navigate(to: .main) } label: { Image(systemName: "chevron.left").fontWeight(.semibold).frame(width: 22, height: 24) }
                    .buttonStyle(.plain).help("Back").accessibilityLabel("Back").disabled(store.isBusy)
            }
            Text(pageTitle).font(.headline).contentTransition(.opacity)
            if store.isMock { Text("Preview").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            if store.isBusy || store.isDiscovering { ProgressView().controlSize(.mini) }
            if page == .main { settings }
        }.frame(height: 24)
    }
    @ViewBuilder private var pageContent: some View {
        switch page {
        case .main: main
        case .group: GroupView(store: store) { navigate(to: .main) }
        case .audio: AudioSettingsView(store: store)
        case .manual: ManualConnectionView(store: store) { navigate(to: .main) }
        case .about: about
        case .savedGroups: SavedGroupsPopover(store: store, keyboard: keyboard) { navigate(to: .main) }
        case .timer: SleepTimerView(store: store)
        }
    }
    private var pageTitle: String {
        switch page { case .main: "Sound"; case .group: "Group Speakers"; case .audio: "Audio Settings"; case .manual: "Connect a Speaker"; case .about: "About Roomtone"; case .savedGroups: "Saved Groups"; case .timer: "Sleep Timer" }
    }
    private var main: some View {
        VStack(alignment: .leading, spacing: 11) {
            if store.household.rooms.isEmpty {
                emptyState
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(store.groupTitle).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(!store.isConnected ? "Connecting…" : store.currentMembers.count > 1 ? "All \(store.currentMembers.count) rooms" : "Volume")
                            .font(.caption).foregroundStyle(.secondary)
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
                .frame(height: min(CGFloat(store.household.rooms.count) * 49, store.preferences.largeArtwork ? 147 : 245))
                Divider()
                VStack(spacing: 2) {
                    navigationButton("Group Speakers…", symbol: "hifispeaker.2") { navigate(to: .group) }
                    navigationButton("Audio Settings…", symbol: "slider.horizontal.3") { navigate(to: .audio) }
                    if store.preferences.savedGroupsEnabled {
                        navigationButton("Saved Groups…", symbol: "bookmark") { navigate(to: .savedGroups) }
                    }
                    if store.preferences.sleepTimerEnabled || store.sleepDeadline != nil {
                        navigationButton(store.sleepDeadline == nil ? "Sleep Timer…" : "Sleep Timer Is On…", symbol: "moon.zzz") { navigate(to: .timer) }
                    }
                }.disabled(!store.isConnected || store.isBusy)
            }
        }
    }
    private var nowPlaying: some View {
        VStack(spacing: 9) {
            if store.preferences.largeArtwork {
                VStack(spacing: 10) {
                    ArtworkView(url: store.playback.track.artworkURL, source: store.playback.track.source, size: 176)
                    trackDetails(centered: true)
                }.frame(maxWidth: .infinity).padding(.top, 3)
            } else {
                HStack(alignment: .center, spacing: 11) {
                    ArtworkView(url: store.playback.track.artworkURL, source: store.playback.track.source)
                    trackDetails(centered: false)
                }
            }
            HStack(spacing: 23) {
                transportButton(.previous, symbol: "backward.end.fill", label: "Previous track")
                primaryPlayback
                transportButton(.next, symbol: "forward.end.fill", label: "Next track")
            }.frame(maxWidth: .infinity)
        }
        .animation(navigationAnimation, value: store.preferences.largeArtwork)
    }
    private func trackDetails(centered: Bool) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: 2) {
                    Text(store.playback.track.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                    if !store.playback.track.artist.isEmpty { Text(store.playback.track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                    if !store.playback.track.album.isEmpty { Text(store.playback.track.album).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    if !store.playback.track.source.isEmpty { Text(store.playback.track.source).font(.system(size: 10, weight: .medium)).foregroundStyle(.tertiary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        .multilineTextAlignment(centered ? .center : .leading)
        .accessibilityElement(children: .combine)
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
                Button("Connect by IP…") { navigate(to: .manual) }
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 16)
    }
    private var settings: some View {
        Menu {
            Button("Settings…") { NSApplication.shared.activate(ignoringOtherApps: true); openSettings() }.keyboardShortcut(",")
            Toggle("Larger Album Artwork", isOn: $store.preferences.largeArtwork)
            Divider()
            Button("Rediscover Speakers") { Task { await store.rediscover() } }.disabled(store.isDiscovering || store.isBusy)
            Button("Connect by IP Address…") { navigate(to: .manual) }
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
            Button("About Roomtone") { navigate(to: .about) }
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

private struct PageHeightKey: PreferenceKey {
    static let defaultValue: [RoomtonePopover.Page: CGFloat] = [:]
    static func reduce(value: inout [RoomtonePopover.Page: CGFloat], nextValue: () -> [RoomtonePopover.Page: CGFloat]) { value.merge(nextValue(), uniquingKeysWith: { _, latest in latest }) }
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
            Text("\(store.playback.volume)%").font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 32, alignment: .trailing)
        }.disabled(!store.isConnected || store.isBusy || !store.playback.volumeChangeable)
            .help(store.currentMembers.count > 1 ? "Changes every room in the current group using Sonos’s group controls. Volume limits can change the balance." : "Changes this room’s volume.")
    }
}

#if DEBUG
#Preview("Roomtone") {
    let store = RoomtoneStore.preview()
    RoomtonePopover(store: store, keyboard: KeyboardControls(store: store)).environmentObject(SoftwareUpdates(preview: true))
}
#endif
