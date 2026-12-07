import Foundation

/// Development builds stay usable without a feed. Public releases are rejected
/// by the release tooling unless these values are valid and the key matches.
public struct UpdateConfiguration: Sendable, Equatable {
    public let feedURL: URL
    public let publicKey: String

    public init?(feedURL: String, publicKey: String) {
        guard !feedURL.contains("$("), !publicKey.contains("$("),
              let url = URL(string: feedURL), url.scheme == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.fragment == nil,
              let decoded = Data(base64Encoded: publicKey), decoded.count == 32,
              decoded.contains(where: { $0 != 0 }) else { return nil }
        self.feedURL = url
        self.publicKey = publicKey
    }
}
