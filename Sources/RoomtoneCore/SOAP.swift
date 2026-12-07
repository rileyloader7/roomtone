import Foundation

public struct HTTPResponse: Sendable {
    public let data: Data
    public let status: Int
    public let headers: [String: String]
    public init(data: Data, status: Int = 200, headers: [String: String] = [:]) {
        self.data = data; self.status = status; self.headers = headers
    }
}
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}
public final class URLSessionTransport: HTTPTransport, Sendable {
    private let session: URLSession
    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 8
        config.httpMaximumConnectionsPerHost = 6
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }
    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SonosError.unavailable }
        guard data.count <= 2_097_152 else { throw SonosError.invalidXML }
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields { headers[String(describing: key).lowercased()] = String(describing: value) }
        return HTTPResponse(data: data, status: http.statusCode, headers: headers)
    }
}

public struct SOAPClient: Sendable {
    public let transport: any HTTPTransport
    public init(transport: any HTTPTransport = URLSessionTransport()) { self.transport = transport }
    public static func request(speaker: Speaker, service: Service, action: String, arguments: [(String, String)] = []) -> URLRequest {
        let endpoint = speaker.endpoint(service)
        var request = URLRequest(url: endpoint.control)
        request.httpMethod = "POST"
        request.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        request.setValue("\"\(endpoint.type)#\(action)\"", forHTTPHeaderField: "SOAPACTION")
        let args = arguments.map { "<\($0.0)>\(XML.escape($0.1))</\($0.0)>" }.joined()
        request.httpBody = Data("<?xml version=\"1.0\" encoding=\"utf-8\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body><u:\(action) xmlns:u=\"\(endpoint.type)\">\(args)</u:\(action)></s:Body></s:Envelope>".utf8)
        return request
    }
    @discardableResult
    public func call(_ speaker: Speaker, _ service: Service, _ action: String, _ arguments: [(String, String)] = []) async throws -> XMLNode {
        let response = try await transport.send(Self.request(speaker: speaker, service: service, action: action, arguments: arguments))
        let xml = try? XML.parse(response.data)
        if let fault = xml?.first("Fault") {
            throw SonosError.soap(Int(fault.value("errorCode")) ?? response.status,
                fault.value("errorDescription").isEmpty ? fault.value("faultstring") : fault.value("errorDescription"))
        }
        guard (200..<300).contains(response.status) else { throw SonosError.http(response.status) }
        guard let xml, xml.first("\(action)Response") != nil else { throw SonosError.invalidXML }
        return xml
    }
}
