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
                           person: Person? = nil, under header: HeaderForm = .stacked) -> SectionPlacement {
        SectionPlacement(of: CVDocument(language: "en", person: person ?? self.person, sections: sections), beside: kinds, under: header)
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

    /// The header takes 9 of the 42 lines (5 of space, 2 for the name, 1 each for the title and the contacts) and a section's
    /// title 3: 30 are left for the entries of one section.
    @Test("a section too tall for the first page on its own stays in the main column, in its place, and the others go beside")
    func tooTall() {
        #expect(placement([skills(30)]).side == [skills(30)])
        let text = Section.summary("Text")
        let placed = placement([skills(31), english, text])
        #expect(placed.main == [skills(31), text] && placed.side == [english])
    }

    @Test("of two equal sections, the one that does not fit beside is kept in the main column")
    func equalSections() {
        let placed = placement([skills(15), skills(15)])
        #expect(placed.side == [skills(15)] && placed.main == [skills(15)])
    }

    @Test("when together they pass the first page, the last ones stay in the main column, in the document's order")
    func togetherTooTall() {
        let interests = Section.interests(["Poetry"]), text = Section.summary("Text")
        #expect(placement([skills(22), english, text, interests]).side == [skills(22), english, interests])
        let one = placement([skills(23), english, text, interests])
        #expect(one.side == [skills(23), english] && one.main == [text, interests])
        let two = placement([skills(27), english, text, interests])
        #expect(two.side == [skills(27)] && two.main == [english, text, interests])
        let last = placement([interests, english, text, skills(27)])
        #expect(last.side == [interests, english] && last.main == [text, skills(27)])
    }

    @Test("the side column starts under the header, so a taller header leaves it fewer lines")
    func header() {
        /// The most skills that stand beside under the header of this person.
        func room(_ person: Person) -> Int { (1...42).last { !placement([skills($0)], person: person).side.isEmpty } ?? 0 }
        #expect(room(Person(name: "Ada", email: "")) == 32)
        #expect(room(Person(name: "Ada", professionalTitle: "Engineer", email: "")) == 31)
        #expect(room(person) == 30)
        // In the largest type of a CV a line of the name holds 16 characters, and a name breaks between its words.
        func named(_ name: String) -> Int { room(Person(name: name, email: "")) }
        #expect(named("Ada Example Long") == 32 && named("Ada Example Longs") == 30)
        #expect(named("Maximiliana Example") == 30 && named("Ada Maximiliana Ada") == 30 && named("Maxima Maximiliana Maximiliana") == 28)
        #expect(named(String(repeating: "a", count: 17)) == 30 && named(String(repeating: "a", count: 28) + " Ada") == 30)
        // Contacts share their lines, four characters apart: 46 + 4 fill one, and a second contact starts another.
        let long = String(repeating: "a", count: 46)
        #expect(room(Person(name: "Ada", email: long)) == 31)
        #expect(room(Person(name: "Ada", email: long, phone: "000")) == 30)
        #expect(room(Person(name: "Ada", email: long, phone: "000", location: "Roma", website: long)) == 29)
    }

    /// 5 lines of space and 2 for the name leave 35, less a section's title of 3.
    @Test("contacts beside the name are counted one under the other, in lines of 25 characters (#1052)")
    func contactsBeside() {
        func room(_ person: Person) -> Int {
            (1...42).last { !placement([skills($0)], person: person, under: .contactsBeside).side.isEmpty } ?? 0
        }
        func text(_ count: Int) -> String { String(repeating: "a", count: count) }
        #expect(room(Person(name: "Ada", email: "")) == 32)
        #expect(room(person) == 28)
        #expect(room(Person(name: "Ada", professionalTitle: text(25), email: text(25))) == 30)
        #expect(room(Person(name: "Ada", professionalTitle: text(26), email: text(26))) == 28)
        #expect(room(Person(name: "Ada", email: text(900))) == 0)
    }

    /// 1,900 characters of title are 38 lines: with the 8 of space, name and contacts the header is taller than the page.
    @Test("under a header that fills the first page or passes it, nothing stands beside", arguments: [1_650, 1_700, 1_900, 20_000])
    func tallHeader(characters: Int) {
        let person = Person(name: "Ada", professionalTitle: String(repeating: "a", count: characters), email: "ada@example.com")
        let placed = placement([skills(1), english], person: person)
        #expect(placed.side == [] && placed.main == [skills(1), english])
    }

    @Test("a text that wraps takes its lines, and a certification its parts")
    func measures() {
        let long = String(repeating: "a", count: 25)          // two lines of 24
        #expect(placement([skills(15, long)]).main.isEmpty && placement([skills(16, long)]).side.isEmpty)
        // Name, issuer, year, two lines of description, link and the gap: 7 lines each.
        let certification = CertificationItem(name: "Safety", issuer: "Board", year: 2021, url: "https://a.example", description: "One\nTwo")
        #expect(placement([.certifications(Array(repeating: certification, count: 4))]).main.isEmpty)
        #expect(placement([.certifications(Array(repeating: certification, count: 5))]).side.isEmpty)
    }
}

