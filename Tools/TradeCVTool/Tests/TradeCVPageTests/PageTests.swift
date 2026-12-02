import Foundation
import Testing
import TradeCVPage
import TradeCVs

/// How many times `needle` occurs in `text`.
func occurrences(of needle: String, in text: String) -> Int {
    text.components(separatedBy: needle).count - 1
}

@Suite("The page that shows the filled CVs")
struct PageTests {
    static let norms = [PageFixtures.list(url: "https://example.org/elenco")]

    func render(
        people: [Person], verdicts: [Verdict]? = nil, cv: TradeCV? = nil, norms: [NormList] = PageTests.norms
    ) throws -> String {
        TradeCVPage.page(market: .italy, cvs: [try cv ?? PageFixtures.cv()], people: people, norms: norms, verdicts: verdicts)
    }

    @Test("Each person's filled lines are shown with their origin, and a norm with the link to its official list")
    func showsLinesOriginAndNorm() throws {
        let page = try render(people: [PageFixtures.person("inv-a", slots: ["years": "6", "employer": "Invented Works 01"], flags: ["plc"])])

        #expect(page.contains("Da 6 anni tiene in funzione gli impianti."))
        #expect(page.contains("Lavoro presso Invented Works 01"), "a line with a slot shows the person's answer")
        #expect(page.contains("From the person's answer."), "a line that needs an answer says so")
        #expect(page.contains("Typical of the trade, from ESCO: <a href=\"https://example.org/esco/1\""), "a typical line says where it comes from")
        #expect(page.contains("Typical of the trade, from ROME: I1603."), "a code that is no address is text")
        #expect(page.contains("Manutenzione di impianti <span lang=\"en\">(N-1 in elenco-prova, <a href=\"https://example.org/elenco\" rel=\"noopener noreferrer\" referrerpolicy=\"no-referrer\">official list</a>)"))
        #expect(page.contains("<section class=\"cv\" lang=\"it\">"), "each CV has the language of its wordings")
    }

    @Test("A line that needs a flag says so and still shows the entry its origin names, a source link with no referrer")
    func answerLineKeepsItsSource() throws {
        let page = try render(people: [PageFixtures.person("inv-a", flags: ["plc"])])
        let row = try #require(page.components(separatedBy: "<li class=\"line\"").first { $0.contains("Programmazione di controllori logici") })

        #expect(row.contains("From the person's answer. Line from O*NET: <a href=\"https://example.org/onet/2\" rel=\"noopener noreferrer\" referrerpolicy=\"no-referrer\">"))
    }

    @Test("A combining mark after a character that opens markup does not let it through")
    func combiningMarksAreEscaped() throws {
        let cv = try PageFixtures.cv(roleText: "<\u{301}script>x &\u{301}y")
        let page = try render(people: [PageFixtures.person("inv-b")], cv: cv)

        #expect(!page.contains("<\u{301}") && !page.contains("&\u{301}"))
        #expect(page.contains("&lt;\u{301}script&gt;x &amp;\u{301}y"))
    }

