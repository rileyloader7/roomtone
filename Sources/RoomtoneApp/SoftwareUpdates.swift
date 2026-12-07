import AppKit
import Combine
import Sparkle
import RoomtoneCore

@MainActor final class SoftwareUpdates: ObservableObject {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false
    @Published private(set) var automaticallyDownloadsUpdates = false
    private var controller: SPUStandardUpdaterController?
    private var observations = Set<AnyCancellable>()
    var isConfigured: Bool { controller != nil }

    init(preview: Bool = false, bundle: Bundle = .main) {
        guard !preview,
              UpdateConfiguration(feedURL: bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? "",
                                  publicKey: bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? "") != nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        let updater = controller.updater
        updater.publisher(for: \.canCheckForUpdates).receive(on: RunLoop.main)
            .sink { [weak self] value in self?.canCheckForUpdates = value }.store(in: &observations)
        updater.publisher(for: \.automaticallyChecksForUpdates).receive(on: RunLoop.main)
            .sink { [weak self] value in self?.automaticallyChecksForUpdates = value }.store(in: &observations)
        updater.publisher(for: \.automaticallyDownloadsUpdates).receive(on: RunLoop.main)
            .sink { [weak self] value in self?.automaticallyDownloadsUpdates = value }.store(in: &observations)
        controller.startUpdater()
    }
    func checkForUpdates() {
        guard canCheckForUpdates else { return }
        NSApplication.shared.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
    func setAutomaticallyChecks(_ enabled: Bool) {
        controller?.updater.automaticallyChecksForUpdates = enabled
    }
    func setAutomaticallyInstalls(_ enabled: Bool) {
        controller?.updater.automaticallyDownloadsUpdates = enabled
    }
}
