import Foundation
import Testing
@testable import RoomtoneCore

@Suite("Update configuration") struct UpdateConfigurationTests {
    private let key = Data(repeating: 1, count: 32).base64EncodedString()
    @Test func acceptsSignedHTTPSFeed() {
        let config = UpdateConfiguration(feedURL: "https://github.com/rileyloader7/roomtone/releases/latest/download/appcast.xml", publicKey: key)
        #expect(config?.feedURL.host == "github.com")
    }
    @Test(arguments: ["", "http://example.com/feed.xml", "file:///tmp/feed.xml", "https://user:password@example.com/feed.xml", "https://example.com/feed.xml#fragment", "$(ROOMTONE_UPDATE_FEED_URL)"])
    func rejectsUnsafeOrUnconfiguredFeed(_ feed: String) { #expect(UpdateConfiguration(feedURL: feed, publicKey: key) == nil) }
    @Test(arguments: ["", "invalid", "$(ROOMTONE_UPDATE_PUBLIC_KEY)", Data(repeating: 0, count: 32).base64EncodedString(), Data(repeating: 1, count: 31).base64EncodedString()])
    func rejectsMissingOrInvalidKeys(_ key: String) { #expect(UpdateConfiguration(feedURL: "https://example.com/feed.xml", publicKey: key) == nil) }
}
