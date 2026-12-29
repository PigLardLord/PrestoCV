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

    @Test(
        "A developer or a tester is found in the words of their own language",
        arguments: [
            ("swift", "ios-developer"), ("programmatore", "ios-developer"), ("sviluppatrice", "ios-developer"),
            ("App-Entwickler", "ios-developer"), ("développeur", "ios-developer"),
            ("tester", "qa-engineer"), ("QA", "qa-engineer"), ("collaudatore software", "qa-engineer"),
            ("ingénieur", "qa-engineer"),
        ])
    func search(query: String, trade: String) async {
        let search = TradeSearch(await BundledPhraseBanks().files(of: .ireland).files.entries())
        #expect(search.results(for: query).first?.entry.trade == trade)
    }

    @Test("No line names a language, a framework or a tool: the person adds their own", arguments: markets)
    func noTechnology(market: Market) async {
        let named: Set<String> = [
            "swift", "swiftui", "uikit", "xcode", "ios", "iphone", "ipad", "android", "kotlin", "java", "javascript",
            "typescript", "python", "react", "flutter", "firebase", "git", "github", "gitlab", "jenkins", "jira",
            "selenium", "cypress", "playwright", "appium", "postman", "sql", "docker", "figma", "testflight",
        ]
        for trade in await trades(of: market) {
            for text in lines(of: trade).flatMap(\.texts) {
                let own = text.lowercased().replacing(trade.names.shown.lowercased(), with: "")
                let words = Set(own.split { !$0.isLetter }.map(String.init))
                #expect(words.isDisjoint(with: named), "\(text)")
            }
        }
    }
}
