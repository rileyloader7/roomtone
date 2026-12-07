import Foundation
import Testing
@testable import RoomtoneCore

@Suite("SOAP and real provider with simulated speakers") struct ControlTests {
    @Test func soapEscapesArgumentsAndUsesProperService() throws {
        let request = SOAPClient.request(speaker: Fixtures.living, service: .transport, action: "SetAVTransportURI", arguments: [("InstanceID", "0"), ("CurrentURI", "x-rincon:A&<B>\"")])
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "SOAPACTION") == "\"urn:schemas-upnp-org:service:AVTransport:1#SetAVTransportURI\"")
        #expect(try XML.parse(request.httpBody!).value("CurrentURI") == "x-rincon:A&<B>\"")
    }
    @Test func discoverReadsCompleteTopologyAndHousehold() async throws {
        let client = SonosClient(transport: SimulatedTransport(), discovery: FixedDiscovery())
        let household = try await client.discover(manualHosts: [])
        #expect(household.rooms.count == 3)
        #expect(household.speakers.count == 6)
        #expect(household.rooms.allSatisfy { $0.householdID == "home" && $0.model == "Sonos One" })
    }
    @Test func manualDiscoveryFallback() async throws {
        let client = SonosClient(transport: SimulatedTransport(), discovery: FixedDiscovery(urls: []))
        #expect(try await client.discover(manualHosts: ["192.168.1.10"]).rooms.count == 3)
    }
    @Test func changedIPAddressReplacesOldEndpoint() async throws {
        let transport = SimulatedTransport(); let client = SonosClient(transport: transport, discovery: FixedDiscovery())
        let original = try await client.discover(manualHosts: [])
        await transport.updateTopology(Fixtures.topology.replacingOccurrences(of: "192.168.1.10", with: "192.168.1.30"))
        let updated = try await client.refreshTopology(from: original)
        #expect(updated.rooms.first { $0.id == "A" }?.baseURL.host == "192.168.1.30")
    }
    @Test func playbackAndCommandsUseCoordinator() async throws {
        let transport = SimulatedTransport(); let client = SonosClient(transport: transport)
        let coordinator = try Fixtures.household.coordinator(for: Fixtures.kitchen)
        let state = try await client.playback(for: coordinator)
        #expect(state.isPlaying && state.volume == 30)
        #expect(state.track.title == "Salt & Sea 🌊")
        #expect(state.actions.contains(.next))
        try await client.command(.pause, on: coordinator)
        #expect(try await !client.playback(for: coordinator).isPlaying)
        try await client.command(.play, on: coordinator)
        let records = await transport.records
        #expect(records.allSatisfy { $0.host == "192.168.1.10" })
        #expect(records.last { $0.action == "Play" }?.body?.value("Speed") == "1")
    }
    @Test func liveInputDisablesPlaybackActions() async throws {
        let transport = SimulatedTransport(); await transport.configure(uri: "x-sonos-htastream:A:spdif", metadata: "NOT_IMPLEMENTED")
        let client = SonosClient(transport: transport)
        let state = try await client.playback(for: Fixtures.living)
        #expect(state.track.source == "TV" && state.actions.isEmpty)
    }
    @Test func unavailableActionsStayDisabled() async throws {
        let transport = SimulatedTransport(); await transport.configure(faults: ["GetCurrentTransportActions"])
        let state = try await SonosClient(transport: transport).playback(for: Fixtures.living)
        #expect(state.actions.isEmpty)
    }
    @Test func individualVolumeGroupVolumeSnapshotAndMuteRequests() async throws {
        let transport = SimulatedTransport(); let client = SonosClient(transport: transport)
        try await client.snapshotGroupVolume(on: Fixtures.living)
        try await client.setGroupVolume(120, on: Fixtures.living)
        try await client.setGroupMute(true, on: Fixtures.living)
        try await client.setVolume(-5, on: Fixtures.kitchen)
        #expect(try await client.volume(for: Fixtures.kitchen) == 0)
        let records = await transport.records
        #expect(records.prefix(2).map(\.action) == ["SnapshotGroupVolume", "SetGroupVolume"])
        #expect(records[1].body?.value("DesiredVolume") == "100")
        #expect(records[1].body?.first("Channel") == nil)
        #expect(records[3].host == "192.168.1.11")
        #expect(records[3].body?.value("Channel") == "Master")
        #expect(try await client.playback(for: Fixtures.living).muted)
    }
    @Test func audioCapabilityProbeFallsBackToLegacySpeech() async throws {
        let transport = SimulatedTransport(); let client = SonosClient(transport: transport)
        let audio = try await client.audioSettings(for: Fixtures.living)
        #expect(audio.values[.bass] == 2 && audio.values[.treble] == -1)
        #expect(audio.speechEQType == "DialogLevel")
        try await client.setAudio(.nightSound, value: 1, settings: audio, on: Fixtures.living)
        let last = await transport.records.last
        #expect(last?.body?.value("EQType") == "NightMode")
        #expect(last?.body?.value("DesiredValue") == "1")
    }
    @Test func unsupportedAudioControlsAreOmitted() async throws {
        let transport = SimulatedTransport(); await transport.configure(faults: ["GetEQ", "GetBass"])
        let audio = try await SonosClient(transport: transport).audioSettings(for: Fixtures.living)
        #expect(audio.values[.nightSound] == nil && audio.values[.speechEnhancement] == nil && audio.values[.bass] == nil)
        #expect(audio.values[.treble] != nil)
    }
    @Test func ordinarySpeakerDoesNotExposeTheaterDefaults() async throws {
        let transport = SimulatedTransport()
        let audio = try await SonosClient(transport: transport).audioSettings(for: Fixtures.kitchen)
        #expect(audio.values[.nightSound] == nil && audio.values[.speechEnhancement] == nil)
        #expect(await !transport.records.contains { $0.action == "GetEQ" })
    }
    @Test func soapFaultIsNotMistakenForSuccess() async {
        let transport = SimulatedTransport(); await transport.configure(faults: ["Play"])
        await #expect(throws: SonosError.soap(401, "Unsupported action")) { try await SonosClient(transport: transport).command(.play, on: Fixtures.living) }
    }
}