    @Test("A verdict of one market does not apply to the CV of another market of the same trade")
    func verdictOfAnotherMarket() throws {
        let verdicts = [Verdict(cv: PageFixtures.trade, market: .germany, person: "inv-a", line: "r1", wording: 2, verdict: .wrong, reason: "German reason")]
        let page = try render(people: [PageFixtures.person("inv-a")], verdicts: verdicts)

        #expect(page.contains("No line to show."))
        #expect(!page.contains("<h3 lang=\"en\">") && !page.contains("Second model: wrong. German reason"), "the German verdict is on no line")
        let own = [Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-a", line: "r1", wording: 2, verdict: .wrong, reason: "Italian reason")]
        #expect(try render(people: [PageFixtures.person("inv-a")], verdicts: own).contains("Italian reason"))
    }

    @Test("People with no CV and a CV with no people are named on the page")
    func unplacedOnThePage() throws {
        let page = try render(people: [PageFixtures.person("inv-a", trade: "maintenence-technician")])

        #expect(page.contains("<h2>Not placed</h2>"))
        #expect(page.contains("maintenence-technician: people with no CV of it-IT"))
        #expect(page.contains("maintenance-technician: a CV with no people"))
        #expect(!(try render(people: [PageFixtures.person("inv-a")])).contains("Not placed"))
    }

    @Test("A norm with no address says so, and an address that is no web address is never a link")
    func noLinkWithoutAddress() throws {
        let without = try render(people: [PageFixtures.person("inv-a")], norms: [PageFixtures.list(url: nil)])
        let script = try render(people: [PageFixtures.person("inv-a")], norms: [PageFixtures.list(url: "javascript:alert(1)")])

        #expect(without.contains("no address for the official list"))
        #expect(script.contains("no address for the official list"))
        #expect(!script.contains("javascript:"))
    }

    @Test("Two people of one trade read different wordings, and a person with no gender gets no gendered line")
    func differentWordingsAndNoGender() throws {
        let first = PageFixtures.person("inv-a")
        let second = PageFixtures.person("inv-b")
        let labels = try TradeCVPage.initialLabels(market: .italy, cvs: [PageFixtures.cv()], people: [first, second], norms: Self.norms, verdicts: nil)
        let wording = { (person: String) in labels.first { $0.person == person && $0.line == "r1" }?.wording }

        #expect(wording("inv-a") == 2)
        #expect(wording("inv-b") == 0)
        let page = try render(people: [first, second])
        #expect(page.contains("Verifica dei quadri di comando") && page.contains("Controllo periodico delle macchine"))
        #expect(!page.contains("Tecnico attento ai guasti") && !page.contains("Tecnica attenta ai guasti"), "no gender, no gendered line")
        #expect(!labels.contains { $0.line == "r2" })

        let feminine = try render(people: [PageFixtures.person("inv-a", gender: .feminine)])
        #expect(feminine.contains("Tecnica attenta ai guasti") && !feminine.contains("Tecnico attento ai guasti"))
    }

    @Test("With verdicts a line judged to fit is absent, a doubtful or wrong one shows its reason")
    func verdicts() throws {
        let people = [PageFixtures.person("inv-a"), PageFixtures.person("inv-b")]
        let verdicts = [
            Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-a", line: "r1", wording: 2, verdict: .doubtful, reason: "the plants are not the person's"),
            Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-a", line: "k1", wording: 0, verdict: .fits, reason: ""),
            Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-b", line: "r1", wording: 0, verdict: .wrong, reason: "no such work in Italy"),
        ]
        let page = try render(people: people, verdicts: verdicts)
        let labels = try TradeCVPage.initialLabels(market: .italy, cvs: [PageFixtures.cv()], people: people, norms: Self.norms, verdicts: verdicts)

        #expect(page.contains("Second model: doubtful. the plants are not the person&#39;s"))
        #expect(page.contains("Second model: wrong. no such work in Italy"))
        #expect(!page.contains("Lettura di schemi elettrici") && !page.contains("Interpretazione degli schemi"), "a line that fits is not shown")
        #expect(!page.contains("<h3 lang=\"en\">Norms</h3>"), "only the doubted lines are shown")
        #expect(labels.map(\.line) == ["r1", "r1"] && labels.map(\.person) == ["inv-a", "inv-b"])
    }

    @Test("A verdict on another wording of a line, or none at all, leaves the line out, and a person with no line is not shown")
    func verdictOfAnotherWording() throws {
        let people = [PageFixtures.person("inv-a"), PageFixtures.person("inv-b")]
        let verdicts = [Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-a", line: "r1", wording: 1, verdict: .wrong, reason: "stale")]

        let page = try render(people: people, verdicts: verdicts)

        #expect(!page.contains("Second model"))
        #expect(!page.contains("<h2>maintenance-technician"), "a person with no line is not shown")
        #expect(page.contains("No line to show."))
    }

    @Test("A verdict that is not fits and matches no line shown is listed on the page, one that fits is not")
    func unmatchedVerdictsOnThePage() throws {
        let people = [PageFixtures.person("inv-a")]
        let verdicts = [
            Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-a", line: "r1", wording: 2, verdict: .doubtful, reason: "matched"),
            Verdict(cv: "maintenence-technician", market: .italy, person: "inv-a", line: "r1", wording: 2, verdict: .wrong, reason: "cv typo"),
            Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-aa", line: "r1", wording: 2, verdict: .wrong, reason: "person <typo>"),
            Verdict(cv: PageFixtures.trade, market: .germany, person: "inv-a", line: "r1", wording: 2, verdict: .doubtful, reason: "market"),
            Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-a", line: "r1", wording: 1, verdict: .wrong, reason: "stale"),
            Verdict(cv: "nowhere", market: .italy, person: "inv-a", line: "r1", wording: 0, verdict: .fits, reason: ""),
        ]

        let page = try render(people: people, verdicts: verdicts)

        #expect(page.contains("Second model: doubtful. matched"))
        #expect(page.contains("<h2>Not placed</h2><ul>"
            + "<li>verdict wrong on maintenence-technician it-IT inv-a r1 wording 2: cv typo, matches no line of it-IT</li>"
            + "<li>verdict wrong on maintenance-technician it-IT inv-aa r1 wording 2: person &lt;typo&gt;, matches no line of it-IT</li>"
            + "<li>verdict doubtful on maintenance-technician de-DE inv-a r1 wording 2: market, matches no line of it-IT</li>"
            + "<li>verdict wrong on maintenance-technician it-IT inv-a r1 wording 1: stale, matches no line of it-IT</li></ul>"))
        #expect(!page.contains("nowhere"))
    }

