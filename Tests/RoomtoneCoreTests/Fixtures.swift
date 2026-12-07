import Foundation
@testable import RoomtoneCore

enum Fixtures {
    static let base = URL(string: "http://192.168.1.10:1400")!
    static let living = Speaker(id: "A", name: "Living Room", model: "Sonos Beam", baseURL: base, groupID: "A:1", coordinatorID: "A", householdID: "home")
    static let kitchen = Speaker(id: "B", name: "Kitchen", model: "Sonos One", baseURL: URL(string: "http://192.168.1.11:1400")!, groupID: "A:1", coordinatorID: "A", householdID: "home")
    static let bedroom = Speaker(id: "C", name: "Bedroom", model: "Sonos Era 100", baseURL: URL(string: "http://192.168.1.12:1400")!, groupID: "C:1", coordinatorID: "C", householdID: "home")
    static let household = Household(speakers: [living, kitchen, bedroom])
    static let topology = """
    <ZoneGroups>
      <ZoneGroup Coordinator="A" ID="A:1">
        <ZoneGroupMember UUID="A" ZoneName="Living &amp; Dining" Location="http://192.168.1.10:1400/xml/device_description.xml">
          <Satellite UUID="SUB" ZoneName="Sub" Location="http://192.168.1.20:1400/xml/device_description.xml"/>
          <Satellite UUID="REAR" ZoneName="Surround" Location="http://192.168.1.21:1400/xml/device_description.xml"/>
        </ZoneGroupMember>
        <ZoneGroupMember UUID="B" ZoneName="Kitchen" Location="http://192.168.1.11:1400/xml/device_description.xml"/>
        <ZoneGroupMember UUID="RIGHT" ZoneName="Kitchen" Invisible="1" Location="http://192.168.1.22:1400/xml/device_description.xml"/>
      </ZoneGroup>
      <ZoneGroup Coordinator="C" ID="C:1">
        <ZoneGroupMember UUID="C" ZoneName="Bedroom" Location="http://192.168.1.12:1400/xml/device_description.xml"/>
      </ZoneGroup>
    </ZoneGroups>
    """
    static let metadata = """
    <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/" xmlns:r="urn:schemas-rinconnetworks-com:metadata-1-0/">
    <item id="1"><dc:title>Salt &amp; Sea 🌊</dc:title><dc:creator>Artist &amp; Friends</dc:creator><upnp:album>Quiet Hours</upnp:album><upnp:albumArtURI>/getaa?s=1&amp;u=x</upnp:albumArtURI></item>
    </DIDL-Lite>
    """
    static func description(id: String) -> String {
        """
        <root><device><manufacturer>Sonos, Inc.</manufacturer><modelName>Sonos One</modelName><roomName>Room \(id)</roomName><UDN>uuid:\(id)</UDN><serviceList><service><serviceType>urn:schemas-upnp-org:service:ZoneGroupTopology:1</serviceType><controlURL>/ZoneGroupTopology/Control</controlURL><eventSubURL>/ZoneGroupTopology/Event</eventSubURL></service></serviceList></device></root>
        """
    }
    static func envelope(_ action: String, _ values: [String: String] = [:]) -> Data {
        let fields = values.sorted { $0.key < $1.key }.map { "<\($0.key)>\(XML.escape($0.value))</\($0.key)>" }.joined()
        return Data("<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\"><s:Body><u:\(action)Response xmlns:u=\"urn:test\">\(fields)</u:\(action)Response></s:Body></s:Envelope>".utf8)
    }
    static func fault(_ code: Int) -> Data {
        Data("<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\"><s:Body><s:Fault><faultstring>UPnPError</faultstring><detail><UPnPError><errorCode>\(code)</errorCode><errorDescription>Unsupported action</errorDescription></UPnPError></detail></s:Fault></s:Body></s:Envelope>".utf8)
    }
}

struct FixedDiscovery: SpeakerDiscovery {
    var urls: [URL] = [Fixtures.base.appendingPathComponent("xml/device_description.xml")]
    func locations() async throws -> [URL] { urls }
}

