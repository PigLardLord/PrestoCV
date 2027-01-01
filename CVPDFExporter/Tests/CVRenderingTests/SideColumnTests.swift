import Testing
import Foundation
import CVDocumentModel
import CVDesignCatalog
@testable import CVRendering
import CVRenderingTestSupport

@Suite("#469 · which sections go in the side column")
struct SectionPlacementTests {
    private let person = Person(name: "Ada Example", professionalTitle: "Engineer", email: "ada@example.com",
                                phone: "000 000 0000", location: "Roma")
    private func placement(_ sections: [Section], beside kinds: Set<SideSection> = Set(SideSection.allCases),
                           person: Person? = nil) -> SectionPlacement {
        SectionPlacement(of: CVDocument(language: "en", person: person ?? self.person, sections: sections), beside: kinds)
    }
    private func skills(_ count: Int, _ name: String = "Skill") -> Section { .skills((0..<count).map { _ in SkillItem(name: name) }) }

    private let english = Section.languages([LanguageItem(language: "English", level: .b2)])

    @Test("the design's kinds go beside, the others stay, and each column keeps the document's order", arguments: [false, true],
          [[], [.skills], [.interests, .languages], Set(SideSection.allCases)] as [Set<SideSection>])
    func kinds(reversed: Bool, kinds: Set<SideSection>) {
        let sections = reversed ? fixture.sections.reversed() : fixture.sections, placed = placement(sections, beside: kinds)
        let named = Set(kinds.map(\.rawValue))
        #expect(placed.side == sections.filter { named.contains($0.kind) })
        #expect(placed.main == sections.filter { !named.contains($0.kind) })
    }

    /// The contacts take 6 of the 42 lines, a title 3: 33 are left for the entries of one section.
    @Test("a section too tall for the first page on its own stays in the main column, in its place, and the others go beside")
    func tooTall() {
        #expect(placement([skills(33)]).side == [skills(33)])
        let text = Section.summary("Text")
        let placed = placement([skills(34), english, text])
        #expect(placed.main == [skills(34), text] && placed.side == [english])
    }

    @Test("of two equal sections, the one that does not fit beside is kept in the main column")
    func equalSections() {
        let placed = placement([skills(20), skills(20)])
        #expect(placed.side == [skills(20)] && placed.main == [skills(20)])
    }

    @Test("when together they pass the first page, the last ones stay in the main column, in the document's order")
    func togetherTooTall() {
        let interests = Section.interests(["Poetry"]), text = Section.summary("Text")
        #expect(placement([skills(25), english, text, interests]).side == [skills(25), english, interests])
        let one = placement([skills(26), english, text, interests])
        #expect(one.side == [skills(26), english] && one.main == [text, interests])
        let two = placement([skills(30), english, text, interests])
        #expect(two.side == [skills(30)] && two.main == [english, text, interests])
        let last = placement([interests, english, text, skills(30)])
        #expect(last.side == [interests, english] && last.main == [text, skills(30)])
    }

    @Test("a text that wraps takes its lines, a certification its parts, and more contacts leave fewer")
    func measures() {
        let long = String(repeating: "a", count: 25)          // two lines of 24
        #expect(placement([skills(16, long)]).main.isEmpty && placement([skills(17, long)]).side.isEmpty)
        // Name, issuer, year, two lines of description, link and the gap: 7 lines each.
        let certification = CertificationItem(name: "Safety", issuer: "Board", year: 2021, url: "https://a.example", description: "One\nTwo")
        #expect(placement([.certifications(Array(repeating: certification, count: 4))]).main.isEmpty)
        #expect(placement([.certifications(Array(repeating: certification, count: 5))]).side.isEmpty)
        #expect(placement([skills(36)], person: Person(name: "Ada", email: "")).main.isEmpty)
        #expect(placement([skills(37)], person: Person(name: "Ada", email: "")).side.isEmpty)
    }
}

@Suite("#469 · the markup of a side column")
struct SideColumnTests {
    private func rendered(_ doc: CVDocument = fixture, head: EntryHead = .stacked,
                          layout: PageLayout = .sideColumn(Set(SideSection.allCases))) throws -> RenderedDocument {
        DocumentHTMLBuilder().render(doc, stylesheet: try stylesheet(entryHead: head, layout: layout), palette: palette,
                                     headings: try headingsCatalog.headings(for: "it"))
    }