    @Test("When every verdict misses, the page says so beside No line to show")
    func allVerdictsMiss() throws {
        let verdicts = [Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-b", line: "r1", wording: 0, verdict: .wrong, reason: "typo")]

        let page = try render(people: [PageFixtures.person("inv-a")], verdicts: verdicts)

        #expect(page.contains("No line to show."))
        #expect(page.contains("<li>verdict wrong on maintenance-technician it-IT inv-b r1 wording 0: typo, matches no line of it-IT</li>"))
    }

    @Test("The marks the page starts with are those of the page: a CV of another market or one the check refuses gives none")
    func initialMarksFollowThePageFilter() throws {
        let bad = try PageFixtures.cv(trade: "cook", roleText: "Cucina 200 coperti")
        let german = try TradeCV.decoded(from: Data(String(decoding: PageFixtures.cvJSON(trade: "baker"), as: UTF8.self)
            .replacingOccurrences(of: "it-IT", with: "de-DE").replacingOccurrences(of: "\"it\"", with: "\"de\"").utf8))
        let cvs = [bad, german, try PageFixtures.cv()]
        let people = [
            PageFixtures.person("inv-a"), PageFixtures.person("inv-a", trade: "cook"), PageFixtures.person("inv-a", trade: "baker"),
        ]

        let labels = TradeCVPage.initialLabels(market: .italy, cvs: cvs, people: people, norms: Self.norms, verdicts: nil)
        let page = TradeCVPage.page(market: .italy, cvs: cvs, people: people, norms: Self.norms, verdicts: nil)

        #expect(Set(labels.map(\.cv)) == [PageFixtures.trade])
        #expect(labels.count == 3, "the three lines of the one person with no gender and no flag")
        let start = try #require(page.range(of: "id=\"initial-labels\">"))
        let end = try #require(page.range(of: "</script>", range: start.upperBound..<page.endIndex))
        #expect(try JSONDecoder().decode([LabelEntry].self, from: Data(page[start.upperBound..<end.lowerBound].utf8)) == labels)
    }

    @Test("Every value from a CV, a person, a norm list or a verdict is escaped")
    func escapes() throws {
        let hostile = #"<img src=x onerror="a()"> & 'q'"#
        let cv = try PageFixtures.cv(trade: "t<b>", roleText: hostile, source: "https://example.org/?a=1&b=\"2\"")
        let person = PageFixtures.person("p<i>&", slots: ["years": "6", "employer": "</script><b>"], trade: "t<b>")
        let verdict = Verdict(cv: "t<b>", market: .italy, person: "p<i>&", line: "r1", wording: 0, verdict: .wrong, reason: "</script><x>")

        let withAll = try render(people: [person], cv: cv)
        let withVerdict = try render(people: [person], verdicts: [verdict], cv: cv)

        for page in [withAll, withVerdict] {
            #expect(!page.contains("<img") && !page.contains("<b>") && !page.contains("<i>") && !page.contains("<x>"))
            #expect(occurrences(of: "</script>", in: page) == 2, "only the page's own two script elements close")
            #expect(!page.contains("onerror=\""))
        }
        #expect(withAll.contains("&lt;img src=x onerror=&quot;a()&quot;&gt; &amp; &#39;q&#39;"))
        #expect(withAll.contains("t&lt;b&gt;") && withAll.contains("p&lt;i&gt;&amp;"))
        #expect(withAll.contains("href=\"https://example.org/?a=1&amp;b=&quot;2&quot;\""))
        #expect(withVerdict.contains("&lt;/script&gt;&lt;x&gt;"))
    }

    @Test("The marks the page starts with have one entry for each line shown, and the page holds the same JSON")
    func initialMarks() throws {
        let people = [PageFixtures.person("inv-a", gender: .masculine, flags: ["plc"]), PageFixtures.person("inv-b")]
        let labels = try TradeCVPage.initialLabels(market: .italy, cvs: [PageFixtures.cv()], people: people, norms: Self.norms, verdicts: nil)
        let page = try render(people: people)

        #expect(labels.count == occurrences(of: "class=\"line\"", in: page))
        #expect(labels.count == 8, "5 lines for the man with the PLC flag, 3 for the person with no gender and no flag")
        #expect(labels.allSatisfy { $0.mark == nil && $0.correction.isEmpty && $0.note.isEmpty })
        #expect(labels.first == LabelEntry(
            cv: PageFixtures.trade, person: "inv-a", line: "s-e", wording: 1, mark: nil, correction: "", note: ""))

