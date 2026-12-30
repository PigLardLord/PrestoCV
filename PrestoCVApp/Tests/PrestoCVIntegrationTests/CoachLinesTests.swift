import Foundation
import PrestoCVApplication
import PrestoCVCoreTestSupport
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// The refresh of the bank, which remembers the markets it was given.
final class BankRefreshSpy: PhraseBankRefreshing {
    let asked = Mutex<[[Market]]>([])

    func refresh(_ markets: [Market]) async {
        asked.withLock { $0.append(markets) }
    }
}

/// Which markets a start of the coach brings up to date (#868; ADR 0048, section 5).
@Suite("The ready lines a start of the coach refreshes")
struct CoachLinesTests {
    private struct NoSessions: CoachSessionStore {
        func load(thisYear: Int) async throws(CoachSessionFailure) -> PendingCoachSession? { nil }
        func save(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {}
        func remove() async throws(CoachSessionFailure) {}
    }

    private let bank = BankRefreshSpy()
    private let records = CoachRecordsInMemory()
    private let italian: DocumentLanguage

    init() throws { italian = try #require(DocumentLanguage("it")) }

    private func interview(bank: (any PhraseBankRefreshing)?, region: String? = "IT") -> CoachInterview {
        CoachInterview(
            sessions: NoSessions(), records: records, repository: InMemoryCVRepository(), ids: SequentialIDGenerator(),
            clock: FixedTimeSource(Date(timeIntervalSince1970: 1_797_000_000)), languages: ["it"], region: region,
            bank: bank) { true }
    }

    private func made(in markets: Market...) async throws {
        for market in markets {
            try await records.save(CoachRecord(
                cv: CVID(UUID()), market: market, trade: "cook", gender: nil, years: nil, qualifications: [:]))
        }
    }

    @Test("The market of the CV's language comes first, then those of the CVs with a trade of the bank, each once")
    func markets() async throws {
        try await made(in: .france, .italy, .france)
        try await records.save(CoachRecord(
            cv: CVID(UUID()), market: .spain, trade: nil, gender: nil, years: nil, qualifications: [:]))
        #expect(await interview(bank: bank).refreshLines(for: italian, market: nil))
        #expect(bank.asked.withLock { $0 } == [[.italy, .france]])
    }

    @Test("A session gone on with keeps its own market, wherever the device is set now")
    func sessionsMarket() async {
        _ = await interview(bank: bank, region: "IE").refreshLines(for: .english, market: .unitedKingdom)
        #expect(bank.asked.withLock { $0 } == [[.unitedKingdom]])
    }

    @Test("With no market to refresh nothing is asked")
    func noMarket() async throws {
        let dutch = try #require(DocumentLanguage("nl"))
        #expect(await !interview(bank: bank).refreshLines(for: dutch, market: nil))
        #expect(bank.asked.withLock { $0 }.isEmpty)
    }

    @Test("An app whose bank has no updates does nothing, and says that it was not asked to")
    func noUpdates() async throws {
        try await made(in: .france)
        #expect(await !interview(bank: nil).refreshLines(for: italian, market: nil))
    }
}