    @Test("another layout moves the texts of a CV and never changes them", arguments: EntryHead.allCases, [
        .sideColumn([]), .sideColumn([.skills]), .sideColumn([.certifications, .interests]), .sideColumn(Set(SideSection.allCases)),
    ] as [PageLayout])
    func sameTexts(head: EntryHead, layout: PageLayout) throws {
        for document in [fixture, CVDocument(language: "it", person: fixture.person, sections: fixture.sections.reversed())] {
            let single = try rendered(document, head: head, layout: .single).textNodes
            #expect(try rendered(document, head: head, layout: layout).textNodes.sorted() == single.sorted())
        }
    }

    @Test("the text reads the contacts, the side column, the name, then the main column")
    func readingOrder() throws {
        let columns = try rendered()
        let order = ["ada@example.com", "https://ada.example", "Swift", "Poetry", "Ada <Lovelace>", "Engineer", "Writes {{title}} literally & <script>alert(1)</script>", "Tutored"]
        let places = order.compactMap { columns.textNodes.firstIndex(of: $0) }
        #expect(places.count == order.count && places == places.sorted())
        let printed = try #require(columns.columns)
        #expect(printed.side + printed.main == columns.textNodes && printed.main.first == "Ada <Lovelace>")
        #expect(try rendered(layout: .single).columns == nil)
        let html = columns.html
        let side = try #require(html.range(of: #"<main class="cv" data-schema="1"><div class="cv-columns"><aside class="cv-side"><div class="cv-contacts"><p"#))
        let main = try #require(html.range(of: #"</section></aside><div class="cv-main"><header class="cv-header"><h1"#))
        #expect(side.upperBound < main.lowerBound && html.hasSuffix("</section></div></div></main></body></html>"))
    }

    @Test("golden output: the fixture in two columns renders exactly to the reviewed HTML")
    func golden() throws {
        let html = try rendered(head: .twoLines).html
        try GoldenFile.updateIfRequested("fixture-side-column.html", with: html)
        let url = try #require(Bundle.module.url(forResource: "Golden/fixture-side-column", withExtension: "html"))
        #expect(html == (try String(contentsOf: url, encoding: .utf8)))
    }

    @Test("with nothing to put beside it, the side column is left out and the main one takes the page")
    func emptySide() throws {
        let doc = CVDocument(language: "it", person: Person(name: "Ada"), sections: [.summary("Text")])
        let html = try rendered(doc).html
        #expect(html.contains(#"<div class="cv-columns"><div class="cv-main"><header"#) && !html.contains("<aside"))
        #expect(html.contains(".cv-main:only-child{width:100%!important}"))
        // Contacts alone are enough for a side column, and so is a section.
        let phone = CVDocument(language: "it", person: Person(name: "Ada", phone: "000"), sections: [])
        #expect(try rendered(phone).html.contains(#"<aside class="cv-side"><div class="cv-contacts"><p class="cv-phone">000</p></div></aside>"#))
        let interest = CVDocument(language: "it", person: Person(name: "Ada"), sections: [.interests(["Poetry"])])
        #expect(try rendered(interest).html.contains(#"<aside class="cv-side"><section"#))
    }

    @Test("a year stands under its name in the side column, also when the design's heads have two lines")
    func stackedBeside() throws {
        let html = try rendered(head: .twoLines).html
        let columns = try #require(html.range(of: "</aside>"))
        #expect(html[..<columns.lowerBound].contains(#"<p class="cv-entry-subtitle">Apple</p><p class="cv-entry-period">2021</p>"#))
        #expect(!html[(try #require(html.range(of: "<aside"))).lowerBound..<columns.lowerBound].contains("cv-entry-title-line"))
        #expect(html[columns.upperBound...].contains("cv-entry-title-line"))
    }

