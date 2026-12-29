import Foundation
import PhraseBankUpdates
@testable import PhraseBankSite
import Testing

/// What a request to the site may be and what its answer means (ADR 0048, section 1).
@Suite("Phrase bank site - the rules of a request")
struct SiteRulesTests {
    private func url(_ text: String) throws -> URL { try #require(URL(string: text)) }

    @Test("Each answer has its own path, under the format and the generation")
    func paths() throws {
        let address = try #require(SiteAddress(try url("https://bank.example"), generation: 3, scheme: "https"))
        let hash = try #require(BankHash(String(repeating: "0a", count: 32)))
        #expect(address.manifest.absoluteString == "https://bank.example/bank/f1/r3/manifest.json")
        #expect(address.rootMessage(epoch: 12).absoluteString == "https://bank.example/bank/f1/r3/root/12.json")
        #expect(address.file(hash).absoluteString == "https://bank.example/bank/f1/r3/files/\(hash.hex).json")
        let withSlash = try #require(SiteAddress(try url("https://bank.example/"), generation: 3, scheme: "https"))
        #expect(withSlash.manifest == address.manifest)
    }

    @Test("An address that is not https and a host alone is refused", arguments: [
        "http://bank.example", "ftp://bank.example", "bank.example", "https://", "https://me@bank.example",
        "https://me:secret@bank.example", "https://bank.example/other", "https://bank.example?a=1",
        "https://bank.example#a", "file:///bank",
    ])
    func refusedAddress(text: String) throws {
        #expect(SiteAddress(try url(text), generation: 1, scheme: "https") == nil)
    }

    @Test("A generation is counted from 1")
    func generation() throws {
        #expect(SiteAddress(try url("https://bank.example"), generation: 0, scheme: "https") == nil)
    }

    @Test("Only 200 is an answer to read, and only 404 and 410 say that there is none")
    func statuses() throws {
        let whole = try SiteRules.answer(status: 200)
        let missing = [try SiteRules.answer(status: 404), try SiteRules.answer(status: 410)]
        #expect(whole == .body)
        #expect(missing == [.missing, .missing])
        for status in [0, 100, 201, 204, 206, 301, 302, 304, 307, 400, 401, 403, 407, 429, 451, 500, 503] {
            #expect(throws: BankSiteFailure.status(status)) { try SiteRules.answer(status: status) }
        }
    }

    @Test("The headers name the app alone, and one language for everyone")
    func headers() {
        #expect(SiteRules.headers == ["User-Agent": "PrestoCV", "Accept-Language": "en"])
    }

    @Test("A redirect is followed within the site alone", arguments: [
        ("https://bank.example/b", true), ("https://BANK.example/b", true), ("https://bank.example/b?device=1", false),
        ("https://me@bank.example/b", false), ("https://other.example/b", false),
        ("https://bank.example.other.example/b", false), ("https://www.bank.example/b", false),
        ("http://bank.example/b", false), ("https://bank.example:8443/b", false), ("file:///b", false),
    ])
    func redirects(target: String, isFollowed: Bool) throws {
        let origin = try url("https://bank.example/a"), next = try url(target)
        #expect(SiteRules.follows(from: origin, to: next) == isFollowed)
    }

    // MARK: The body

    /// Counts what is asked of it.
    private actor Source {
        private(set) var given = 0
        let length: Int
        init(length: Int) { self.length = length }
        func next() -> UInt8? {
            guard given < length else { return nil }
            given += 1
            return UInt8(truncatingIfNeeded: given)
        }
    }

    @Test("A body is read up to its limit and one byte, and not a byte more is asked for", arguments: [
        (0, 0, 0), (4, 5, 4), (5, 5, 5), (6, 5, 6), (1_000, 5, 6), (1, 0, 1),
    ])
    func limit(length: Int, limit: Int, taken: Int) async throws {
        let source = Source(length: length)
        let body = try await SiteRules.first(limit, of: AsyncStream(unfolding: { await source.next() }))
        #expect(body == Data((0..<taken).map { UInt8(truncatingIfNeeded: $0 + 1) }))
        #expect(await source.given == taken)
    }

    @Test("A body that breaks off is no answer")
    func brokenBody() async {
        struct Broken: Error {}
        let source = Source(length: 3)
        let bytes = AsyncThrowingStream<UInt8, any Error> {
            guard let byte = await source.next() else { throw Broken() }
            return byte
        }
        await #expect(throws: Broken.self) { try await SiteRules.first(10, of: bytes) }
    }
}
