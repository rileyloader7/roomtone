import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct XMLNode: Sendable, Equatable {
    public let name: String
    public var attributes: [String: String]
    public var text: String = ""
    public var children: [XMLNode] = []
    public func first(_ name: String) -> XMLNode? {
        if self.name == name { return self }
        for child in children { if let found = child.first(name) { return found } }
        return nil
    }
    public func all(_ name: String) -> [XMLNode] {
        (self.name == name ? [self] : []) + children.flatMap { $0.all(name) }
    }
    public func value(_ name: String) -> String { first(name)?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
}

public enum XML {
    public static func parse(_ data: Data) throws -> XMLNode {
        guard data.count <= 2_097_152 else { throw SonosError.invalidXML }
        // UPnP has no use for DTDs. Reject them before invoking the parser.
        guard let source = String(data: data, encoding: .utf8),
              source.range(of: "<!DOCTYPE", options: .caseInsensitive) == nil else { throw SonosError.invalidXML }
        let delegate = TreeParser()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), let root = delegate.root, !delegate.invalid else { throw SonosError.invalidXML }
        return root
    }
    public static func parse(_ string: String) throws -> XMLNode { try parse(Data(string.utf8)) }
    public static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

private final class TreeParser: NSObject, XMLParserDelegate {
    var stack: [XMLNode] = []
    var root: XMLNode?
    var invalid = false
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        guard stack.count < 48 else { invalid = true; parser.abortParsing(); return }
        stack.append(XMLNode(name: elementName.split(separator: ":").last.map(String.init) ?? elementName, attributes: attributeDict))
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if !stack.isEmpty { stack[stack.count - 1].text += string }
    }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8), !stack.isEmpty { stack[stack.count - 1].text += text }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard let node = stack.popLast() else { return }
        if stack.isEmpty { root = node } else { stack[stack.count - 1].children.append(node) }
    }
}

public enum SonosXML {
    public static func device(_ data: Data, location: URL) throws -> Speaker {
        let xml = try XML.parse(data)
        guard xml.value("manufacturer").lowercased().contains("sonos"), !xml.value("UDN").isEmpty,
              let base = NetworkAddress.baseURL(location) else { throw SonosError.invalidDevice }
        var services: [Service: ServiceEndpoint] = [:]
        for node in xml.all("service") {
            guard let service = Service.allCases.first(where: { node.value("serviceType").contains(":\($0.rawValue):") }),
                  let control = URL(string: node.value("controlURL"), relativeTo: base)?.absoluteURL,
                  let event = URL(string: node.value("eventSubURL"), relativeTo: base)?.absoluteURL,
                  control.host == base.host, event.host == base.host,
                  control.scheme == "http", event.scheme == "http",
                  control.port == base.port, event.port == base.port else { continue }
            services[service] = .init(type: node.value("serviceType"), control: control, event: event)
        }
        let name = xml.value("roomName").isEmpty ? xml.value("friendlyName") : xml.value("roomName")
        return Speaker(id: xml.value("UDN").replacingOccurrences(of: "uuid:", with: ""), name: name,
                       model: xml.value("modelName"), baseURL: base, services: services)
    }

    public static func topology(_ string: String, householdID: String = "") throws -> Household {
        let xml = try XML.parse(string)
        var speakers: [Speaker] = []
        var seen = Set<String>()
        for group in xml.all("ZoneGroup") {
            guard let groupID = group.attributes["ID"], let coordinator = group.attributes["Coordinator"] else { continue }
            for member in group.children where member.name == "ZoneGroupMember" {
                for node in [member] + member.all("Satellite") {
                    guard let id = node.attributes["UUID"], !seen.contains(id),
                          let location = node.attributes["Location"].flatMap(URL.init(string:)),
                          let base = NetworkAddress.baseURL(location) else { continue }
                    seen.insert(id)
                    speakers.append(Speaker(id: id, name: node.attributes["ZoneName"] ?? "Sonos",
                        baseURL: base, groupID: groupID, coordinatorID: coordinator, householdID: householdID,
                        isVisible: node.name != "Satellite" && node.attributes["Invisible"] != "1"))
                }
            }
        }
        guard !speakers.isEmpty else { throw SonosError.invalidXML }
        return Household(speakers: speakers)
    }

    public static func track(metadata: String, uri: String, transportMetadata: String = "", baseURL: URL) -> Track {
        let node = try? XML.parse(metadata)
        let transport = try? XML.parse(transportMetadata)
        let lower = uri.lowercased()
        let tv = lower.hasPrefix("x-sonos-htastream:")
        let line = lower.hasPrefix("x-rincon-stream:")
        let radio = lower.hasPrefix("x-rincon-mp3radio:") || lower.hasPrefix("x-sonosapi-stream:") || lower.hasPrefix("x-sonosapi-radio:")
        var source = ""
        if tv { source = "TV" }
        else if line { source = "Line-In" }
        else if lower.contains("spotify") { source = "Spotify" }
        else if lower.hasPrefix("x-sonos-vli:") { source = "AirPlay" }
        else if radio { source = "Radio" }
        else if lower.hasPrefix("x-file-cifs:") { source = "Music Library" }
        var title = node?.value("title") ?? ""
        var artist = node?.value("creator") ?? ""
        if artist.isEmpty { artist = node?.value("artist") ?? "" }
        if radio, let stream = node?.value("streamContent"), !stream.isEmpty { title = stream }
        if title.isEmpty || title == "NOT_IMPLEMENTED" { title = tv ? "TV audio" : line ? "Line-In" : (uri.isEmpty ? "Nothing playing" : "Audio playing") }
        if tv || line { title = tv ? "TV audio" : "Line-In"; artist = "" }
        if radio, artist.isEmpty { artist = transport?.value("title") ?? "" }
        let art = node?.value("albumArtURI") ?? ""
        let artwork = art.isEmpty ? nil : URL(string: art, relativeTo: baseURL)?.absoluteURL
        return Track(title: title, artist: artist, album: node?.value("album") ?? "", source: source,
                     artworkURL: ["http", "https"].contains(artwork?.scheme ?? "") ? artwork : nil, isLiveInput: tv || line)
    }
}
