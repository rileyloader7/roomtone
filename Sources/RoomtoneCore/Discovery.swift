import Foundation
import Darwin

public enum NetworkAddress {
    public static func isIPv4(_ host: String) -> Bool {
        var address = in_addr()
        guard inet_pton(AF_INET, host, &address) == 1 else { return false }
        let first = Int(host.split(separator: ".").first ?? "0") ?? 0
        return first > 0 && first < 224 && first != 127 && host != "255.255.255.255"
    }
    public static func manualURL(_ input: String) throws -> URL {
        let host = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isIPv4(host), let url = URL(string: "http://\(host):1400/xml/device_description.xml") else { throw SonosError.invalidAddress }
        return url
    }
    public static func baseURL(_ location: URL) -> URL? {
        guard location.scheme == "http", let host = location.host, isIPv4(host),
              location.user == nil, location.password == nil else { return nil }
        return URL(string: "http://\(host):\(location.port ?? 1400)")
    }
    public static func localHost(toward host: String) -> String? {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var remote = sockaddr_in()
        remote.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); remote.sin_family = sa_family_t(AF_INET)
        remote.sin_port = UInt16(1400).bigEndian
        guard inet_pton(AF_INET, host, &remote.sin_addr) == 1 else { return nil }
        let result = withUnsafePointer(to: &remote) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard result == 0 else { return nil }
        var local = sockaddr_in(); var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let status = withUnsafeMutablePointer(to: &local) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        guard status == 0 else { return nil }
        var bytes = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &local.sin_addr, &bytes, socklen_t(bytes.count)) != nil else { return nil }
        return String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

public protocol SpeakerDiscovery: Sendable { func locations() async throws -> [URL] }
public struct SSDPDiscovery: SpeakerDiscovery {
    public init() {}
    public static let search = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 2\r\nST: urn:schemas-upnp-org:device:ZonePlayer:1\r\n\r\n"
    public static func location(from response: String) -> URL? {
        let lines = response.components(separatedBy: "\r\n")
        guard lines.first?.uppercased().hasPrefix("HTTP/1.1 200") == true else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[String(line[..<colon]).lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        guard let value = headers["location"], let url = URL(string: value), NetworkAddress.baseURL(url) != nil else { return nil }
        return url
    }
    public func locations() async throws -> [URL] {
        let worker = Task.detached(priority: .utility) { try Self.scan() }
        return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    }
    private static func interfaces() -> [in_addr] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var addresses: [in_addr] = []; var cursor = list
        while let item = cursor {
            defer { cursor = item.pointee.ifa_next }
            guard let address = item.pointee.ifa_addr, address.pointee.sa_family == AF_INET,
                  item.pointee.ifa_flags & UInt32(IFF_UP) != 0,
                  item.pointee.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
                  item.pointee.ifa_flags & UInt32(IFF_MULTICAST) != 0 else { continue }
            addresses.append(UnsafeRawPointer(address).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr)
        }
        return addresses
    }
    private static func scan() throws -> [URL] {
        var sockets: [Int32] = []
        defer { for fd in sockets { close(fd) } }
        for var interface in interfaces() {
            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { continue }
            var bindAddress = sockaddr_in()
            bindAddress.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            bindAddress.sin_family = sa_family_t(AF_INET); bindAddress.sin_addr = interface
            let bound = withUnsafePointer(to: &bindAddress) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            }
            guard bound == 0 else { close(fd); continue }
            _ = setsockopt(fd, IPPROTO_IP, IP_MULTICAST_IF, &interface, socklen_t(MemoryLayout<in_addr>.size))
            var ttl: UInt8 = 2
            _ = setsockopt(fd, IPPROTO_IP, IP_MULTICAST_TTL, &ttl, 1)
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            var destination = sockaddr_in()
            destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); destination.sin_family = sa_family_t(AF_INET)
            destination.sin_port = UInt16(1900).bigEndian
            inet_pton(AF_INET, "239.255.255.250", &destination.sin_addr)
            for _ in 0..<2 {
                _ = search.withCString { data in
                    withUnsafePointer(to: &destination) { pointer in
                        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, data, strlen(data), 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
                    }
                }
            }
            sockets.append(fd)
        }
        guard !sockets.isEmpty else { throw SonosError.network("No active local network interface. Connect to Wi-Fi or Ethernet.") }
        var locations = Set<URL>()
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            var descriptors = sockets.map { pollfd(fd: $0, events: Int16(POLLIN), revents: 0) }
            _ = poll(&descriptors, nfds_t(descriptors.count), 100)
            for descriptor in descriptors where descriptor.revents & Int16(POLLIN) != 0 {
                let count = recv(descriptor.fd, &buffer, buffer.count, 0)
                if count > 0, let location = location(from: String(decoding: buffer.prefix(count), as: UTF8.self)) { locations.insert(location) }
            }
        }
        return locations.sorted { $0.absoluteString < $1.absoluteString }
    }
}
