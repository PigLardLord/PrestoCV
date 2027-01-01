import CVDesignCatalog
import CVDocumentModel
@testable import CVRendering
import CVRenderingTestSupport
import Foundation
import Testing

/// What the builder prints for a design that names a form of its own (#1052). A design that names none prints as before:
/// the goldens of the bundled designs hold that.
@Suite("#1052 · the forms of markup a design names")
struct MarkupFormRenderingTests {
    private func rendered(_ doc: CVDocument, _ set: (inout MarkupForms) -> Void = { _ in }) throws -> RenderedDocument {
        var forms = MarkupForms()
        set(&forms)
        return DocumentHTMLBuilder().render(doc, stylesheet: try stylesheet(forms: forms), palette: palette,
                                            headings: try headingsCatalog.headings(for: "en"))
    }

    // MARK: The header

    private static let ada = Person(name: "Ada", professionalTitle: "Engineer", email: "ada@example.com", phone: "+39 06",
                                    location: "Roma", website: "https://ada.example")

    private func beside(_ person: Person) throws -> RenderedDocument {
        try rendered(CVDocument(language: "en", person: person, sections: [])) { $0.header = .contactsBeside }
    }

    /// The header's markup without the drawings.
    private func header(_ person: Person) throws -> String {
        let html = try beside(person).html.replacing(#/<span class="cv-contact-icon">.*?</span>/#, with: "")
        return String(try #require(html.firstMatch(of: #/<header class="cv-header">(.*)</header>/#)?.1))
    }

    @Test("the first word of a name stands apart from the others", arguments: [
        ("Elena Marchetti", #"<span class="cv-name-first">Elena</span> <span class="cv-name-rest">Marchetti</span>"#),
        ("João  da Silva Santos", #"<span class="cv-name-first">João</span> <span class="cv-name-rest">da Silva Santos</span>"#),
        ("Madonna", #"<span class="cv-name-rest">Madonna</span>"#),
        ("Ada <Lovelace>", #"<span class="cv-name-first">Ada</span> <span class="cv-name-rest">&lt;Lovelace&gt;</span>"#)
    ])
    func name(name: String, markup: String) throws {
        #expect(try header(Person(name: name)) == #"<div class="cv-identity"><h1 class="cv-name">"# + markup + "</h1></div>")
    }

    @Test("the contacts are a group after the title, in the stacked header's order; an email may break after its @")
    func contacts() throws {
        func text(_ text: String) -> String { #"<span class="cv-contact-text">"# + text + "</span>" }
        let expected = #"<p class="cv-title">Engineer</p></div><div class="cv-contacts">"#
            + #"<p class="cv-contact">"# + text("ada@<wbr>example.com") + #"</p><p class="cv-phone">"# + text("+39 06")
            + #"</p><p class="cv-location">"# + text("Roma") + #"</p><a class="cv-website" href="https://ada.example">"#
            + text("https://ada.example") + "</a></div>"
        #expect(try header(Self.ada).hasSuffix(expected))
        #expect(try !header(Person(name: "Ada", email: "", website: "javascript:alert(1)")).contains("cv-contacts"))
    }

    @Test("each contact has the drawing of its kind, which holds no text")
    func icons() throws {
        let page = try beside(Self.ada)
        let drawings = page.html.matches(of: #/<span class="cv-contact-icon"><svg [^>]*aria-hidden="true">(.*?)</svg></span>/#)
            .map { String($0.1) }
        #expect(drawings.count == 4 && Set(drawings).count == 4)
        #expect(drawings.allSatisfy { $0.replacing(#/<[^>]*>/#, with: "").isEmpty })
        #expect(page.textNodes == ["Ada", "Engineer", "ada@example.com", "+39 06", "Roma", "https://ada.example"])
    }

    @Test("a long word of a header in two groups wraps, and only that form adds the rule")
    func longWords() throws {
        let doc = CVDocument(language: "en", person: Self.ada, sections: [])
        #expect(try beside(Self.ada).html.contains(".cv-header{overflow-wrap:anywhere}"))
        #expect(try !rendered(doc).html.contains(".cv-header{overflow-wrap:anywhere}"))
    }

    // MARK: Section titles

    @Test("a marked title holds its words in an element of their own, whose line reaches the title's")
    func markedTitle() throws {
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [.summary("Hello")])
        let marked = try rendered(doc) { $0.sectionTitle = .marked }, plain = try rendered(doc)
        let heading = try headingsCatalog.headings(for: "en").summary
        let words = #"<span class="cv-section-title-text">"# + heading + "</span>"
        #expect(marked.html.contains(#"<h2 class="cv-section-title">"# + words + "</h2>"))
        #expect(marked.html.contains(".cv-section-title-text{display:inline-block;margin-bottom:-1.5px}"))
        #expect(!plain.html.contains("cv-section-title-text") && plain.textNodes == marked.textNodes)
    }

    // MARK: Descriptions

    /// The description's paragraphs: what stands before the words, then the words.
    private func printed(_ description: String, _ form: DescriptionForm) throws -> [String] {
        let job = ExperienceItem(role: "Clerk", company: "Mill", description: description)
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [.experience([job])])
        let html = try rendered(doc) { $0.descriptions = form }.html
        return html.matches(of: #/<p class="(cv-entry-description[^"]*)">(.*?)</p>/#).map { "\($0.1)|\($0.2)" }
    }

    @Test("a description of two lines or more has a bullet before each, and one line has none")
    func bullets() throws {
        let item = #"cv-entry-description cv-entry-item|<span class="cv-entry-bullet">•</span>"#
        #expect(try printed("Invoices\n\nPayments", .bulleted) == [item + "Invoices", item + "Payments"])
        #expect(try printed("Invoices\n  \n", .bulleted) == ["cv-entry-description|Invoices"])
        #expect(try printed("Invoices\nPayments", .paragraphs) == ["cv-entry-description|Invoices", "cv-entry-description|Payments"])
    }

    /// Which lines of the description a bullet is drawn before.
    private func drawn(_ lines: [String]) throws -> [Bool] {
        let found = try printed(lines.joined(separator: "\n"), .bulleted)
        let bullet = #"<span class="cv-entry-bullet">•</span>"#
        let words = found.map { $0.replacing(/^[^|]*\|/, with: "").replacing(bullet, with: "") }
        #expect(words == lines.map { HTML.text($0).rendered })
        return found.map { $0.contains(bullet) }
    }

    @Test("a line that starts with its own mark prints as typed, with no bullet before it", arguments: [
        "• One", "•One", "◦One", "▪ One", "‣One", "●One", "- One", "-Filing", " – One", "–One", "* One", "*Nota", "— One", "· One",
        "- 5 beds", "✓ Done", "✓Done", "✔️ Done", "✅ Done",
        "➢ One", "► One", "■ One",
        "→ One", "> One", "+ One", "» One"
    ])
    func ownMarks(line: String) throws {
        #expect(try drawn([line, "Two"]) == [false, true])
    }

    @Test("a sign or a number that is part of the words is no mark", arguments: [
        "-5% of waste", "–5 degrees", "*5 stars", "—One", "·One", "1.5 million", "2019. One", "24 beds", "-",
        "+ 20 % sales", "> 50 guests", "+39 One", "§ 34 One",
        "€ 5 million", "« One »", "& One", "(One) two", "\"One\" two"
    ])
    func noMarks(line: String) throws {
        #expect(try drawn([line, "Two"]) == [true, true])
    }

    @Test("numbers that count the lines are marks", arguments: [
        ["1. One", "2. Two", "3. Three"], ["1) One", "2) Two"], ["1.) One", "2.) Two"], ["(1) One", "(2) Two"],
        ["1.One", "2.Two"], ["a) One", "b) Two"], (1...12).map { "\($0). One" }
    ])
    func numberedLines(lines: [String]) throws {
        #expect(try drawn(lines) == lines.map { _ in false })
    }

    @Test("a number that does not count the lines is part of the words", arguments: [
        ["24. Dezember im Dienst", "Planung"], ["1. Vorsitzender", "Kassenwart"],
        ["Planung", "2. Vorsitzender", "3. Platz"],
        ["1. Platz", "1. Platz"], ["1. Platz", "3. Platz"], ["a. One", "b. Two"], ["z) One", "Two"]
    ])
    func numbersInWords(lines: [String]) throws {
        #expect(try drawn(lines) == lines.map { _ in true })
    }

    @Test("lines between the numbered ones, and a list that starts again, keep the numbers as marks")
    func numbersAmongLines() throws {
        #expect(try drawn(["Duties:", "1. One", "more", "2. Two", "24. Dezember", "1) Four", "2) Five"])
            == [true, false, true, false, true, false, false])
    }

    @Test("a line with a mark of its own holds the same text in every form")
    func sameWords() throws {
        let job = ExperienceItem(role: "Clerk", company: "Mill", description: "•Four\n✓ Filing\n1. Payments\n2. Post")
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [.experience([job])])
        #expect(try rendered(doc) { $0.descriptions = .bulleted }.textNodes == rendered(doc).textNodes)
    }

    @Test("a bullet is no text of the person's")
    func bulletIsNoText() throws {
        let job = ExperienceItem(role: "Clerk", company: "Mill", description: "Invoices\nPayments")
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [.experience([job])])
        #expect(try rendered(doc) { $0.descriptions = .bulleted }.textNodes == rendered(doc).textNodes)
    }

    // MARK: Skills and interests

    @Test("skills and interests are set apart by a comma where the design asks, and profiles never are")
    func commas() throws {
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [
            .skills([SkillItem(name: "Excel", rating: 4), SkillItem(name: "Filing")]), .interests(["Poetry", "Chess"]),
            .profiles([ProfileLink(platform: "A", url: "https://a.example"), ProfileLink(platform: "B", url: "https://b.example")])
        ])
        let commas = try rendered(doc) { $0.inlineLists = .commas }, spaces = try rendered(doc)
        #expect(commas.html.contains(#"4/5</span></span>, <span class="cv-skill">Filing</span></section>"#))
        #expect(commas.html.contains(#"Poetry</span>, <span class="cv-interest">Chess</span></section>"#))
        #expect(commas.html.contains(#"</span></a> <a class="cv-profile""#))
        #expect(spaces.html.contains(#"Poetry</span> <span class="cv-interest">"#) && commas.textNodes == spaces.textNodes)
    }

    // MARK: Line height

    /// What the document prints after the font scheme's own properties.
    private func raised(_ css: String, _ fonts: FontScheme) throws -> String? {
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [])
        let html = DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(css), palette: palette, fonts: fonts,
                                               headings: try headingsCatalog.headings(for: "en"))
        return html.firstMatch(of: #/\.cv\{line-height:([0-9.]+)!important\}/#).map { String($0.1) }
    }

    @Test("the document's line height is the larger of the design's and the smallest Avenir needs", arguments: [
        (".cv{line-height:1.3}", "1.45"), ("main{line-height:1}", "1.45"),
        ("@media print{.cv-name,.cv{line-height:1.2}}", "1.45"),
        ("main.cv{line-height:1.2}.cv{line-height:1.6}", "1.6"),
        // The heavier rule wins in the page, yet the last is read: never under what the letters need
        ("main.cv{line-height:1.6}.cv{line-height:1.2}", "1.45"),
        (".cv{line-height:1.45}", nil), (".cv{line-height:1.6}", nil), (".cv{line-height:normal}", nil),
        (".cv{color:var(--color-text)}", nil),
        (".cv{line-height:1.5}.cv-name{line-height:1.1}", nil)
    ])
    func lineHeight(css: String, expected: String?) throws {
        #expect(try raised(css, .avenir) == expected)
    }

    @Test("a font scheme that needs no line height leaves the design's",
          arguments: FontScheme.allCases.filter { $0 != .avenir })
    func lineHeightOfTheOthers(fonts: FontScheme) throws {
        #expect(try raised(".cv{line-height:1}", fonts) == nil)
    }

    // MARK: Tones

    @Test("the palette's tones are defined only for a design that reads one", arguments: [
        (".cv-summary{background-color:var(--color-tint)}", true), (".cv-section-title{border-bottom:1pt solid var(--color-line)}", true),
        (".cv-summary{background-color:var(--color-background)}", false)
    ])
    func tones(css: String, defined: Bool) throws {
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [])
        let html = DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(css), palette: NamedPalette.slate.palette,
                                               headings: try headingsCatalog.headings(for: "en"))
        #expect(html.contains(":root{--color-tint:#EDF0F3;--color-line:#BDC5CD}") == defined)
    }
}
