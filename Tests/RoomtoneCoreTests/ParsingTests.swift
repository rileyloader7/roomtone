import Foundation
import Testing
@testable import RoomtoneCore

@Suite("Discovery and XML") struct ParsingTests {
    @Test func ssdpAcceptsCaseInsensitiveHeadersAndDeduplicatableURL() throws {
        let response = "HTTP/1.1 200 OK\r\nLoCaTiOn: http://192.168.1.10:1400/xml/device_description.xml\r\nST: urn:schemas-upnp-org:device:ZonePlayer:1\r\n\r\n"
        #expect(SSDPDiscovery.location(from: response)?.host == "192.168.1.10")
        #expect(SSDPDiscovery.search.contains("MX: 2\r\n"))
        #expect(SSDPDiscovery.location(from: "NOTIFY * HTTP/1.1\r\nLOCATION: http://192.168.1.10:1400/a\r\n") == nil)
        #expect(SSDPDiscovery.location(from: "HTTP/1.1 200 OK\r\nLOCATION: file:///etc/passwd\r\n") == nil)
    }
    @Test(arguments: ["", "example.com", "127.0.0.1", "224.0.0.1", "192.168.1.999", "192.168.1.2:1400", "http://192.168.1.2", "192.168.1.2/path"])
    func invalidManualAddress(_ address: String) {
        #expect(throws: SonosError.invalidAddress) { try NetworkAddress.manualURL(address) }
    }
    @Test func manualAddress() throws {
        #expect(try NetworkAddress.manualURL(" 192.168.1.10 ").absoluteString == "http://192.168.1.10:1400/xml/device_description.xml")
    }
    @Test func topologyExcludesBondedDevicesAndResolvesCoordinator() throws {
        let household = try SonosXML.topology(Fixtures.topology, householdID: "home")
        #expect(household.speakers.count == 6)
        #expect(household.rooms.count == 3)
        #expect(household.rooms.contains { $0.name == "Living & Dining" })
        let kitchen = try #require(household.rooms.first { $0.id == "B" })
        #expect(try household.coordinator(for: kitchen).id == "A")
        #expect(household.members(of: kitchen).count == 2)
        #expect(!household.rooms.contains { ["SUB", "REAR", "RIGHT"].contains($0.id) })
    }
    @Test func descriptionUsesAdvertisedServicePaths() throws {
        let room = try SonosXML.device(Data(Fixtures.description(id: "A").utf8), location: Fixtures.base)
        #expect(room.id == "A")
        #expect(room.model == "Sonos One")
        #expect(room.endpoint(.topology).control.absoluteString == "http://192.168.1.10:1400/ZoneGroupTopology/Control")
        #expect(room.endpoint(.transport).control.absoluteString == "http://192.168.1.10:1400/MediaRenderer/AVTransport/Control")
    }
    @Test func nonSonosDescriptionRejected() {
        #expect(throws: SonosError.invalidDevice) { try SonosXML.device(Data("<root><manufacturer>Other</manufacturer><UDN>uuid:A</UDN></root>".utf8), location: Fixtures.base) }
    }
    @Test func metadataDecodesNamespacesEntitiesAndRelativeArtwork() {
        let track = SonosXML.track(metadata: Fixtures.metadata, uri: "x-sonos-spotify:track:abc", baseURL: Fixtures.base)
        #expect(track.title == "Salt & Sea 🌊")
        #expect(track.artist == "Artist & Friends")
        #expect(track.album == "Quiet Hours")
        #expect(track.source == "Spotify")
        #expect(track.artworkURL?.absoluteString == "http://192.168.1.10:1400/getaa?s=1&u=x")
    }
    @Test func metadataFallbacks() {
        let tv = SonosXML.track(metadata: "NOT_IMPLEMENTED", uri: "x-sonos-htastream:RINCON_A:spdif", baseURL: Fixtures.base)
        #expect(tv.title == "TV audio" && tv.isLiveInput && tv.source == "TV")
        let line = SonosXML.track(metadata: "", uri: "x-rincon-stream:A", baseURL: Fixtures.base)
        #expect(line.source == "Line-In" && line.isLiveInput)
        let empty = SonosXML.track(metadata: "bad xml", uri: "", baseURL: Fixtures.base)
        #expect(empty.title == "Nothing playing" && empty.artworkURL == nil)
    }
    @Test func radioStreamContentAndStation() {
        let track = SonosXML.track(metadata: "<DIDL-Lite><item><title>Station</title><streamContent>Live track</streamContent></item></DIDL-Lite>", uri: "x-sonosapi-stream:radio", transportMetadata: "<DIDL-Lite><item><title>Radio NZ</title></item></DIDL-Lite>", baseURL: Fixtures.base)
        #expect(track.title == "Live track" && track.artist == "Radio NZ" && track.source == "Radio")
    }
    @Test func externalEntitiesAndMalformedXMLRejected() {
        #expect(throws: SonosError.invalidXML) { try XML.parse("<!DOCTYPE foo [<!ENTITY x SYSTEM 'file:///etc/passwd'>]><foo>&x;</foo>") }
        #expect(throws: SonosError.invalidXML) { try XML.parse("<a><b></a>") }
        #expect(throws: SonosError.invalidXML) { try XML.parse(String(repeating: "<a>", count: 60) + String(repeating: "</a>", count: 60)) }
    }
    @Test func cdataIsPreserved() throws { #expect(try XML.parse("<title><![CDATA[A & B]]></title>").text == "A & B") }
}
