import CVDesignCatalog
import CVDocumentModel
@testable import CVRendering
import CVRenderingTestSupport
import Testing

/// A design that names a side column (#469) together with the other forms of markup (#1052).
@Suite("#469 · a side column with the other forms of markup")
struct SideColumnFormsTests {
    private func rendered(_ doc: CVDocument) throws -> RenderedDocument {
        let design = try SideColumnDocument.designInEveryOtherForm()
        return DocumentHTMLBuilder().render(doc, stylesheet: design.stylesheet, palette: palette,
                                            headings: try headingsCatalog.headings(for: doc.language))
    }

    @Test("the header in two groups stands above both columns, whose titles, lists and entries have the design's forms")
    func markup() throws {
        let html = try rendered(fixture).html
        let header = try #require(html.range(of: #"<header class="cv-header"><div class="cv-identity">"#))
        let side = try #require(html.range(of: #"</div></header><div class="cv-columns"><aside class="cv-side">"#))
        let main = try #require(html.range(of: #"</aside><div class="cv-main">"#))
        #expect(header.upperBound < side.lowerBound && html[header.upperBound..<side.lowerBound].contains("cv-contact-icon"))
        for column in [html[side.upperBound..<main.lowerBound], html[main.upperBound...]] {
            let titles = column.ranges(of: #"<h2 class="cv-section-title">"#).count
            #expect(titles > 0 && column.ranges(of: #"<h2 class="cv-section-title"><span class="cv-section-title-text">"#).count == titles)
        }
        #expect(html[side.upperBound..<main.lowerBound].contains(#"</span>, <span class="cv-skill""#))
    }

    @Test("a long list keeps its bullets, two of them in the element that holds its head")
    func longList() throws {
        let duties = (1...6).map { "Duty \($0)" }.joined(separator: "\n")
        let job = ExperienceItem(role: "Role", company: "Firm", description: duties)
        let html = try rendered(CVDocument(language: "en", person: Person(name: "Ada"), sections: [.experience([job])])).html
        let start = try #require(html.firstMatch(of: #/<div class="cv-entry-start">(.*?Duty 2)<\/p><\/div><p class="([^"]*)">.*?Duty 3/#))
        #expect(start.1.hasPrefix(#"<div class="cv-entry-head">"#) && start.1.ranges(of: "cv-entry-bullet").count == 2)
        #expect(start.2 == "cv-entry-description cv-entry-item")
    }

    @Test("the base style holds the rules of every form and of the columns, and resets the last margins as deep as the markup goes")
    func baseStyle() throws {
        let html = try rendered(fixture).html
        let base = try #require(html.firstMatch(of: #/<style>([^<]*)</style>/#)?.1)
        let forms = try SideColumnDocument.designInEveryOtherForm().stylesheet.forms
        for rules in [HeaderMarkup.style(for: forms.header), DocumentHTMLBuilder.titleStyle(forms.sectionTitle),
                      DescriptionMarkup.style(for: forms.descriptions), DocumentHTMLBuilder.headStyle(forms.entryHead),
                      DocumentHTMLBuilder.columnStyle(forms.layout), PageBreakStyle.splitStyle(forms.layout)] {
            #expect(!rules.isEmpty && base.contains(rules))
        }
        #expect(BuilderTests.depthBelowMain(html.replacing(#/<svg .*?</svg>|<wbr>/#, with: "")) == DocumentHTMLBuilder.maxDepth(forms))
    }

    @Test("the header's texts are two groups, and the texts of the parts are the document's")
    func groups() throws {
        let printed = try rendered(fixture), columns = try #require(printed.columns)
        #expect(columns.header == [["Ada", "<Lovelace>", "Engineer"],
                                   ["ada@example.com", "+39 06 1234567", "Roma", "https://ada.example"]])
        #expect(columns.header.flatMap(\.self) + columns.side + columns.main == printed.textNodes)
    }
}

/// The header of the bundled design Line as iPhone, iPad and Mac print it: the contacts' lines stand beside the name and
/// the title, so a reader that goes row by row meets two of them before the title.
@Suite("#469 · the contacts beside the name, above two columns")
struct ColumnsUnderAHeaderInGroupsTests {
    private static let page = PDFBox(x: 0, y: 0, width: 595, height: 842)

    private func line(_ text: String, _ x: Double, _ y: Double, width: Double = 110, height: Double = 12.3) -> PDFTextLine {
        PDFTextLine(pageIndex: 0, text: text, box: PDFBox(x: x, y: y, width: width, height: height), glyphHeight: 10)
    }

    private let contacts = ["engineer@example.com", "+39 06 1234567", "Roma", "https://ada.example"]

    private func violations(_ header: [PDFTextLine], title: String = "Engineer") -> [ColumnViolation] {
        let columns = RenderedDocument.Columns(header: [["Ada", "Lovelace", title], contacts], side: ["Git"], main: ["Text"])
        let lines = header + [line("Git", 24, 600), line("Text", 220, 600)]
        return ColumnCompleteness.violations(in: PDFLayout(pages: [Self.page], lines: lines),
                                             of: RenderedDocument(html: "", textNodes: [], columns: columns), page: .a4)
    }

    private func contactLines(x: Double = 442, from top: Double = 774.67) -> [PDFTextLine] {
        contacts.enumerated().map { line($1, x, top - 17.62 * Double($0)) }
    }
    private var identity: [PDFTextLine] {
        [line("Ada Lovelace", 24, 755, width: 220, height: 40.11), line("Engineer", 24, 737.25, height: 15.4)]
    }

