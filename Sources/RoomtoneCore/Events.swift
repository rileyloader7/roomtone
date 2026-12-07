import Foundation
import Network

public struct EventRequest: Sendable {
    public let path: String
    public let sid: String
    public let sequence: UInt32
    public let body: Data
    /// nil means incomplete; malformed requests throw. No chunking/pipelining is
    /// needed for UPnP NOTIFY, and bounding the message prevents unbounded buffers.
    public static func parse(_ data: Data) throws -> EventRequest? {
        guard data.count <= 262_144 else { throw SonosError.invalidXML }
        guard let range = data.range(of: Data("\r\n\r\n".utf8)) else {
            if data.count > 16_384 { throw SonosError.invalidXML }
            return nil
        }
        let lines = String(decoding: data[..<range.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = (lines.first ?? "").split(separator: " ")
        guard first.count == 3, first[0] == "NOTIFY", first[2] == "HTTP/1.1" else { throw SonosError.invalidXML }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { throw SonosError.invalidXML }
            let key = String(line[..<colon]).lowercased()
            guard headers[key] == nil else { throw SonosError.invalidXML }
            headers[key] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        guard headers["nt"] == "upnp:event", headers["nts"] == "upnp:propchange",
              let sid = headers["sid"], sid.hasPrefix("uuid:"),
              let sequence = headers["seq"].flatMap(UInt32.init),
              let length = headers["content-length"].flatMap(Int.init), length >= 0, length <= 245_760,
              headers["transfer-encoding"] == nil else { throw SonosError.invalidXML }
        guard data.count >= range.upperBound + length else { return nil }
        let body = data.subdata(in: range.upperBound..<(range.upperBound + length))
        _ = try XML.parse(body)
        return EventRequest(path: String(first[1]), sid: sid, sequence: sequence, body: body)
    }
}

/// Subscriptions are an optimization. Polling remains active if callbacks are
/// blocked by a firewall, an interface changes, or the speaker rejects GENA.
public actor SonosEvents {
    private struct Subscription: Sendable { let url: URL; let sid: String; let expires: Date }
    private let transport: any HTTPTransport
    private var listener: NWListener?
    private var ready: CheckedContinuation<UInt16, any Error>?
    private var subscriptions: [Subscription] = []
    private var renewal: Task<Void, Never>?
    private var path = "/events/\(UUID().uuidString)"
    private var allowedHosts = Set<String>()
    private var handler: (@Sendable () async -> Void)?
    private var generation = UUID()
    private let queue = DispatchQueue(label: "app.roomtone.events", qos: .utility)
    private var lastSequences: [String: UInt32] = [:]
    public init(transport: any HTTPTransport = URLSessionTransport()) { self.transport = transport }

    public func watch(room: Speaker, coordinator: Speaker, onChange: @escaping @Sendable () async -> Void) async {
        await stop()
        guard !Task.isCancelled else { return }
        let token = UUID(); generation = token
        handler = onChange; path = "/events/\(UUID().uuidString)"
        let targets: [(Speaker, Service)] = [(coordinator, .transport), (coordinator, .groupRendering), (room, .rendering), (coordinator, .topology), (room, .properties)]
        allowedHosts = Set(targets.compactMap { $0.0.baseURL.host })
        do {
            let port = try await startListener(token: token)
            for (speaker, service) in targets {
                guard generation == token, !Task.isCancelled else { return }
                guard let host = speaker.baseURL.host, let local = NetworkAddress.localHost(toward: host) else { continue }
                var request = URLRequest(url: speaker.endpoint(service).event)
                request.httpMethod = "SUBSCRIBE"
                request.setValue("<http://\(local):\(port)\(path)>", forHTTPHeaderField: "CALLBACK")
                request.setValue("upnp:event", forHTTPHeaderField: "NT")
                request.setValue("Second-1800", forHTTPHeaderField: "TIMEOUT")
                if let result = try? await transport.send(request), result.status == 200, let sid = result.headers["sid"] {
                    guard generation == token else {
                        var undo = URLRequest(url: request.url!); undo.httpMethod = "UNSUBSCRIBE"; undo.setValue(sid, forHTTPHeaderField: "SID")
                        _ = try? await transport.send(undo); return
                    }
                    subscriptions.append(.init(url: request.url!, sid: sid, expires: Self.expiry(result)))
                }
            }
            guard generation == token else { return }
            renewal = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(30)) } catch { return }
                    guard let self else { return }
                    let healthy = await self.renew(token: token)
                    if !healthy {
                        Task { await self.watch(room: room, coordinator: coordinator, onChange: onChange) }
                        return
                    }
                }
            }
        } catch { /* The store's polling path continues. */ }
    }

    private static func expiry(_ response: HTTPResponse) -> Date {
        let timeout = response.headers["timeout"]?.split(separator: "-").last.flatMap { Double($0) } ?? 1800
        return Date().addingTimeInterval(max(60, timeout))
    }
    private func startListener(token: UUID) async throws -> UInt16 {
        let server = try NWListener(using: .tcp, on: .any)
        listener = server
        server.newConnectionHandler = { [weak self] connection in
            Task { await self?.accept(connection) }
        }
        return try await withCheckedThrowingContinuation { continuation in
            ready = continuation
            server.stateUpdateHandler = { [weak self] state in
                Task { await self?.listenerState(state, token: token) }
            }
            server.start(queue: queue)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(5))
                await self?.listenerTimedOut(token: token)
            }
        }
    }
    private func listenerTimedOut(token: UUID) {
        guard generation == token else { return }
        if let ready { self.ready = nil; ready.resume(throwing: SonosError.unavailable); listener?.cancel() }
    }
    private func listenerState(_ state: NWListener.State, token: UUID) {
        guard generation == token, let ready else { return }
        switch state {
        case .ready:
            self.ready = nil
            if let port = listener?.port?.rawValue { ready.resume(returning: port) } else { ready.resume(throwing: SonosError.unavailable) }
        case .failed(let error): self.ready = nil; ready.resume(throwing: error)
        case .cancelled: self.ready = nil; ready.resume(throwing: CancellationError())
        default: break
        }
    }
    private func accept(_ connection: NWConnection) {
        guard case .hostPort(let host, _) = connection.endpoint, allowedHosts.contains(String(describing: host)) else { connection.cancel(); return }
        let token = generation
        let receiver = EventConnection(connection: connection, queue: queue) { [weak self] request in
            await self?.receive(request, token: token) ?? false
        }
        Task { await receiver.start() }
    }
    private func receive(_ request: EventRequest, token: UUID) async -> Bool {
        guard generation == token, request.path == path else { return false }
        // The random callback path also authenticates the initial NOTIFY that may
        // arrive before the SUBSCRIBE response carrying its SID.
        if let previous = lastSequences[request.sid], request.sequence == previous { return true }
        lastSequences[request.sid] = request.sequence
        await handler?()
        return true
    }
    private func renew(token: UUID) async -> Bool {
        guard generation == token else { return true }
        guard !subscriptions.isEmpty else { return false }
        for subscription in subscriptions where subscription.expires.timeIntervalSinceNow < 90 {
            var request = URLRequest(url: subscription.url); request.httpMethod = "SUBSCRIBE"
            request.setValue(subscription.sid, forHTTPHeaderField: "SID")
            request.setValue("Second-1800", forHTTPHeaderField: "TIMEOUT")
            guard let result = try? await transport.send(request), result.status == 200 else { return false }
            guard generation == token else { return true }
            if let index = subscriptions.firstIndex(where: { $0.sid == subscription.sid }) {
                subscriptions[index] = .init(url: subscription.url, sid: subscription.sid, expires: Self.expiry(result))
            }
        }
        return true
    }
    public func stop() async {
        generation = UUID(); renewal?.cancel(); renewal = nil
        listener?.cancel(); listener = nil
        ready?.resume(throwing: CancellationError()); ready = nil
        let previous = subscriptions; subscriptions = []; lastSequences = [:]; handler = nil
        await withTaskGroup(of: Void.self) { group in
            for subscription in previous {
                group.addTask { [transport] in
                    var request = URLRequest(url: subscription.url); request.httpMethod = "UNSUBSCRIBE"
                    request.setValue(subscription.sid, forHTTPHeaderField: "SID")
                    _ = try? await transport.send(request)
                }
            }
        }
    }
}

private actor EventConnection {
    let connection: NWConnection
    let queue: DispatchQueue
    let onRequest: @Sendable (EventRequest) async -> Bool
    var buffer = Data()
    var finished = false
    init(connection: NWConnection, queue: DispatchQueue, onRequest: @escaping @Sendable (EventRequest) async -> Bool) {
        self.connection = connection; self.queue = queue; self.onRequest = onRequest
    }
    func start() {
        connection.start(queue: queue)
        read()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            await self?.cancel()
        }
    }
    func cancel() { finished = true; connection.cancel() }
    func read() {
        guard !finished else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [self] data, _, complete, error in
            Task { await consume(data, complete: complete, failed: error != nil) }
        }
    }
    func consume(_ data: Data?, complete: Bool, failed: Bool) async {
        guard !finished else { return }
        if let data { buffer.append(data) }
        do {
            if let request = try EventRequest.parse(buffer) {
                let valid = await onRequest(request)
                finished = true
                let response = "HTTP/1.1 \(valid ? "200 OK" : "412 Precondition Failed")\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(response.utf8), completion: .contentProcessed { [connection] _ in connection.cancel() })
            } else if complete || failed { cancel() } else { read() }
        } catch { cancel() }
    }
}