actor SimulatedTransport: HTTPTransport {
    struct Recorded: Sendable { let host: String; let action: String; let body: RoomtoneCore.XMLNode?; let request: URLRequest }
    var records: [Recorded] = []
    var topology = Fixtures.topology
    var volumes: [String: Int] = ["192.168.1.10": 40, "192.168.1.11": 20]
    var muted = false
    var state = "PLAYING"
    var uri = "x-sonos-spotify:track:123"
    var metadata = Fixtures.metadata
    var actions = "Play,Pause,Stop,Next,Previous"
    var faultActions: Set<String> = []
    var sleepDuration = ""
    var unavailableHosts = Set<String>()
    func setUnavailableHosts(_ hosts: Set<String>) { unavailableHosts = hosts }
    func setSleepDuration(_ duration: String) { sleepDuration = duration }
    func configure(uri: String? = nil, metadata: String? = nil, actions: String? = nil, faults: Set<String> = []) {
        if let uri { self.uri = uri }; if let metadata { self.metadata = metadata }; if let actions { self.actions = actions }; faultActions = faults
    }
    func updateTopology(_ topology: String) { self.topology = topology }
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let host = request.url!.host!
        if unavailableHosts.contains(host) { return HTTPResponse(data: Data(), status: 503) }
        if request.httpMethod == "GET" || request.httpMethod == nil {
            let last = Int(host.split(separator: ".").last!)!
            let id = [10: "A", 11: "B", 12: "C", 20: "SUB", 21: "REAR", 22: "RIGHT"][last] ?? "A"
            return HTTPResponse(data: Data(Fixtures.description(id: id).utf8))
        }
        let action = request.value(forHTTPHeaderField: "SOAPACTION")!.split(separator: "#").last!.replacingOccurrences(of: "\"", with: "")
        let body = request.httpBody.flatMap { try? XML.parse($0) }
        records.append(Recorded(host: host, action: action, body: body, request: request))
        if faultActions.contains(action) { return HTTPResponse(data: Fixtures.fault(401), status: 500) }
        var values: [String: String] = [:]
        switch action {
        case "GetZoneGroupState": values = ["ZoneGroupState": topology]
        case "GetHouseholdID": values = ["CurrentHouseholdID": "home"]
        case "GetTransportInfo": values = ["CurrentTransportState": state]
        case "GetPositionInfo": values = ["TrackMetaData": metadata, "TrackURI": uri]
        case "GetMediaInfo": values = ["CurrentURI": uri]
        case "GetCurrentTransportActions": values = ["Actions": actions]
        case "GetRemainingSleepTimerDuration": values = ["RemainingSleepTimerDuration": sleepDuration]
        case "ConfigureSleepTimer": sleepDuration = body!.value("NewSleepTimerDuration")
        case "GetGroupVolume": values = ["CurrentVolume": "30"]
        case "GetVolume": values = ["CurrentVolume": String(volumes[host] ?? 10)]
        case "SetVolume": volumes[host] = Int(body!.value("DesiredVolume"))
        case "GetGroupMute": values = ["CurrentMute": muted ? "1" : "0"]
        case "SetGroupMute": muted = body!.value("DesiredMute") == "1"
        case "Play": state = "PLAYING"
        case "Pause": state = "PAUSED_PLAYBACK"
        case "Stop": state = "STOPPED"
        case "GetBass": values = ["CurrentBass": "2"]
        case "GetTreble": values = ["CurrentTreble": "-1"]
        case "GetLoudness": values = ["CurrentLoudness": "1"]
        case "GetEQ":
            if body!.value("EQType") == "SpeechEnhanceEnabled" { return HTTPResponse(data: Fixtures.fault(402), status: 500) }
            values = ["CurrentValue": "0"]
        case "SetAVTransportURI", "BecomeCoordinatorOfStandaloneGroup", "DelegateGroupCoordinationTo":
            var household = try SonosXML.topology(topology, householdID: "home")
            guard let room = household.speakers.first(where: { $0.baseURL.host == host }) else { throw SonosError.invalidDevice }
            if action == "DelegateGroupCoordinationTo" {
                let successor = body!.value("NewCoordinator")
                for index in household.speakers.indices where household.speakers[index].groupID == room.groupID {
                    let target = household.speakers[index].id == room.id ? room.id : successor
                    household.speakers[index].coordinatorID = target; household.speakers[index].groupID = "\(target):1"
                }
            } else if let index = household.speakers.firstIndex(where: { $0.id == room.id }) {
                let target = action == "SetAVTransportURI" ? body!.value("CurrentURI").replacingOccurrences(of: "x-rincon:", with: "") : room.id
                household.speakers[index].coordinatorID = target; household.speakers[index].groupID = "\(target):1"
            }
            topology = Self.serialize(household)
        default: break
        }
        return HTTPResponse(data: Fixtures.envelope(action, values))
    }
    static func serialize(_ household: Household) -> String {
        let groups = Dictionary(grouping: household.speakers, by: \.groupID)
        return "<ZoneGroups>" + groups.keys.sorted().map { id in
            let rooms = groups[id]!
            return "<ZoneGroup Coordinator=\"\(rooms[0].coordinatorID)\" ID=\"\(id)\">" + rooms.map {
                "<ZoneGroupMember UUID=\"\($0.id)\" ZoneName=\"\(XML.escape($0.name))\" Invisible=\"\($0.isVisible ? "0" : "1")\" Location=\"\($0.baseURL)/xml/device_description.xml\"/>"
            }.joined() + "</ZoneGroup>"
        }.joined() + "</ZoneGroups>"
    }
}
