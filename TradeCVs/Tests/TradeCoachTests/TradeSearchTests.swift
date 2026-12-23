import Testing
import TradeCVs
import TradeCoach

@Suite("Searching the list of trades")
struct TradeSearchTests {
    func found(_ query: String, in list: [TradeEntry] = CoachFixtures.italianList) -> [String] {
        TradeSearch.results(for: query, in: list).map(\.trade)
    }

    @Test("The start of a word finds the trade: cuoc finds the cook, and only the cook")
    func startOfAWord() {
        #expect(found("cuoc") == ["cook"])
    }

    @Test("Case does not matter: CUOCA finds the cook by its feminine name")
    func caseInsensitive() {
        #expect(found("CUOCA") == ["cook"])
        #expect(found("Cuoca") == ["cook"])
    }

    @Test("An alias finds its trade: chef and commis find the cook")
    func alias() {
        #expect(found("chef") == ["cook"])
        #expect(found("commis") == ["cook"])
        #expect(found("acconciatrice") == ["hairdresser"])
    }

    @Test("Both gendered names find the trade, as the shown name does")
    func genderedNames() {
        #expect(found("parrucchiera") == ["hairdresser"])
        #expect(found("manutentrice") == ["maintenance-technician"])
        #expect(found("elettromeccanica") == ["maintenance-technician"])
    }

    @Test("Accents do not matter: parrucchiere is found with or without an accent typed")
    func accentInTheQuery() {
        #expect(found("parrucchiere") == ["hairdresser"])
        #expect(found("parrucchière") == ["hairdresser"])
        #expect(found("PARRUCCHIÈRE") == ["hairdresser"])
    }

    @Test("Accents do not matter: a name with accents is found without them, and with a decomposed accent")
    func accentInTheName() {
        #expect(found("patiss", in: CoachFixtures.frenchList) == ["pastry-cook"])
        #expect(found("PÂTISS", in: CoachFixtures.frenchList) == ["pastry-cook"])
        #expect(found("electr", in: CoachFixtures.frenchList) == ["electrician"])
        #expect(found("e\u{301}lectr", in: CoachFixtures.frenchList) == ["electrician"])
    }

    @Test("Only the start of a word counts: a piece inside a word finds nothing")
    func insideAWord() {
        #expect(found("uoco").isEmpty)
        #expect(found("tricista").isEmpty)
    }

    @Test("Names that differ only in case or accents keep one order, and equal names go by the trade's id")
    func tiesHaveOneOrder() {
        let list = [("d", "caf\u{E9}"), ("c", "cafe"), ("b", "Cafe"), ("a", "cafe")].map {
            TradeEntry(trade: $0.0, names: TradeNames(shown: $0.1, aliases: []))
        }
        #expect(found("", in: list) == ["b", "a", "c", "d"])
        #expect(found("", in: list.reversed()) == ["b", "a", "c", "d"])
    }

    @Test("A search with no match gives an empty list")
    func noMatch() {
        #expect(found("astronauta").isEmpty)
    }

    @Test("Every word of a search must start a word of the trade's names, in any order")
    func severalWords() {
        #expect(found("di manutenzione") == ["maintenance-technician"])
        #expect(found("cuoco aiuto") == ["cook"])
        #expect(found("chef cuoco") == ["cook"])
        #expect(found("aiuto manutentore").isEmpty)
    }

    @Test("A slash, a hyphen or an apostrophe splits words, in the names and in the search")
    func separators() {
        #expect(found("a").contains("cook"), "Cuoco/a has the word a")
        #expect(found("manutentore/manutentrice") == ["maintenance-technician"])
    }

    @Test("The results are in the alphabetical order of the shown names")
    func alphabeticalResults() {
        #expect(found("a") == ["cook", "warehouse-worker", "maintenance-technician", "hairdresser"])
    }

    @Test("The order ignores accents: Électricien sorts among the E, before Pâtissier")
    func alphabeticalIgnoresAccents() {
        #expect(found("", in: CoachFixtures.frenchList) == ["cook", "electrician", "pastry-cook"])
    }

    @Test("An empty or blank search gives every trade, in alphabetical order")
    func emptySearch() {
        let all = ["cook", "electrician", "warehouse-worker", "maintenance-technician", "hairdresser"]
        #expect(found("") == all)
        #expect(found("  ") == all)
    }

    @Test("A trade's entry takes its id and names from its form")
    func entryFromForm() {
        let entry = TradeEntry(CoachFixtures.cook)
        #expect(entry.trade == "cook")
        #expect(entry.names == CoachFixtures.cook.names)
    }
}
