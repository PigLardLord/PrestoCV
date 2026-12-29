import Foundation
import PhraseBankUpdates

// MARK: - The rules of a request (ADR 0048, section 1)

/// Why the site gave no answer. It names no address: a code for the log.
public enum BankSiteFailure: Error, Sendable, Equatable {
    /// The site answered with a status other than "here it is" and "there is none".
    case status(Int)
    /// The device is in Low Data Mode, in which the bank is not downloaded.
    case lowDataMode
    /// No whole answer came, with the system's code: no connection, no trust in the server, or no more time.
    case noAnswer(Int)
}

/// The bank's folder on the site, for one format and one generation of the recovery key.
struct SiteAddress: Sendable, Equatable {
    /// The format of the messages this version reads.
    static let format = 1

    private let root: URL

    /// Nil unless `site` is `scheme` and a host, perhaps with a port, and nothing else: a user, a path or a query there
    /// would go out with every request.
    init?(_ site: URL, generation: Int, scheme: String) {
        guard let parts = URLComponents(url: site, resolvingAgainstBaseURL: true), parts.scheme == scheme,
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil, parts.query == nil,
              parts.fragment == nil, parts.path.isEmpty || parts.path == "/", generation >= 1
        else { return nil }
        root = site.appendingPathComponent("bank/f\(Self.format)/r\(generation)")
    }

    var manifest: URL { root.appendingPathComponent("manifest.json") }

    func rootMessage(epoch: Int) -> URL { root.appendingPathComponent("root/\(epoch).json") }

    func file(_ hash: BankHash) -> URL { root.appendingPathComponent("files/\(hash.hex).json") }
}

/// How long a request may take, in seconds.
struct SiteTimes: Sendable, Equatable {
    /// With nothing coming.
    var silence: TimeInterval = 20
    /// From the start to the last byte, however it goes.
    var whole: TimeInterval = 120
}

enum SiteRules {
    /// The headers the app sets, the same on every device, in place of the system's, which tell the version of the app
    /// and of the system, and the person's languages.
    static let headers = ["User-Agent": "PrestoCV", "Accept-Language": "en"]

    enum Answer: Equatable {
        case body
        case missing
    }

    /// Only a whole answer is read, and only a status that says "there is none" means that.
    static func answer(status: Int) throws(BankSiteFailure) -> Answer {
        switch status {
        case 200: .body
        case 404, 410: .missing
        default: throw .status(status)
        }
    }

    /// Whether a redirect may be followed: only to the same scheme, host and port, with nothing added for the host to
    /// know the request by.
    static func follows(from origin: URL, to target: URL) -> Bool {
        guard let from = URLComponents(url: origin, resolvingAgainstBaseURL: true),
              let to = URLComponents(url: target, resolvingAgainstBaseURL: true),
              let host = from.host, !host.isEmpty
        else { return false }
        return to.host?.lowercased() == host.lowercased() && to.scheme?.lowercased() == from.scheme?.lowercased()
            && to.port == from.port && to.user == nil && to.password == nil && to.query == nil
    }

    /// The first bytes of a body, one more than `limit` at most: nothing after that one is asked for.
    @concurrent
    static func first<Bytes: AsyncSequence & Sendable>(
        _ limit: Int, of bytes: Bytes
    ) async throws -> Data where Bytes.Element == UInt8 {
        var body = Data()
        var iterator = bytes.makeAsyncIterator()
        while body.count <= limit, let byte = try await iterator.next() { body.append(byte) }
        return body
    }
}