        let start = try #require(page.range(of: "id=\"initial-labels\">"))
        let end = try #require(page.range(of: "</script>", range: start.upperBound..<page.endIndex))
        let embedded = try JSONDecoder().decode([LabelEntry].self, from: Data(page[start.upperBound..<end.lowerBound].utf8))
        #expect(embedded == labels)
        #expect(page[start.upperBound..<end.lowerBound].contains("\"mark\":null"), "an unmarked line has a null mark")
    }

    @Test("A CV the check refuses is left out and named, and the others stay")
    func leftOut() throws {
        let bad = try PageFixtures.cv(trade: "cook", roleText: "Cucina 200 coperti")
        let page = TradeCVPage.page(
            market: .italy, cvs: [bad, try PageFixtures.cv()], people: [PageFixtures.person("inv-a"), PageFixtures.person("inv-a", trade: "cook")],
            norms: Self.norms, verdicts: nil)

        #expect(page.contains("<h2>CVs left out</h2>") && page.contains("cook: the check found 1 error</li>"))
        #expect(page.contains("<h2>maintenance-technician <span class=\"who\">inv-a</span></h2>"))
        #expect(!page.contains("<h2>cook <span"))
    }

    @Test("A person whose answers are not the trade's is marked, and each line has a radio group, a field and a note")
    func wrongTrade() throws {
        let wrong = PageFixtures.person("inv-x", flags: ["haccp"])
        let page = try render(people: [wrong])

        #expect(page.contains("Answers outside this trade's form: flag haccp."))
        #expect(page.contains("<legend>Mark this line</legend>") && page.contains("<input type=\"radio\" name=\"mark-0\" value=\"good\">"))
        #expect(page.contains("<input type=\"radio\" name=\"mark-0\" value=\"bad\">"))
        #expect(page.contains("<textarea rows=\"2\" name=\"correction-0\">") && page.contains("<input type=\"text\" name=\"note-0\">"))
        #expect(page.contains("Content-Security-Policy") && !page.contains("src=\"http") && !page.contains("<link"))
    }
}