@Suite("#469 · the markup of a side column")
struct SideColumnTests {
    private func rendered(_ doc: CVDocument = fixture, head: EntryHead = .stacked,
                          layout: PageLayout = .sideColumn(Set(SideSection.allCases))) throws -> RenderedDocument {
        DocumentHTMLBuilder().render(doc, stylesheet: try stylesheet(forms: MarkupForms(entryHead: head, layout: layout)), palette: palette,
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

    @Test("the text reads the name, the title, the contacts, the side column, then the main column")
    func readingOrder() throws {
        let columns = try rendered()
        let order = ["Ada <Lovelace>", "Engineer", "ada@example.com", "https://ada.example", "Swift", "Poetry", "Writes {{title}} literally & <script>alert(1)</script>", "Tutored"]
        let places = order.compactMap { columns.textNodes.firstIndex(of: $0) }
        #expect(places.count == order.count && places == places.sorted())
        let printed = try #require(columns.columns)
        #expect(printed.header.flatMap(\.self) + printed.side + printed.main == columns.textNodes)
        #expect(printed.header == [["Ada <Lovelace>", "Engineer", "ada@example.com", "+39 06 1234567", "Roma", "https://ada.example"]])
        #expect(printed.side.first == "Competenze" && printed.main.first == "Profilo professionale")
        #expect(try rendered(layout: .single).columns == nil)
        let html = columns.html
        let single = try rendered(layout: .single).html
        let start = try #require(single.range(of: #"<main class="cv" data-schema="1">"#)), end = try #require(single.range(of: "</header>"))
        // The header is the one of a CV in one column, and the columns follow it.
        let side = try #require(html.range(of: single[start.lowerBound..<end.upperBound] + #"<div class="cv-columns"><aside class="cv-side"><section"#))
        let main = try #require(html.range(of: #"</section></aside><div class="cv-main"><section"#))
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
        #expect(html.contains(#"</header><div class="cv-columns"><div class="cv-main"><section"#) && !html.contains("<aside"))
        #expect(html.contains(".cv-main:only-child{width:100%!important}"))
        #expect(try rendered(doc).columns == nil)
        // A section beside is enough for a side column, and a section that prints nothing is not.
        let interest = CVDocument(language: "it", person: Person(name: "Ada"), sections: [.interests(["Poetry"])])
        #expect(try rendered(interest).html.contains(#"<aside class="cv-side"><section"#))
        #expect(try rendered(interest).html.hasSuffix(#"</section></aside><div class="cv-main"></div></div></main></body></html>"#))
        let unsafe = CVDocument(language: "it", person: Person(name: "Ada"), sections: [.profiles([ProfileLink(platform: "Web", url: "javascript:1")]), .summary("Text")])
        #expect(try !rendered(unsafe).html.contains("<aside"))
        // With no section at all the header stands alone.
        let header = CVDocument(language: "it", person: Person(name: "Ada", phone: "000"), sections: [])
        #expect(try rendered(header).html.hasSuffix(#"<p class="cv-phone">000</p></header></main></body></html>"#))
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
            + "max-width:none!important;overflow-x:clip!important;overflow-y:visible!important;overflow-wrap:anywhere!important}"))
        // A third of the page: no margin or padding of the page stands beside the columns.
        #expect(base.contains("body{margin:0!important}.cv{margin:0!important;padding-left:0!important;padding-right:0!important;"))
        #expect(base.contains(".cv-side{width:33%!important}.cv-main{width:67%!important}"))
        #expect(base.contains(".cv-columns,.cv-side,.cv-main{padding-bottom:0!important}"))
        // What a column shows is its width: nothing beside its text but its own padding.
        #expect(base.contains(";margin-left:0!important;margin-right:0!important;padding-left:0!important;padding-right:0!important}"))
        #expect(base.contains(".cv,.cv-columns,.cv-side,.cv-main{border-left:0!important;border-right:0!important}"))
        #expect(base.contains(".cv::before{content:\"\";display:block;height:7pt}"))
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
