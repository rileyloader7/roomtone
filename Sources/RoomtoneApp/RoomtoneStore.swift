import AppKit
import Network
import Observation
import ServiceManagement
import RoomtoneCore

@MainActor @Observable final class RoomtoneStore {
    var household = Household()
    var selectedID: String?
    var playback = Playback()
    var audio = AudioSettings()
    var roomVolumes: [String: Int] = [:]
    var isDiscovering = false
    var isConnected = false
    var isBusy = false
    var isAudioLoading = false
    var errorMessage: String?
    var isVisible = false
    var isShowingGroups = false
    var isShowingAudio = false
    var rememberRoom: Bool { didSet { defaults.set(rememberRoom, forKey: "rememberRoom"); persistSelection() } }
    var launchAtLogin = SMAppService.mainApp.status == .enabled
    var loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval
    let isMock: Bool
    @ObservationIgnored private let provider: any SonosProvider
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let events: SonosEvents?
    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var eventSignature = ""
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var sleeping = false
    @ObservationIgnored private var lastDiscovery = Date.distantPast
    @ObservationIgnored private var lastTopology = Date.distantPast
    @ObservationIgnored private var lastAudio = Date.distantPast
    @ObservationIgnored private var volumeRevision: UInt64 = 0
    @ObservationIgnored private var selectionRevision: UInt64 = 0
    @ObservationIgnored private var writers: [String: LatestValueWriter] = [:]
    @ObservationIgnored private var groupGesture: GroupVolumeGesture?
    @ObservationIgnored private var groupEditing = false
    @ObservationIgnored private var mutePending = false

    init(provider: any SonosProvider = SonosClient(), defaults: UserDefaults = .standard, isMock: Bool = false) {
        self.provider = provider; self.defaults = defaults; self.isMock = isMock
        events = isMock ? nil : SonosEvents()
        rememberRoom = defaults.object(forKey: "rememberRoom") as? Bool ?? true
        selectedID = rememberRoom ? defaults.string(forKey: "selectedRoom") : nil
    }
    var selectedRoom: Speaker? { household.rooms.first { $0.id == selectedID } }
    var coordinator: Speaker? { selectedRoom.flatMap { try? household.coordinator(for: $0) } }
    var currentMembers: [Speaker] { selectedRoom.map { household.members(of: $0) } ?? [] }
    var groupTitle: String {
        guard let room = selectedRoom else { return "Roomtone" }
        return currentMembers.count > 1 ? "\(room.name) + \(currentMembers.count - 1)" : room.name
    }
    var hasPendingWrites: Bool { writers.values.contains { $0.isBusy } }
    private var manualHosts: [String] { defaults.stringArray(forKey: "manualHosts") ?? [] }

