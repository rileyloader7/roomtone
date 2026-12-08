#if DEBUG
import Foundation
import RoomtoneCore

extension RoomtoneStore {
    static func preview() -> RoomtoneStore {
        let store = RoomtoneStore(provider: MockSonosProvider(), defaults: UserDefaults(suiteName: "io.github.rileyloader7.Roomtone.preview")!, isMock: true)
        store.household = Household(speakers: MockSonosProvider.rooms)
        store.selectedID = "living"; store.playback = MockSonosProvider.initialPlayback; store.isConnected = true
        return store
    }
}
#endif
