import AppKit
import Carbon
import MediaPlayer
import Observation
import SwiftUI
import RoomtoneCore

@MainActor @Observable final class KeyboardControls {
    private(set) var registrationErrors: [String] = []
    @ObservationIgnored private weak var store: RoomtoneStore?
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private var references: [EventHotKeyRef] = []
    @ObservationIgnored private var commands: [UInt32: ShortcutTarget] = [:]
    @ObservationIgnored private var lastPreferences: RoomtonePreferences?
    @ObservationIgnored private var suspended = false
    @ObservationIgnored private var remoteTargets: [(MPRemoteCommand, Any)] = []
    @ObservationIgnored private var mediaSignature: MediaSnapshot?
    @ObservationIgnored private let mediaGate = MediaGate()
    private static weak var active: KeyboardControls?
    private enum ShortcutTarget { case action(ControlAction), group(UUID) }

    init(store: RoomtoneStore) {
        self.store = store
        guard !store.isMock else { return }
        Self.active = self
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                               MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x52544F4E else { return OSStatus(eventNotHandledErr) }
            let id = key.id
            Task { @MainActor in KeyboardControls.active?.trigger(id) }
            return noErr
        }, 1, &type, nil, &handler)
        if result != noErr { registrationErrors = ["macOS could not install the shortcut handler (\(result))."] }
        observe()
    }

    func suspend(_ value: Bool) {
        suspended = value; lastPreferences = nil
        if let store { configureHotkeys(store.preferences) }
    }

    private func observe() {
        guard let store else { return }
        withObservationTracking {
            let preferences = store.preferences
            let playback = store.playback
            let connected = store.isConnected
            let busy = store.isBusy
            let title = store.groupTitle
            configureHotkeys(preferences)
            configureMedia(preferences, playback: playback, connected: connected, busy: busy, title: title)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func configureHotkeys(_ preferences: RoomtonePreferences) {
        guard preferences != lastPreferences else { return }
        lastPreferences = preferences
        references.forEach { UnregisterEventHotKey($0) }; references.removeAll(); commands.removeAll()
        registrationErrors = []
        guard preferences.keyboardEnabled, !suspended, store?.isMock == false, handler != nil else { return }
        var bindings: [(String, Hotkey, ShortcutTarget)] = ControlAction.allCases.compactMap { action in
            preferences.hotkeys[action.rawValue].map { (action.title, $0, .action(action)) }
        }
        if preferences.savedGroupsEnabled {
            bindings += preferences.groups.compactMap { group in group.shortcut.map { (group.name, $0, .group(group.id)) } }
        }
        for (index, binding) in bindings.enumerated() {
            let (name, key, target) = binding
            guard key.isValid else { registrationErrors.append("\(name): choose a valid shortcut."); continue }
            var flags: UInt32 = 0
            if key.modifiers.contains(.command) { flags |= UInt32(cmdKey) }
            if key.modifiers.contains(.option) { flags |= UInt32(optionKey) }
            if key.modifiers.contains(.control) { flags |= UInt32(controlKey) }
            if key.modifiers.contains(.shift) { flags |= UInt32(shiftKey) }
            let id = UInt32(index + 1)
            var reference: EventHotKeyRef?
            let result = RegisterEventHotKey(UInt32(key.keyCode), flags, EventHotKeyID(signature: 0x52544F4E, id: id), GetApplicationEventTarget(), 0, &reference)
            if result == noErr, let reference { references.append(reference); commands[id] = target }
            else { registrationErrors.append("\(name): \(key.label) is unavailable or already used by another app. Choose a different shortcut.") }
        }
    }

    private func trigger(_ id: UInt32) {
        guard !suspended, let store, store.preferences.keyboardEnabled, let target = commands[id] else { return }
        Task {
            switch target {
            case .action(let action): await store.performKeyboard(action)
            case .group(let id):
                do { try await store.applyPreset(id) } catch { store.errorMessage = error.localizedDescription }
            }
        }
    }

    private func configureMedia(_ preferences: RoomtonePreferences, playback: Playback, connected: Bool, busy: Bool, title: String) {
        let enabled = preferences.mediaKeysEnabled && connected
        let supported = playback.actions
        var allowed = Set<MediaAction>()
        if enabled && !busy {
            if preferences.mediaPlayPause {
                if supported.contains(playback.primaryCommand) { allowed.insert(.toggle) }
                if supported.contains(.play) { allowed.insert(.play) }
                if supported.contains(.pause) { allowed.insert(.pause) }
                if supported.contains(.stop) { allowed.insert(.stop) }
            }
            if preferences.mediaNext && supported.contains(.next) { allowed.insert(.next) }
            if preferences.mediaPrevious && supported.contains(.previous) { allowed.insert(.previous) }
        }
        mediaGate.update(allowed)
        if enabled && remoteTargets.isEmpty {
            let center = MPRemoteCommandCenter.shared()
            let bindings: [(MPRemoteCommand, MediaAction)] = [
                (center.togglePlayPauseCommand, .toggle), (center.playCommand, .play), (center.pauseCommand, .pause),
                (center.stopCommand, .stop), (center.nextTrackCommand, .next), (center.previousTrackCommand, .previous)
            ]
            for (command, action) in bindings {
                let gate = mediaGate
                let target = command.addTarget { [weak store] _ in
                    guard gate.accepts(action) else { return .noActionableNowPlayingItem }
                    Task { @MainActor in
                        guard let store, store.preferences.mediaKeysEnabled else { return }
                        switch action {
                        case .next: guard store.preferences.mediaNext else { return }
                        case .previous: guard store.preferences.mediaPrevious else { return }
                        default: guard store.preferences.mediaPlayPause else { return }
                        }
                        do { try await store.execute(action.request) }
                        catch { store.errorMessage = error.localizedDescription }
                    }
                    return .success
                }
                remoteTargets.append((command, target))
            }
        }
        if enabled {
            let center = MPRemoteCommandCenter.shared()
            center.togglePlayPauseCommand.isEnabled = allowed.contains(.toggle)
            center.playCommand.isEnabled = allowed.contains(.play)
            center.pauseCommand.isEnabled = allowed.contains(.pause)
            center.stopCommand.isEnabled = allowed.contains(.stop)
            center.nextTrackCommand.isEnabled = allowed.contains(.next)
            center.previousTrackCommand.isEnabled = allowed.contains(.previous)
        } else if !remoteTargets.isEmpty {
            for (command, target) in remoteTargets { command.removeTarget(target); command.isEnabled = false }
            remoteTargets.removeAll()
        }
        let signature = MediaSnapshot(enabled: enabled, track: playback.track, playing: playback.isPlaying, title: title)
        guard signature != mediaSignature else { return }
        let wasEnabled = mediaSignature?.enabled == true
        mediaSignature = signature
        let info = MPNowPlayingInfoCenter.default()
        if enabled {
            info.nowPlayingInfo = [MPMediaItemPropertyTitle: playback.track.title,
                                   MPMediaItemPropertyArtist: playback.track.artist.isEmpty ? title : playback.track.artist,
                                   MPMediaItemPropertyAlbumTitle: playback.track.album,
                                   MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
                                   MPNowPlayingInfoPropertyIsLiveStream: playback.track.isLiveInput]
            info.playbackState = playback.isPlaying ? .playing : .paused
        } else if wasEnabled { info.playbackState = .stopped; info.nowPlayingInfo = nil }
    }
}

private struct MediaSnapshot: Equatable {
    let enabled: Bool
    let track: Track
    let playing: Bool
    let title: String
}
private enum MediaAction: Sendable { case toggle, play, pause, stop, next, previous
    var request: RoomRequest {
        switch self {
        case .toggle: .togglePlayback
        case .play: .command(.play)
        case .pause: .command(.pause)
        case .stop: .command(.stop)
        case .next: .command(.next)
        case .previous: .command(.previous)
        }
    }
}
/// MediaPlayer invokes handlers on its own queue. Only this small value snapshot
/// crosses that boundary; all app state and network work remain on MainActor.
private final class MediaGate: @unchecked Sendable {
    private let lock = NSLock()
    private var actions = Set<MediaAction>()
    func update(_ value: Set<MediaAction>) { lock.withLock { actions = value } }
    func accepts(_ action: MediaAction) -> Bool { lock.withLock { actions.contains(action) } }
}

struct ShortcutRecorder: NSViewRepresentable {
    var shortcut: Hotkey?
    var label: String
    var onChange: (Hotkey?) -> Void
    var onRecording: (Bool) -> Void
    func makeNSView(context: Context) -> RecorderButton { RecorderButton() }
    func updateNSView(_ button: RecorderButton, context: Context) {
        button.shortcut = shortcut; button.onChange = onChange; button.onRecording = onRecording
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityLabel("\(label) shortcut, \(shortcut?.label ?? "not assigned")")
        button.updateTitle()
    }
    static func dismantleNSView(_ button: RecorderButton, coordinator: ()) { button.finish() }

    final class RecorderButton: NSButton {
        var shortcut: Hotkey?
        var onChange: ((Hotkey?) -> Void)?
        var onRecording: ((Bool) -> Void)?
        private var recording = false
        override var acceptsFirstResponder: Bool { true }
        init() {
            super.init(frame: .zero); bezelStyle = .rounded; target = self; action = #selector(begin)
            toolTip = "Click, then press a shortcut. Escape cancels; Delete clears."
        }
        required init?(coder: NSCoder) { nil }
        func updateTitle() { title = recording ? "Type shortcut…" : shortcut?.label ?? "Record Shortcut" }
        @objc private func begin() {
            recording = true; onRecording?(true); window?.makeFirstResponder(self); updateTitle()
        }
        func finish() {
            if recording { recording = false; onRecording?(false); updateTitle() }
        }
        override func resignFirstResponder() -> Bool { finish(); return super.resignFirstResponder() }
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard recording else { return super.performKeyEquivalent(with: event) }
            keyDown(with: event); return true
        }
        override func keyDown(with event: NSEvent) {
            guard recording else { super.keyDown(with: event); return }
            if event.keyCode == 53 { finish(); return }
            if event.keyCode == 51 || event.keyCode == 117 { onChange?(nil); finish(); return }
            var modifiers: ShortcutModifiers = []
            if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
            if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
            if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
            if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
            let functionCodes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
            let labels: [UInt16: String] = [49: "Space", 36: "Return", 48: "Tab", 123: "←", 124: "→", 125: "↓", 126: "↑"]
            let name = functionCodes.firstIndex(of: event.keyCode).map { "F\($0 + 1)" }
                ?? labels[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "Key \(event.keyCode)"
            onChange?(Hotkey(keyCode: event.keyCode, modifiers: modifiers, keyLabel: name)); finish()
        }
    }
}
