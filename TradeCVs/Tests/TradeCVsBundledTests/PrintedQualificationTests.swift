import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach

/// A legal qualification the person says they hold is a fact of their CV (ADR 0047). The coach's question comes from
/// the trade, and the words the CV shows from the file's `qualificationNames`: a file without them lets the coach ask,
/// take the yes and print nothing.
@Suite("The qualifications a yes prints, in the bundled files of the phrase bank")
struct PrintedQualificationTests {
    /// A yes to one qualification of a trade.
    struct Yes: CustomTestStringConvertible, Sendable {
        let trade: TradeEntry
        let market: Market
        let token: String
        /// Whether the person holds what the trade needs: without it the coach asks about the close trade.
        let holdsNeeds: Bool

        /// Every qualification the person says they hold.
        var held: Set<String> { Set((holdsNeeds ? trade.needs : []) + [token]) }
        var testDescription: String {
            "\(market.rawValue) \(trade.trade): \(token)\(holdsNeeds ? "" : ", not \(trade.needs)")"
        }
    }

    /// Each qualification the coach can ask about in the markets the app ships, on each way that asks it.
    static func everyYes() async -> [Yes] {
        var all: [Yes] = []
        for market in Market.allCases {
            for trade in await BundledPhraseBanks().files(of: market).files.entries() {
                all += trade.qualifications.map { Yes(trade: trade, market: market, token: $0, holdsNeeds: true) }
                let close = trade.needs.isEmpty ? [] : trade.close?.qualifications ?? []
                all += close.filter { !trade.needs.contains($0) }
                    .map { Yes(trade: trade, market: market, token: $0, holdsNeeds: false) }
            }
        }
        return all
    }

    /// The qualifications in the CV of a person who holds `yes.held` and says no to the rest; nil when the coach never
    /// asked about `yes.token`.
    private func printed(_ yes: Yes) throws -> [String]? {
        var session = CoachSession(script: Script(trade: yes.trade, languages: [yes.market.languageTag]))
        var asked = false
        for _ in 0..<200 {
            switch session.state {
            case .asking(let question, _, _):
                if case .flag(let token) = question.id {
                    asked = asked || token == yes.token
                    try session.handle(.answer(yes.held.contains(token) ? .yes : .no), thisYear: 2026)
                } else {
                    try session.handle(.skip, thisYear: 2026)
                }
            case .finished(let result):
                return asked ? result.facts.qualifications : nil
            default:
                Issue.record("the questions stopped at \(session.state)")
                return nil
            }
        }
        Issue.record("the questions did not end")
        return nil
    }

    @Test("A yes to a legal qualification prints its name, and a yes to a practice prints none")
    func everyYesPrints() async throws {
        let all = await Self.everyYes()
        var named: Set<String> = []
        for yes in all {
            let legal = yes.held.filter { TokenKinds.standard.flags[$0] == .legalQualification }
            let names = legal.compactMap { yes.trade.qualificationNames[$0] }
            #expect(names.count == legal.count, "\(yes.testDescription): the file names it")
            let printed = try #require(try printed(yes), "\(yes.testDescription): the coach asks it")
            #expect(printed.sorted() == names.sorted(), "\(yes.testDescription)")
            named.formUnion(legal)
        }
        // Every qualification of the files was tried, and there are some to try
        var listed: Set<String> = []
        for market in Market.allCases {
            for file in await BundledPhraseBanks().files(of: market).files {
                listed.formUnion(file.trades.flatMap(\.qualifications))
                let unused = Set(file.qualificationNames.keys).subtracting(named)
                #expect(unused.isEmpty, "\(market.rawValue): no yes prints these names")
            }
        }
        #expect(!named.isEmpty)
        #expect(named == listed.filter { TokenKinds.standard.flags[$0] == .legalQualification })
    }
}
