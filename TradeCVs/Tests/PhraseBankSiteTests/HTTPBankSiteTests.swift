#if canImport(Darwin)
import Foundation
@testable import PhraseBankSite
import PhraseBankUpdates
import Testing

/// The real session against a server on this machine: what it sends, what it keeps and how it ends.
@Suite("Phrase bank site - the requests of the real session", .timeLimit(.minutes(2)))
struct HTTPBankSiteTests {
    private let server: LoopbackServer
    private let manifestPath = "/bank/f1/r1/manifest.json"

    init() throws { server = try LoopbackServer() }

    /// The site at this server; the public initialiser takes https alone.
    private func site(
        port: Int? = nil, silence: TimeInterval = 30, whole: TimeInterval = 60
    ) throws -> HTTPBankSite {
        let url = try #require(URL(string: "http://127.0.0.1:\(port ?? server.port)"))
        let address = try #require(SiteAddress(url, generation: 1, scheme: "http"))
        return HTTPBankSite(address, times: SiteTimes(silence: silence, whole: whole))
    }

    /// The headers of a request, by name in lower case.
    private func headers(_ head: String) -> [String: String] {
        var headers: [String: String] = [:]
        for line in head.components(separatedBy: "\r\n").dropFirst() where !line.isEmpty {
            let parts = line.split(separator: ":", maxSplits: 1)
            headers[parts[0].lowercased()] = parts.dropFirst().first?.trimmingCharacters(in: .whitespaces) ?? ""
        }
        return headers
    }

    @Test("Only https and a host make a site")
    func publicAddress() throws {
        #expect(HTTPBankSite(try #require(URL(string: "https://bank.example")), generation: 1) != nil)
        #expect(HTTPBankSite(try #require(URL(string: "http://127.0.0.1")), generation: 1) == nil)
    }

    @Test("Each call asks for its own path and gives the bytes as they came")
    func answers() async throws {
        defer { server.stop() }
        let site = try site(), hash = try #require(BankHash(String(repeating: "0a", count: 32)))
        let bytes = Data((0...255).map { UInt8($0) })
        server.reply(to: manifestPath, with: .answer(status: 200, body: bytes))
        server.reply(to: "/bank/f1/r1/root/2.json", with: .answer(status: 200, body: Data("two".utf8)))
        server.reply(to: "/bank/f1/r1/files/\(hash.hex).json", with: .answer(status: 200, body: Data("file".utf8)))
        #expect(try await site.manifest(limit: 256) == bytes)
        #expect(try await site.rootMessage(epoch: 2, limit: 256) == Data("two".utf8))
        #expect(try await site.file(hash, limit: 256) == Data("file".utf8))
        #expect(try await site.rootMessage(epoch: 3, limit: 256) == nil)
    }

    @Test("A request carries the fixed headers and nothing that tells one device from another")
    func requestHeaders() async throws {
        defer { server.stop() }
        server.reply(to: manifestPath, with: .answer(status: 200))
        _ = try await site().manifest(limit: 10)
        let request = try #require(server.requests.first)
        #expect(request.hasPrefix("GET \(manifestPath) HTTP/1.1\r\n"))
        let found = headers(request)
        #expect(found["user-agent"] == "PrestoCV")
        #expect(found["accept-language"] == "en")
        // The rest is what the system sends for everyone.
        let system: Set = ["host", "connection", "accept", "accept-encoding", "cache-control", "pragma"]
        #expect(Set(found.keys).subtracting(system) == ["user-agent", "accept-language"])
        #expect(found["accept"] == "*/*")
    }

