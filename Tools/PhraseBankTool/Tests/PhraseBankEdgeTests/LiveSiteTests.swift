import Foundation
@testable import PhraseBankEdge
import PhraseBankPublishing
import Testing

@Suite("Phrase bank tool - the live site")
struct LiveSiteTests {
    private let server: LocalSite

    init() throws { server = try LocalSite() }

    private func answer(_ path: String, limit: Int = 100) async throws -> Data? {
        try await #require(LiveSite(server.address)).answer(to: path, limit: limit)
    }

    @Test("A body comes as it is, and a path the site has not is no file")
    func answers() async throws {
        server.reply(to: "/bank/a.json", with: .init(body: Data("bytes".utf8)))
        server.reply(to: "/gone", with: .init(status: 410))
        #expect(try await answer("bank/a.json") == Data("bytes".utf8))
        #expect(try await answer("gone") == nil)
        #expect(try await answer("none") == nil)
        #expect(server.paths == ["/bank/a.json", "/gone", "/none"])
    }

    @Test("A body over the limit ends one byte past it, even one with no end")
    func limit() async throws {
        server.reply(to: "/long", with: .init(body: Data("123456".utf8)))
        server.reply(to: "/endless", with: .init(body: Data(repeating: 0x61, count: 4_096), isEndless: true))
        #expect(try await answer("long", limit: 3) == Data("1234".utf8))
        #expect(try await answer("endless", limit: 9) == Data(repeating: 0x61, count: 10))
        #expect(try await answer("long", limit: 0) == Data("1".utf8))
    }

    @Test("A body that comes a byte at a time, with no end, ends with the time a request has")
    func drip() async throws {
        server.reply(to: "/drip", with: .init(body: Data("x".utf8), isEndless: true, pause: 20_000))
        // Foundation on Linux cuts a limit of less than a second to none, and the request would end at once.
        let site = try #require(LiveSite(server.address, timeout: 1))
        let answer = Task { try await site.answer(to: "drip", limit: 1_000_000) }
        // So that an answer with no end fails the test rather than holding it.
        let guardian = Task {
            try await Task.sleep(for: .seconds(20))
            answer.cancel()
        }
        defer { guardian.cancel() }
        let started = ContinuousClock.now
        await #expect(throws: EdgeFailure.self) { try await answer.value }
        #expect(ContinuousClock.now - started >= .seconds(0.9))
    }

    @Test("A redirect is not followed, and neither it nor a server's failure says that a file is missing")
    func otherStatuses() async throws {
        server.reply(to: "/target", with: .init(body: Data("x".utf8)))
        server.reply(to: "/moved", with: .init(status: 302, headers: ["Location: /target"]))
        server.reply(to: "/broken", with: .init(status: 503))
        server.reply(to: "/forbidden", with: .init(status: 403))
        for path in ["moved", "broken", "forbidden"] {
            await #expect(throws: EdgeFailure.self) { try await answer(path) }
        }
        #expect(!server.paths.contains("/target"))
    }

    @Test("Only https and a host is a site, and http on this machine", arguments: [
        ("https://bank.example", true), ("https://bank.example/", true), ("http://127.0.0.1:8080", true),
        ("http://bank.example", false), ("http://localhost.example", false), ("https://bank.example/path", false),
        ("https://user@bank.example", false), ("https://bank.example?x=1", false), ("https://bank.example#x", false),
        ("file:///bank", false), ("bank.example", false), ("", false), ("https://", false),
    ])
    func addresses(_ address: String, _ isSite: Bool) {
        #expect((LiveSite(address) != nil) == isSite)
    }
}
