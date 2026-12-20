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
    static let norms = [PageFixtures.list()]

    func render(
        people: [Person], verdicts: [Verdict]? = nil, cv: TradeCV? = nil, norms: [NormList] = PageTests.norms
    ) throws -> String {
        TradeCVPage.page(market: .italy, cvs: [try cv ?? PageFixtures.cv()], people: people, norms: norms, verdicts: verdicts)
    }

    @Test("Each person's filled lines are shown with their origin, and a norm with the link to its official page")
    func showsLinesOriginAndNorm() throws {
        let page = try render(people: [PageFixtures.person("inv-a", slots: ["years": "6", "employer": "Invented Works 01"], flags: ["plc"])])

        #expect(page.contains("Da 6 anni tiene in funzione gli impianti."))
        #expect(page.contains("Lavoro presso Invented Works 01"), "a line with a slot shows the person's answer")
        #expect(page.contains("From the person's answer."), "a line that needs an answer says so")
        #expect(page.contains("Typical of the trade, from ESCO: <a href=\"https://example.org/esco/1\""), "a typical line says where it comes from")
        #expect(page.contains("Typical of the trade, from ROME: I1603."), "a code that is no address is text")
        #expect(page.contains("<li><strong>Norma N-1</strong>: Manutenzione di impianti <span lang=\"en\">(N-1 in elenco-prova, <a href=\"https://example.org/N-1\" rel=\"noopener noreferrer\" referrerpolicy=\"no-referrer\">official page</a>)"), "a norm shows its short name first")
        #expect(page.contains("<section class=\"cv\" lang=\"it\">"), "each CV has the language of its wordings")
        #expect(page.contains("<h2>Mestiere maintenance-technician <span class=\"who\">inv-a</span></h2>"), "the heading is the name a list shows")
        #expect(page.contains("<p class=\"names\" lang=\"en\">Trade maintenance-technician; also found as <span lang=\"it\">manutentore, manutentrice</span>.</p>"))
    }

    @Test("A trade that names the job at a workplace shows each person's title and the name of their job")
    func showsTheNameOfTheJob() throws {
        let cv = try PageFixtures.cv(roleNames: """
            {"factory": {"shown": "Tecnico/tecnica di linea", "masculine": "Tecnico di linea",
                         "feminine": "Tecnica di linea"}}
            """)
        let page = try render(
            people: [
                PageFixtures.person("inv-a", gender: .feminine, employerTypes: ["factory"]),
                PageFixtures.person("inv-b"),
                PageFixtures.person("inv-c", employerTypes: ["factory"], picked: "cook"),
            ],
            cv: cv)
        let title = "Title <span lang=\"it\">Mestiere maintenance-technician</span>"

        #expect(page.contains(
            "<p class=\"role\" lang=\"en\">\(title); job named <span lang=\"it\">Tecnica di linea</span> after the "
                + "workplace.</p>"), "the job takes the workplace's name")
        #expect(page.contains("<p class=\"role\" lang=\"en\">\(title); job named the same.</p>"), "no workplace given")
        #expect(occurrences(of: "<p class=\"role\"", in: page) == 2, "a person of another trade has no title, no job")
    }

    @Test("The name of the job is escaped")
    func escapesTheNameOfTheJob() throws {
        let hostile = #"<img src=x onerror="a()"> & 'q'"#
        let cv = try PageFixtures.cv(roleNames: #"{"factory": {"shown": "\#(PageFixtures.jsonText(hostile))"}}"#)

        let page = try render(people: [PageFixtures.person("inv-a", employerTypes: ["factory"])], cv: cv)

        #expect(!page.contains("<img") && !page.contains("onerror=\""))
        #expect(page.contains(
            "job named <span lang=\"it\">&lt;img src=x onerror=&quot;a()&quot;&gt; &amp; &#39;q&#39;</span>"))
    }

    @Test("A trade that names nothing per workplace shows no job name, as before")
    func noJobNameWithoutTheMap() throws {
        let page = try render(people: [PageFixtures.person("inv-a", employerTypes: ["factory"])])

        #expect(!page.contains("class=\"role\""))
    }

    @Test("A line whose slot the person did not answer is left out of the page, as the tool prints the CV")
    func lineWithAGapIsLeftOut() throws {
        let page = try render(people: [PageFixtures.person("inv-a", slots: ["years": "6"])])

        #expect(page.contains("Da 6 anni tiene in funzione gli impianti."), "the lines the answers complete are shown")
        #expect(!page.contains("data-line=\"r4\""), "the line that names the employer waits for its answer")
    }

    @Test("A line that only a band narrows is typical of the trade, not the person's answer")
    func bandLineIsTypical() throws {
        let page = try render(people: [PageFixtures.person("inv-a", band: .senior)])
        let row = try #require(page.components(separatedBy: "<li class=\"line\"").first { $0.contains("data-line=\"r5\"") })

        #expect(row.contains("Typical of the trade, from written: pilot."), "a band is no answer the person gave")
    }

    @Test("A line that needs the person's one workplace is their answer; one that leaves that workplace out is not")
    func onlyWorkplaceLines() throws {
        let form = String(decoding: PageFixtures.cvJSON(), as: UTF8.self)
        let flag = #""requires": ["flag:plc"]"#, band = #""requires": ["band:senior"]"#
        try #require(occurrences(of: flag, in: form) == 1 && occurrences(of: band, in: form) == 1)
        let cv = try TradeCV.decoded(from: Data(form
            .replacingOccurrences(of: flag, with: #""requires": ["only:factory"]"#)
            .replacingOccurrences(of: band, with: #""requires": ["!only:factory"]"#).utf8))
        let people = [PageFixtures.person("inv-a", employerTypes: ["factory"]), PageFixtures.person("inv-b")]

        let rows = try render(people: people, cv: cv).components(separatedBy: "<li class=\"line\"")

        let only = try #require(rows.first { $0.contains("data-line=\"r3\"") }, "the factory alone: its line")
        let others = try #require(rows.first { $0.contains("data-line=\"r5\"") }, "no workplace: the other line")
        #expect(only.contains("From the person's answer."), "the one workplace is an answer the person gave")
        #expect(others.contains("Typical of the trade, from written: pilot."), "not having only it is no answer")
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

    @Test("Each norm links to the official page of its own entry, and the page never says an address is missing")
    func normLinksToItsEntry() throws {
        let page = try render(people: [PageFixtures.person("inv-a")], norms: Self.norms)

        #expect(page.contains("(N-1 in elenco-prova, <a href=\"https://example.org/N-1\" rel=\"noopener noreferrer\" referrerpolicy=\"no-referrer\">official page</a>)"))
        #expect(!page.contains("no address for the official list"))
    }

    @Test("A norm whose address is no web address is shown without a link, and says so")
    func noLinkWithoutWebAddress() throws {
        let script = try render(people: [PageFixtures.person("inv-a")], norms: [PageFixtures.list(entryURL: "javascript:alert(1)")])

        #expect(script.contains("no address for the norm"))
        #expect(!script.contains("javascript:"))
    }

    @Test("A person who picked another trade is shown with their own answers, and a message in place of a CV")
    func anotherTradeIsNotFilled() throws {
        let people = [PageFixtures.person("inv-c", flags: ["haccp"], picked: "cook")]
        let page = try render(people: people)

        #expect(page.contains(Self.noCV), "a short message stands where the CV would be")
        #expect(!page.contains("only their own answers are shown"), "the note for the owner gave way to the message")
        #expect(page.contains("Answers outside this trade's form: flag haccp."), "the answers the form cannot use are still listed")
        #expect(page.contains("Answers. gender: not given"), "their own answers are on the page")
        #expect(!page.contains("Da 6 anni tiene in funzione gli impianti.") && !page.contains("Controllo periodico delle macchine"))
        #expect(!page.contains("Manutenzione di impianti <span"), "the norms of the CV's trade are not theirs")
        let labels = TradeCVPage.initialLabels(
            market: .italy, cvs: [try PageFixtures.cv()], people: people, norms: Self.norms, verdicts: nil)
        #expect(labels.isEmpty, "no line, so nothing to mark")
    }

    @Test("A person who picked another trade is shown the same when their answers overlap the form, with no warning of outside answers")
    func anotherTradeWithOverlappingAnswers() throws {
        let page = try render(people: [PageFixtures.person("inv-c", flags: ["plc"], picked: "cook")])

        #expect(page.contains(Self.noCV))
        #expect(!page.contains("Answers outside this trade's form"), "nothing they answered is outside the form")
        #expect(!page.contains("Programmazione di controllori logici") && !page.contains("Manutenzione di impianti <span"))
    }

    /// The message that stands in place of the CV of a person who picked a trade the market has no CV of, the page's CV
    /// showing its trade as "Mestiere maintenance-technician".
    static let noCV = "<p class=\"no-cv\" lang=\"en\">No CV: these answers are of another trade, which has no CV of "
        + "it-IT yet, and do not fit this one (<span lang=\"it\">Mestiere maintenance-technician</span>).</p>"

    @Test("A person who picked another trade reads both trades by the names the market's CVs show, never by their ids")
    func anotherTradeIsNamedAsShown() throws {
        let baker = String(decoding: PageFixtures.cvJSON(trade: "baker", shown: "Bäcker/in"), as: UTF8.self)
        let german = try TradeCV.decoded(from: Data(baker
            .replacingOccurrences(of: "it-IT", with: "de-DE").replacingOccurrences(of: "\"it\"", with: "\"de\"").utf8))
        let cvs = [
            try PageFixtures.cv(shown: "Manutentore/manutentrice"),
            try PageFixtures.cv(trade: "cook", shown: "Cuoco/a"), german,
        ]
        let people = [
            PageFixtures.person("inv-c", picked: "cook"), PageFixtures.person("inv-d", picked: "baker"),
        ]

        let page = TradeCVPage.page(market: .italy, cvs: cvs, people: people, norms: Self.norms, verdicts: nil)
        // Compared as `String`: a `Substring` beside a `String` in `#expect` is false even when the text is the same.
        let messages = page.components(separatedBy: "<p class=\"no-cv\"").dropFirst()
            .map { String($0.prefix { $0 != "\n" }) }

        #expect(messages.count == 2)
        #expect(messages.first == #" lang="en">No CV: these answers are of another trade "#
            + #"(<span lang="it">Cuoco/a</span>) and do not fit this one "#
            + #"(<span lang="it">Manutentore/manutentrice</span>).</p>"#)
        #expect(messages.last == #" lang="en">No CV: these answers are of another trade, which has no CV of it-IT "#
            + #"yet, and do not fit this one (<span lang="it">Manutentore/manutentrice</span>).</p>"#,
            "a CV of another market does not name the trade on this market's page")
        #expect(messages.allSatisfy { message in
            ["cook", "baker", "maintenance-technician"].allSatisfy { !message.contains($0) }
        })
    }

    @Test("A person who picked a trade whose CV the check left out still reads it by the name that CV shows")
    func anotherTradeLeftOutIsNamedAsShown() throws {
        let leftOut = try PageFixtures.cv(trade: "cook", shown: "Cuoco/a", roleText: "Uso del forno 3")
        let cvs = [try PageFixtures.cv(shown: "Manutentore/manutentrice"), leftOut]

        let page = TradeCVPage.page(
            market: .italy, cvs: cvs, people: [PageFixtures.person("inv-c", picked: "cook")], norms: Self.norms,
            verdicts: nil)

        #expect(page.contains("<li>cook: the check found"), "the cook's CV is left out")
        #expect(page.contains(#"these answers are of another trade (<span lang="it">Cuoco/a</span>)"#))
    }

    @Test("A person of the trade with an answer outside the form keeps their lines, with the warning and no note of another trade")
    func sameTradeWithAnswerOutsideTheForm() throws {
        let page = try render(people: [PageFixtures.person("inv-a", flags: ["plc", "haccp"])])

        #expect(page.contains("Answers outside this trade's form: flag haccp."))
        #expect(!page.contains("class=\"no-cv\""), "a person of the trade is not said to be of another")
        #expect(page.contains("Programmazione di controllori logici") && page.contains("Manutenzione di impianti <span"))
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
        #expect(
            !page.contains("Lettura di schemi elettrici") && !page.contains("Interpretazione degli schemi")
                && !page.contains("Comprensione dei disegni tecnici"), "a line that fits is not shown")
        #expect(!page.contains("<h3 lang=\"en\">Norms</h3>"), "only the doubted lines are shown")
        #expect(labels.map(\.line) == ["r1", "r1"] && labels.map(\.person) == ["inv-a", "inv-b"])
    }

    @Test("A verdict on another wording of a line, or none at all, leaves the line out, and a person with no line is not shown")
    func verdictOfAnotherWording() throws {
        let people = [PageFixtures.person("inv-a"), PageFixtures.person("inv-b")]
        let verdicts = [Verdict(cv: PageFixtures.trade, market: .italy, person: "inv-a", line: "r1", wording: 1, verdict: .wrong, reason: "stale")]

        let page = try render(people: people, verdicts: verdicts)

        #expect(!page.contains("Second model"))
        #expect(!page.contains("<h2>Mestiere maintenance-technician"), "a person with no line is not shown")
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
            cv: PageFixtures.trade, person: "inv-a", line: "s-e", wording: 2, mark: nil, correction: "", note: ""))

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
        #expect(page.contains("<h2>Mestiere maintenance-technician <span class=\"who\">inv-a</span></h2>"))
        #expect(!page.contains("<h2>Mestiere cook <span"))
    }

    @Test("Each line has a radio group, a field and a note, and the page loads nothing from the network")
    func marksAndNoNetwork() throws {
        let page = try render(people: [PageFixtures.person("inv-x")])

        #expect(page.contains("<legend>Mark this line</legend>") && page.contains("<input type=\"radio\" name=\"mark-0\" value=\"good\">"))
        #expect(page.contains("<input type=\"radio\" name=\"mark-0\" value=\"bad\">"))
        #expect(page.contains("<textarea rows=\"2\" name=\"correction-0\">") && page.contains("<input type=\"text\" name=\"note-0\">"))
        #expect(page.contains("Content-Security-Policy") && !page.contains("src=\"http") && !page.contains("<link"))
    }
}