    @Test("Nothing that the host sent comes back to it with a later request")
    func nothingKept() async throws {
        defer { server.stop() }
        let kept = [
            "Set-Cookie: id=1; Path=/; Max-Age=100000", "ETag: \"one\"", "Last-Modified: Mon, 28 Dec 2026 10:00:00 GMT",
            "Cache-Control: public, max-age=100000",
        ]
        server.reply(to: manifestPath, with: .answer(status: 200, headers: kept, body: Data("one".utf8)))
        let site = try site()
        #expect(try await site.manifest(limit: 10) == Data("one".utf8))
        server.reply(to: manifestPath, with: .answer(status: 200, headers: kept, body: Data("two".utf8)))
        #expect(try await site.manifest(limit: 10) == Data("two".utf8))
        let requests = server.requests
        #expect(requests.count == 2)
        let first = headers(try #require(requests.first)), last = headers(try #require(requests.last))
        #expect(first == last)
    }

    @Test("A status that is neither an answer nor a missing file throws", arguments: [204, 304, 401, 403, 500, 503])
    func otherStatuses(status: Int) async throws {
        defer { server.stop() }
        server.reply(to: manifestPath, with: .answer(status: status))
        let site = try site()
        await #expect(throws: BankSiteFailure.status(status)) { try await site.manifest(limit: 10) }
    }

    @Test("A redirect to another host is not followed, and one within the site is")
    func redirects() async throws {
        defer { server.stop() }
        let other = try LoopbackServer()
        defer { other.stop() }
        let site = try site()
        for target in ["http://127.0.0.1:\(other.port)\(manifestPath)", "http://localhost:\(server.port)/moved"] {
            server.reply(to: manifestPath, with: .answer(status: 302, headers: ["Location: \(target)"]))
            await #expect(throws: BankSiteFailure.status(302)) { try await site.manifest(limit: 10) }
        }
        #expect(other.requests.isEmpty)
        #expect(server.requests.count == 2)

        server.reply(to: manifestPath, with: .answer(status: 302, headers: ["Location: /moved"]))
        server.reply(to: "/moved", with: .answer(status: 200, body: Data("moved".utf8)))
        #expect(try await site.manifest(limit: 10) == Data("moved".utf8))
        let last = headers(try #require(server.requests.last))
        #expect(last["user-agent"] == "PrestoCV")
    }

    @Test("A body with no end is cut at its limit and one byte, and its connection is closed")
    func endless() async throws {
        defer { server.stop() }
        server.reply(to: manifestPath, with: .endless)
        #expect(try await site().manifest(limit: 100_000)?.count == 100_001)
        var closings = server.closings.makeAsyncIterator()
        let sent = try #require(await closings.next())
        // What the system took ahead of the reader stays far from what a memory could not hold.
        #expect(sent < 64 * 1_024 * 1_024)
    }

    @Test("A body that breaks off is no answer")
    func brokenOff() async throws {
        defer { server.stop() }
        server.reply(to: manifestPath, with: .brokenOff)
        let site = try site()
        await #expect(throws: BankSiteFailure.self) { try await site.manifest(limit: 1_000) }
    }

    @Test("A site that says nothing runs out of time")
    func silence() async throws {
        defer { server.stop() }
        server.reply(to: manifestPath, with: .silence)
        let site = try site(silence: 1)
        await #expect(throws: BankSiteFailure.noAnswer(URLError.timedOut.rawValue)) {
            try await site.manifest(limit: 1_000)
        }
    }

    @Test("A site that always sends a little and never ends runs out of time too")
    func drip() async throws {
        defer { server.stop() }
        server.reply(to: manifestPath, with: .drip)
        let site = try site(whole: 1)
        await #expect(throws: BankSiteFailure.noAnswer(URLError.timedOut.rawValue)) {
            try await site.manifest(limit: 1_000_000)
        }
    }

    @Test("A cancelled request ends as a cancellation, before the answer and in the middle of it",
          arguments: [true, false])
    func cancelled(isAnswering: Bool) async throws {
        defer { server.stop() }
        server.reply(to: manifestPath, with: isAnswering ? .drip : .silence)
        let site = try site()
        let request = Task { try await site.manifest(limit: 1_000_000) }
        var closings = server.closings.makeAsyncIterator()
        for await _ in isAnswering ? server.bodies : server.arrivals { break }
        request.cancel()
        await #expect(throws: CancellationError.self) { try await request.value }
        // The connection ends with it.
        #expect(await closings.next() != nil)
    }

    @Test("A request of a cancelled task never leaves")
    func cancelledBefore() async throws {
        defer { server.stop() }
        let site = try site()
        let request = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await site.manifest(limit: 10)
        }
        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(server.requests.isEmpty)
    }

    @Test("With nobody there it fails at once")
    func nobody() async throws {
        defer { server.stop() }
        // The system gives a port this low to no server of another test.
        let site = try site(port: 1)
        await #expect(throws: BankSiteFailure.noAnswer(URLError.cannotConnectToHost.rawValue)) {
            try await site.manifest(limit: 10)
        }
    }

    @Test("The session keeps nothing, waits for nothing and stays out of Low Data Mode")
    func configuration() {
        let configuration = HTTPBankSite.configuration(SiteTimes())
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.urlCache == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(!configuration.allowsConstrainedNetworkAccess)
        #expect(!configuration.waitsForConnectivity)
        #expect(configuration.timeoutIntervalForRequest == 20)
        #expect(configuration.timeoutIntervalForResource == 120)
    }
}
#endif