    @Test("the header is whole, though the title stands under two contacts and one of them starts with its word")
    func whole() { #expect(violations(identity + contactLines()) == []) }

    @Test("a contact centred beside a name of two lines, or under the name, is in its place")
    func elsewhere() {
        let tall = [line("Ada", 24, 755, height: 40), line("Lovelace", 24, 715, height: 40), line("Engineer", 24, 697)]
        #expect(violations(tall + contactLines(from: 765)) == [])
        #expect(violations(identity + contactLines(x: 24, from: 718)) == [])
    }

    @Test("a contact that is lost, or out of its order, is reported, and so is a lost title", arguments: 0..<4)
    func lostContact(index: Int) {
        var lines = contactLines()
        lines.remove(at: index)
        #expect(violations(identity + lines) == [.misplaced([contacts[index]])])
        #expect(violations([identity[0]] + contactLines()) != [])
        var swapped = contactLines()
        swapped[index].text = contacts[(index + 1) % 4]; swapped[(index + 1) % 4].text = contacts[index]
        #expect(violations(identity + swapped) != [])
    }

    @Test("contacts on the left of the name, or above it, are not where the document has them")
    func wrongSide() {
        let moved = [line("Ada Lovelace", 300, 755, width: 220, height: 40.11), line("Engineer", 300, 737.25)]
        #expect(violations(moved + contactLines(x: 24)) != [])
        let low = [line("Ada Lovelace", 24, 680, width: 220, height: 40.11), line("Engineer", 24, 662)]
        #expect(violations(low + contactLines(x: 24)) != [])
    }
}

/// The column check reads the PDF in the form of the completeness check (ADR 0051), and gives up as it does.
@Suite("#469 · what a side column reads back as")
struct ColumnReadBackTests {
    private static let page = PDFBox(x: 0, y: 0, width: 595, height: 842)

    private func line(_ text: String, _ x: Double, _ y: Double) -> PDFTextLine {
        PDFTextLine(pageIndex: 0, text: text, box: PDFBox(x: x, y: y, width: 90, height: 12), glyphHeight: 10)
    }

    private func document(_ side: [String]) -> RenderedDocument {
        RenderedDocument(html: "", textNodes: [], columns: .init(header: [["Ada"]], side: side, main: ["Text"]))
    }

    private func layout(_ side: [String]) -> PDFLayout {
        let lines = side.enumerated().map { line($1, 24, 700 - 14 * Double($0)) }
        return PDFLayout(pages: [Self.page], lines: [line("Ada", 24, 780), line("Text", 220, 700)] + lines)
    }

    private func misplaced(_ side: [String], printed: [String]) -> [ColumnViolation] {
        ColumnCompleteness.violations(in: layout(printed), of: document(side), page: .a4)
    }

    @Test("signs, radicals, capitals and letters drawn alike are in the side column as the page shows them", arguments: [
        (["🎯", "✔ Saldatura", "Git"], ["\u{FFFC}", "\u{FFFC} Saldatura", "Git"]),
        (["Controllo ✅ ogni giorno", "Git"], ["Controllo \u{FFFC} ogni giorno", "Git"]),
        (["Controllo ✅ ogni giorno", "Git"], ["Controllo", "\u{FFFC}", "ogni giorno", "Git"]),
        (["▪ Saldo telai", "▸ Giunti"], ["▪ Saldo telai", "‣ Giunti"]),
        (["工", "项目管理"], ["⼯", "项⽬管理"]),
        (["✔ Straßenbau", "Karl Weiß"], ["\u{FFFC} STRASSENBAU", "KARL WEISS"]),
        (["إدارة الوقت", "Weiß"], ["إدارة الوقت", "WEISS"]),
    ] as [([String], [String])])
    func readBack(side: [String], printed: [String]) { #expect(misplaced(side, printed: printed) == []) }

    @Test("words lost beside a sign, before it or after it, are reported, and so are words in the wrong order", arguments: [
        ["\u{FFFC} ogni giorno", "Git"], ["Controllo \u{FFFC}", "Git"], ["ogni giorno", "\u{FFFC} Controllo", "Git"],
    ])
    func lost(printed: [String]) {
        #expect(misplaced(["Controllo ✅ ogni giorno", "Git"], printed: printed) == [.misplaced(["Controllo ✅ ogni giorno"])])
    }

    @Test("a text that failed halfway leaves its words to the others")
    func restored() {
        #expect(misplaced(["Uno ✅ due", "Uno"], printed: ["Uno", "tre"]) == [.misplaced(["Uno ✅ due"])])
    }

    @Test("a check that runs out of its budget reports the texts, and never passes")
    func budget() {
        let side = ["Skills", "Git"], layout = layout(side)
        #expect(ColumnCompleteness.violations(in: layout, of: document(side), page: .a4, workBudget: 10_000) == [])
        #expect(ColumnCompleteness.violations(in: layout, of: document(side), page: .a4, workBudget: 20) != [])
    }

    @Test("texts made to be slow end at the budget", .timeLimit(.minutes(1)))
    func slowTexts() {
        let long = String(repeating: "a", count: 20_000)
        guard case .misplaced(let texts)? = misplaced([long + "b"], printed: [long, long]).last else {
            Issue.record("the texts passed")
            return
        }
        #expect(texts.first?.count == 20_001)
    }

    @Test("a cancelled check never passes")
    func cancelled() async {
        let found = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return misplaced(["Git"], printed: ["Git"])
        }.value
        #expect(found != [])
    }
}