    @Test("an entry of six descriptions or more keeps its head and first two in one element, which never breaks when it is not the first",
          arguments: EntryHead.allCases)
    func longEntries(head: EntryHead) throws {
        func entry(_ count: Int) -> ExperienceItem {
            ExperienceItem(role: "Role", company: "Firm", description: (1...count).map { "Duty \($0)" }.joined(separator: "\n"))
        }
        func html(_ count: Int, _ layout: PageLayout) throws -> String {
            try rendered(CVDocument(language: "it", person: Person(name: "Ada"), sections: [.experience([entry(1), entry(count)])]), head: head, layout: layout).html
        }
        let long = try html(6, .sideColumn([]))
        let start = try #require(long.firstMatch(of: #/<article class="cv-entry"><div class="cv-entry-start">(.*?Duty 2)<\/p><\/div><p class="cv-entry-description">Duty 3/#)?.1)
        #expect(start.contains(">Role</h3>") && start.contains("Firm") && start.contains("Duty 1"))
        let short = try html(5, .sideColumn([])), single = try html(6, .single)
        #expect(!short.contains(#"<div class="cv-entry-start""#) && !single.contains("cv-entry-start"))
        let later = ".cv-section-start~.cv-entry:has(>.cv-entry-start)"
        #expect(long.contains(later + "{break-inside:auto!important}.cv-entry-start{display:flow-root!important}"
            + later + ">.cv-entry-start{break-inside:avoid!important}"))
        #expect(!long.contains("height:170pt"))          // the reserve that leaves a head alone in narrow text
        #expect(long.contains(".cv-entry:has(>.cv-entry-start)>.cv-entry-description:nth-last-child(3)::after{content:\"\";display:block;height:60pt;"))
    }

    @Test("the document the native checks print has both columns and a long job's start", arguments: EntryHead.allCases)
    func nativeCheckDocument(head: EntryHead) throws {
        let design = try SideColumnDocument.design(head: head, topPadding: 24)
        let printed = DocumentHTMLBuilder().render(SideColumnDocument.document, stylesheet: design.stylesheet, palette: palette,
                                                   headings: try headingsCatalog.headings(for: "en"))
        let columns = try #require(printed.columns)
        #expect(columns.side.contains("Skill number 8") && columns.main.contains("Role4 Operations Manager"))
        #expect(printed.html.components(separatedBy: #"<div class="cv-entry-start""#).count == 4)
    }

    @Test("the base style lays the columns out as table cells of fixed widths and ends each at its last line", arguments: EntryHead.allCases)
    func baseStyle(head: EntryHead) throws {
        let html = try rendered(head: head).html
        let base = try #require(html.firstMatch(of: #/<style>([^<]*)</style>/#)?.1)
        #expect(base.contains(".cv-columns{display:table!important;table-layout:fixed!important;width:100%!important;"))
        #expect(base.contains(".cv-side,.cv-main{display:table-cell!important;vertical-align:top!important;box-sizing:border-box!important;"
            + "max-width:none!important;overflow-wrap:anywhere!important}"))
        // A third of the page: no margin or padding of the page stands beside the columns.
        #expect(base.contains("body{margin:0!important}.cv{margin:0!important;padding-left:0!important;padding-right:0!important;"))
        #expect(base.contains(".cv-side{width:33%!important}.cv-main{width:67%!important}"))
        #expect(base.contains(".cv-columns,.cv-side,.cv-main{padding-bottom:0!important}"))
        // The last elements of each column, as deep as the builder nests them there.
        let side = (1...4).map { ".cv-side" + String(repeating: ">:last-child", count: $0) }.joined(separator: ",")
        #expect(base.contains(side + "{margin-bottom:0!important}"))
        let reset = try #require(base.firstMatch(of: #/([^}]*)\{margin-bottom:0!important\}$/#)?.1)
        let depth = BuilderTests.depthBelowMain(html)
        #expect(depth == (head == .stacked ? 6 : 8))
        #expect(Set(reset.split(separator: ",").map(String.init))
            == Set((1...depth).map { ".cv" + String(repeating: ">:last-child", count: $0) }))
    }

    @Test("a design with one column gets none of it")
    func single() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        #expect(!html.contains("cv-columns") && !html.contains("cv-side") && !html.contains("cv-main") && !html.contains("<aside"))
    }
}

private extension Section {
    var kind: String {
        switch self {
        case .summary: "summary"
        case .experience: "experience"
        case .education: "education"
        case .skills: "skills"
        case .languages: "languages"
        case .certifications: "certifications"
        case .profiles: "profiles"
        case .interests: "interests"
        }
    }
}