    func start() {
        guard !started else { return }; started = true
        if !isMock {
            let monitor = NWPathMonitor(); self.monitor = monitor
            monitor.pathUpdateHandler = { [weak self] path in
                let available = path.status == .satisfied
                Task { @MainActor in
                    guard let self else { return }
                    if available { self.lastDiscovery = .distantPast; self.eventSignature = "" }
                    else { self.isConnected = false; self.errorMessage = "Connect to Wi-Fi or Ethernet to find your speakers." }
                }
            }
            monitor.start(queue: DispatchQueue(label: "app.roomtone.network"))
            let center = NSWorkspace.shared.notificationCenter
            observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.sleeping = true; self?.isConnected = false
                    await self?.events?.stop()
                }
            })
            observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.sleeping = false; self?.lastDiscovery = .distantPast; self?.eventSignature = ""
                    await self?.rediscover()
                }
            })
        }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if !sleeping {
                    if Date().timeIntervalSince(lastDiscovery) > (household.rooms.isEmpty ? 25 : 60) { await rediscover() }
                    else { await refresh() }
                }
                do { try await Task.sleep(for: .seconds(isVisible ? 2 : 8)) } catch { return }
            }
        }
    }

    func rediscover(addHost: String? = nil) async {
        guard !isDiscovering, !isBusy else { return }
        isDiscovering = true; defer { isDiscovering = false }
        lastDiscovery = Date()
        do {
            var hosts = manualHosts
            if let addHost {
                _ = try NetworkAddress.manualURL(addHost)
                if !hosts.contains(addHost) { hosts.append(addHost) }
            }
            let discovered = try await provider.discover(manualHosts: hosts)
            household = discovered
            if let addHost {
                guard discovered.speakers.contains(where: { $0.baseURL.host == addHost }) else { throw SonosError.invalidDevice }
                defaults.set(hosts, forKey: "manualHosts")
            }
            reconcileSelection(); errorMessage = nil; eventSignature = ""
            await refresh(forceTopology: false)
        } catch is CancellationError { }
        catch { isConnected = false; errorMessage = error.localizedDescription }
    }

    private func reconcileSelection() {
        if selectedRoom == nil {
            selectedID = household.rooms.first(where: \.isReachable)?.id ?? household.rooms.first?.id
            selectionRevision &+= 1; playback = Playback(); roomVolumes = [:]; audio = AudioSettings()
        }
        persistSelection()
    }
    private func persistSelection() {
        if rememberRoom { defaults.set(selectedID, forKey: "selectedRoom") }
        else { defaults.removeObject(forKey: "selectedRoom") }
    }
    func select(_ room: Speaker) {
        guard !isBusy, selectedID != room.id else { return }
        selectedID = room.id; selectionRevision &+= 1; playback = Playback(); audio = AudioSettings()
        groupGesture = nil; groupEditing = false; isConnected = false; eventSignature = ""
        persistSelection()
        Task { await refresh() }
    }

    func refresh(forceTopology: Bool = false) async {
        guard !refreshing, !sleeping, !isBusy else { return }
        refreshing = true; defer { refreshing = false }
        do {
            if !household.speakers.isEmpty && (forceTopology || Date().timeIntervalSince(lastTopology) > 15) && !hasPendingWrites && !groupEditing {
                household = try await provider.refreshTopology(from: household)
                lastTopology = Date(); reconcileSelection()
            }
            guard let room = selectedRoom, let coordinator else { return }
            let revision = selectionRevision; let volumeToken = volumeRevision
            let fresh = try await provider.playback(for: coordinator)
            guard selectedID == room.id, selectionRevision == revision else { return }
            var updated = fresh
            if hasPendingWrites || groupEditing || volumeRevision != volumeToken { updated.volume = playback.volume }
            if mutePending { updated.muted = playback.muted }
            playback = updated; isConnected = true
            // A successful read recovers connection errors without hiding failures
            // from explicit actions; those remain until dismissed by the user.
            updateEvents(room: room, coordinator: coordinator)
            if isShowingGroups { await refreshRoomVolumes() }
            if isShowingAudio && Date().timeIntervalSince(lastAudio) > 5 && !hasPendingWrites { await loadAudio() }
        } catch is CancellationError { }
        catch { isConnected = false; errorMessage = error.localizedDescription; eventSignature = "" }
    }

    private func updateEvents(room: Speaker, coordinator: Speaker) {
        guard let events else { return }
        let signature = "\(room.id)|\(room.baseURL)|\(coordinator.id)|\(coordinator.baseURL)|\(room.groupID)"
        guard signature != eventSignature else { return }
        eventSignature = signature
        watchTask?.cancel()
        watchTask = Task { [weak self] in
            await events.watch(room: room, coordinator: coordinator) { [weak self] in
                await self?.receivedEvent()
            }
        }
    }
    private func receivedEvent() {
        guard eventTask == nil else { return }
        eventTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard let self else { return }
            eventTask = nil
            await refresh(forceTopology: Date().timeIntervalSince(lastTopology) > 2)
        }
    }

    func playbackCommand(_ command: PlaybackCommand) {
        guard isConnected, !isBusy, playback.actions.contains(command), let coordinator else { return }
        isBusy = true
        Task {
            do { try await provider.command(command, on: coordinator) }
            catch { errorMessage = error.localizedDescription }
            isBusy = false; await refresh()
        }
    }
    func toggleMute() {
        guard isConnected, !mutePending, let coordinator else { return }
        let desired = !playback.muted; playback.muted = desired; mutePending = true
        Task {
            do { try await provider.setGroupMute(desired, on: coordinator) }
            catch { playback.muted = !desired; errorMessage = error.localizedDescription }
            mutePending = false; await refresh()
        }
    }

    func groupVolumeEditing(_ editing: Bool) {
        groupEditing = editing
        if editing { groupGesture = nil }
        else {
            Task {
                let writer = coordinator.flatMap { writers["group:\($0.id)"] }
                await writer?.finish()
                if !groupEditing { groupGesture = nil }
                await refresh()
            }
        }
    }
    func setGroupVolume(_ value: Double) {
        guard isConnected, let coordinator else { return }
        let level = Int(value.rounded()); playback.volume = level; volumeRevision &+= 1
        let key = "group:\(coordinator.id)"
        if groupGesture == nil { groupGesture = GroupVolumeGesture(provider: provider, coordinator: coordinator) }
        let gesture = groupGesture!
        if writers[key]?.isBusy != true {
            writers[key] = LatestValueWriter(write: { value in try await gesture.set(value) }, onError: { [weak self] error in
                self?.errorMessage = error.localizedDescription
            }, onIdle: { [weak self] in
                guard let self else { return }
                if !groupEditing { groupGesture = nil }
            })
        }
        writers[key]?.submit(level)
    }
    func setRoomVolume(_ value: Double, room: Speaker) {
        let level = Int(value.rounded()); roomVolumes[room.id] = level; volumeRevision &+= 1
        let key = "room:\(room.id)"
        if writers[key]?.isBusy != true {
            writers[key] = LatestValueWriter(write: { [provider] value in try await provider.setVolume(value, on: room) }, onError: { [weak self] error in
                self?.errorMessage = error.localizedDescription
            })
        }
        writers[key]?.submit(level)
    }
    func refreshRoomVolumes() async {
        let rooms = household.rooms
        let revision = volumeRevision
        await withTaskGroup(of: (String, Int?).self) { group in
            for room in rooms where room.isReachable {
                group.addTask { [provider] in (room.id, try? await provider.volume(for: room)) }
            }
            for await (id, value) in group {
                if writers["room:\(id)"]?.isBusy != true && revision == volumeRevision { roomVolumes[id] = value }
            }
        }
    }
    func applyGroup(_ memberIDs: Set<String>) async -> Bool {
        guard let anchor = selectedRoom, !isBusy else { return false }
        isBusy = true
        var succeeded = false
        do {
            for writer in writers.values { await writer.finish() }
            groupGesture = nil
            try await provider.regroup(household: household, anchor: anchor, memberIDs: memberIDs)
            if !memberIDs.contains(anchor.id) { selectedID = memberIDs.sorted().first; selectionRevision &+= 1 }
            succeeded = true
        } catch { errorMessage = "\(error.localizedDescription) The rooms below will refresh to their actual state." }
        isBusy = false; lastTopology = .distantPast; eventSignature = ""
        await refresh(forceTopology: true)
        return succeeded
    }

    func loadAudio() async {
        guard let room = selectedRoom, !isAudioLoading else { return }
        isAudioLoading = true; defer { isAudioLoading = false }
        let revision = volumeRevision
        do {
            let result = try await provider.audioSettings(for: room)
            if selectedID == room.id && revision == volumeRevision && !hasPendingWrites { audio = result; lastAudio = Date() }
        } catch { errorMessage = error.localizedDescription }
    }
    func setAudio(_ setting: AudioSetting, value: Int) {
        guard let room = selectedRoom, audio.values[setting] != nil else { return }
        audio.values[setting] = value
        volumeRevision &+= 1
        let key = "audio:\(room.id):\(setting.rawValue)"
        let settings = audio
        if writers[key]?.isBusy != true {
            writers[key] = LatestValueWriter(interval: .milliseconds(180), write: { [provider] value in
                try await provider.setAudio(setting, value: value, settings: settings, on: room)
            }, onError: { [weak self] error in self?.errorMessage = error.localizedDescription })
        }
        writers[key]?.submit(value)
    }
    func resetEqualizer() async {
        guard let room = selectedRoom, !isBusy else { return }
        isBusy = true
        do {
            for writer in writers.values { await writer.finish() }
            for (setting, value) in [(AudioSetting.bass, 0), (.treble, 0), (.loudness, 1)] where audio.values[setting] != nil {
                try await provider.setAudio(setting, value: value, settings: audio, on: room)
            }
        } catch { errorMessage = error.localizedDescription }
        isBusy = false; await loadAudio()
    }
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { errorMessage = "Couldn’t update Launch at Login: \(error.localizedDescription)" }
        launchAtLogin = SMAppService.mainApp.status == .enabled
        loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval
    }
}

private actor GroupVolumeGesture {
    let provider: any SonosProvider
    let coordinator: Speaker
    var snapped = false
    init(provider: any SonosProvider, coordinator: Speaker) { self.provider = provider; self.coordinator = coordinator }
    func set(_ value: Int) async throws {
        if !snapped { try await provider.snapshotGroupVolume(on: coordinator); snapped = true }
        try await provider.setGroupVolume(value, on: coordinator)
    }
}
