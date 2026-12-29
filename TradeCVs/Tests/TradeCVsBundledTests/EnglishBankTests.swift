import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach

/// The English ready lines serve a person of any country who writes their CV in English (#968).
@Suite("The bundled English files of the phrase bank")
struct EnglishBankTests {
    static let markets = Market.allCases.filter { $0.languageTag == "en" }

    private func trades(of market: Market) async -> [BankTrade] {
        await BundledPhraseBanks().files(of: market).files.flatMap(\.trades)
    }

    private func words(of text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter }.map(String.init))
    }

    private func lines(of trade: BankTrade) -> [BankLine] { trade.lines(holding: [], knowing: trade.gaps) }

    @Test("No trade or line needs a qualification, which belongs to a country and not to a language",
          arguments: markets)
    func noQualifications(market: Market) async {
        let trades = await trades(of: market)
        #expect(!trades.isEmpty)
        for trade in trades {
            #expect(trade.needs == nil && trade.closeTrade == nil && trade.qualifications.isEmpty, "\(trade.id)")
            #expect(lines(of: trade).allSatisfy { $0.needs == nil }, "\(trade.id)")
        }
    }

    @Test("The markets that speak English offer the same trades and lines")
    func sameLines() async {
        #expect(await trades(of: .unitedKingdom) == trades(of: .ireland))
    }

    static let developers = ["android-developer", "full-stack-developer", "ios-developer", "web-developer"]

    @Test(
        "A developer or a tester finds every trade that has the words of their own language, and no other",
        arguments: [
            ("programmatore", developers), ("sviluppatrice", developers), ("développeur", developers),
            ("App-Entwickler", ["android-developer", "ios-developer", "web-developer"]), ("swift", ["ios-developer"]),
            ("sviluppatrice web", ["full-stack-developer", "web-developer"]),
            ("Frontend-Entwickler", ["web-developer"]), ("développeur Android", ["android-developer"]),
            ("full stack", ["full-stack-developer"]),
            ("tester", ["qa-engineer"]), ("QA", ["qa-engineer"]), ("collaudatore software", ["qa-engineer"]),
            ("ingénieur", ["qa-engineer"]),
        ])
    func search(query: String, trades: [String]) async {
        let search = TradeSearch(await BundledPhraseBanks().files(of: .ireland).files.entries())
        #expect(search.results(for: query).map(\.entry.trade).sorted() == trades)
    }

    @Test("The trade whose own name is typed comes first", arguments: ["Web developer", "Android", "iOS", "QA"])
    func ownNameFirst(query: String) async throws {
        let search = TradeSearch(await BundledPhraseBanks().files(of: .ireland).files.entries())
        let first = try #require(search.results(for: query).first)
        #expect(first.otherName == nil)
        #expect(first.entry.names.shown.lowercased().hasPrefix(query.lowercased()))
    }

    @Test("No line names a language, a framework or a tool, save the trade's own name", arguments: markets)
    func noTechnology(market: Market) async {
        let named: Set<String> = [
            "swift", "swiftui", "uikit", "xcode", "ios", "iphone", "ipad", "android", "kotlin", "java", "javascript",
            "typescript", "python", "react", "flutter", "firebase", "git", "github", "gitlab", "jenkins", "jira",
            "html", "css", "node", "angular", "vue", "spring", "django", "gradle", "jetpack", "aws", "azure",
            "selenium", "cypress", "playwright", "appium", "postman", "sql", "docker", "figma", "testflight",
        ]
        for trade in await trades(of: market) {
            for text in lines(of: trade).flatMap(\.texts) {
                #expect(words(of: text).subtracting(words(of: trade.names.shown)).isDisjoint(with: named), "\(text)")
            }
        }
    }
}
