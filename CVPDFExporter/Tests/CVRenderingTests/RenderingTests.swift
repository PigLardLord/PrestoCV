import Testing
import Foundation
import CVDocumentModel
import CVDesignCatalog
@testable import CVRendering
import CVRenderingTestSupport
import CVBundledHeadings

let cleanCSS = ".cv-name{color:var(--color-primary)}.cv-entry-title{font-weight:600}.cv-section-title{text-transform:uppercase}"

func designData(_ css: String, id: String = "clean", entryHead: EntryHead = .stacked, layout: PageLayout = .single) -> Data {
    var manifest: [String: Any] = ["id": id, "name": "Clean", "version": "1.0.0", "description": "", "defaultPalette": "ink",
                                   "defaultFonts": "system", "markupContract": MarkupContract.version]
    if entryHead != .stacked { manifest["entryHead"] = entryHead.rawValue }
    if let sideSections = layout.sideSections { manifest["layout"] = layout.name; manifest["sideSections"] = sideSections }
    return try! JSONSerialization.data(withJSONObject: ["manifest": manifest, "cssContent": css])   // test fixture only
}

func stylesheet(_ css: String = cleanCSS, entryHead: EntryHead = .stacked,
                layout: PageLayout = .single) throws -> ValidatedStylesheet {
    try DesignPackageValidator().validate(designData(css, entryHead: entryHead, layout: layout)).stylesheet
}

let palette = Palette(primary: HexColor("#1F3A5F")!, text: HexColor("#111111")!, background: HexColor("#FFFFFF")!)!

/// The heading tables the package ships, read through the bundled adapter (ADR 0026).
let headingsCatalog = HeadingsCatalog(source: BundleHeadingTableSource())

let fixture = CVDocument(language: "it", person: Person(name: "Ada <Lovelace>", professionalTitle: "Engineer", email: "ada@example.com",
                                                        phone: "+39 06 1234567", location: "Roma", website: "https://ada.example"), sections: [
    .summary("Writes {{title}} literally & <script>alert(1)</script>"),
    .experience([ExperienceItem(role: "Analyst", company: "Babbage & Co", location: "London", period: DocumentPeriod(start: DocumentDate(year: 2019, month: 3), end: .present), description: "Line 1"),
                 ExperienceItem(role: "Clerk", company: "Old Firm", period: DocumentPeriod(start: DocumentDate(year: 2015), end: .unspecified))]),
    .education([EducationItem(degree: "Mathematics", school: "Home", period: DocumentPeriod(start: DocumentDate(year: 2010), end: .date(DocumentDate(year: 2014))),
                              description: "Tutored")]),
    .skills([SkillItem(name: "Swift", rating: 5), SkillItem(name: "Git")]),
    .languages([LanguageItem(language: "English", level: .native), LanguageItem(language: "Italiano", level: .b2)]),
    .certifications([CertificationItem(name: "Swift Certified", issuer: "Apple", year: 2021, url: "https://cert.example/1", description: "Concurrency")]),
    .profiles([ProfileLink(platform: "GitHub", url: "https://github.com/ada"), ProfileLink(platform: "Evil", url: "javascript:alert(1)")]),
    .interests(["Poetry"]),
])

@Suite("ADR 0011 · typed HTML builder")
struct BuilderTests {
    @Test("every field lands in its own section; no parent-context leak (#2)")
    func fieldsInPlace() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        #expect(html.contains(#"<p class="cv-entry-subtitle">Babbage &amp; Co</p>"#))
        #expect(html.contains(#"<h3 class="cv-entry-title">Mathematics</h3>"#))
        #expect(html.contains(#"<p class="cv-entry-subtitle">Home</p>"#))
        #expect(html.components(separatedBy: "Engineer").count == 2)        // title printed once, in the header only
        #expect(html.contains(#"<span class="cv-skill" data-rating="5">Swift&nbsp;<span class="cv-skill-level">5/5</span></span>"#))
        #expect(html.contains(#"<span class="cv-skill">Git</span>"#))         // no bare "0" rating (#21)
    }

    @Test("an entry prints what it has: a blank title, subtitle or issuer leaves no empty element")
    func blankEntryPartsAreOmitted() throws {
        let doc = CVDocument(language: "en", person: Person(name: "A"), sections: [
            .experience([ExperienceItem(role: "", company: "Co"), ExperienceItem(role: "Dev", company: "")]),
            .education([EducationItem(degree: "", school: "School"), EducationItem(degree: "Degree", school: "")]),
            .certifications([CertificationItem(name: "Cert", issuer: "")]),
        ])
        let html = DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        #expect(!html.contains("></h3>"))
        #expect(!html.contains("></p>"))
        #expect(html.contains(#"<h3 class="cv-entry-title">Dev</h3>"#))
        #expect(html.contains(#"<p class="cv-entry-subtitle">School</p>"#))
    }

    @Test("the person's line breaks reach the page: one paragraph per line in the summary and in every description (#21)")
    func lineBreaksArePreserved() throws {
        let doc = CVDocument(language: "en", person: Person(name: "A"), sections: [
            .summary("Summary one\nSummary two"),
            .experience([ExperienceItem(role: "Dev", company: "Co", description: "- led a team\n- shipped X\n\n  \n- fixed Y")]),
            .education([EducationItem(degree: "D", school: "S", description: "Thesis\nHonours")]),
            .certifications([CertificationItem(name: "C", issuer: "I", description: "Part one\nPart two")]),
        ])
        let rendered = DocumentHTMLBuilder().render(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        let html = rendered.html
        #expect(html.contains(#"<p class="cv-summary">Summary one</p></div><p class="cv-summary">Summary two</p>"#))   // the first goes with the title (#467)
        #expect(html.contains(#"<p class="cv-entry-description">- led a team</p><p class="cv-entry-description">- shipped X</p><p class="cv-entry-description">- fixed Y</p>"#))
        #expect(html.contains(#"<p class="cv-entry-description">Thesis</p><p class="cv-entry-description">Honours</p>"#))
        #expect(html.contains(#"<p class="cv-entry-description">Part one</p><p class="cv-entry-description">Part two</p>"#))
        #expect(!html.contains("\n"))
        #expect(rendered.textNodes.contains("Summary two"))
        #expect(!rendered.textNodes.contains { $0.contains("\n") })
    }

    @Test("user text is escaped and never re-parsed as template syntax (#21, R8)")
    func escaping() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        #expect(html.contains("Writes {{title}} literally &amp; &lt;script&gt;alert(1)&lt;/script&gt;"))
        #expect(!html.contains("<script>"))
        #expect(html.contains("Ada &lt;Lovelace&gt;"))
    }

    @Test("links that could mislead or execute are dropped (R8, security S1)", arguments: [
        "javascript:alert(1)", "JaVaScRiPt:alert(1)", " javascript:alert(1)", "java\tscript:alert(1)",
        "data:text/html,<script>", "vbscript:x", "https://ok.example/ with space", "//evil.example",
        "https://linkedin.com@example.org/", "http://@example.org", "https://аpple.com/", "https://example.org/\u{202E}fdp.exe",
        "https://example.org/\u{00A0}", "https:\\\\example.org\\x", "https://example.org/" + String(repeating: "a", count: 3000),
        "mailto:ada@example.com?bcc=all@example.org", "https:javascript:alert(1)", "https://example.org:8443/",
    ])
    func linkSchemes(url: String) throws {
        let doc = CVDocument(language: "en", person: Person(name: "A"), sections: [.profiles([ProfileLink(platform: "P", url: url)])])
        let html = DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        #expect(!html.contains("<a "))
    }

    @Test("safe links are kept in their parsed form", arguments: [
        "https://github.com/ada", "mailto:ada@example.com", "tel:+39-06-1234567", "http://example.org/path?q=1",
    ])
    func safeLinks(url: String) throws {
        let doc = CVDocument(language: "en", person: Person(name: "A"), sections: [.profiles([ProfileLink(platform: "P", url: url)])])
        let html = DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        #expect(startTags(in: html).contains { $0.name == "a" && $0.attributes["href"] == url })
    }

    @Test("a quote followed by a combining mark cannot break out of an attribute (review finding 1)")
    func combiningMarkAttributeInjection() throws {
        let hostile = "x\"\u{0301} onload=alert(1) y=\""
        let tag = startTags(in: HTML.element(.a, attributes: [(.href, hostile)], children: [.text("t")]).rendered).first
        #expect(tag.map { Set($0.attributes.keys) } == ["href"])
        #expect(tag?.attributes["href"]?.contains("onload") == true)   // the payload stays inside the value
    }

    @Test("an invalid language tag becomes 'und' instead of reaching an attribute")
    func languageTag() throws {
        let doc = CVDocument(language: "en\" onload=\"x", person: Person(name: "A"), sections: [])
        let html = DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        #expect(html.contains(#"<html lang="und">"#))
    }

    @Test("headings and dates follow the document language, not the device (R13)")
    func headings() throws {
        let it = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: fixture.language))
        #expect(it.contains(#"<html lang="it">"#))
        #expect(it.contains("Esperienza professionale"))
        #expect(it.contains("03/2019 – Oggi"))
        #expect(it.contains("2010 – 2014"))
        #expect(it.contains("Madrelingua"))
        #expect(try headingsCatalog.headings(for: "en-GB").experience == "Work experience")
    }

    @Test("an ended period with no end date is never printed as current (review: H1)")
    func unspecifiedEnd() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        #expect(html.contains(#"<p class="cv-entry-period">2015</p>"#))
        #expect(!html.contains("2015 – Oggi"))
    }

    @Test("unsupported languages are an error, never English; matching uses the whole primary subtag", arguments: ["ja", "fil", "fi", "e", "en_GB", "en-\n"])
    func unsupportedLanguage(tag: String) {
        #expect(throws: HeadingsCatalog.Failure.self) { _ = try headingsCatalog.headings(for: tag) }
    }

    @Test("every supported language has a complete heading table")
    func headingTablesComplete() throws {
        let languages = try headingsCatalog.supportedLanguages()
        #expect(languages == ["en", "it", "de", "es", "fr", "pt"])
        for tag in languages {
            _ = try headingsCatalog.headings(for: tag)
            let table = try #require(try headingsCatalog.table(tag))
            #expect(Set(table.keys) == Set(HeadingsCatalog.keys), "\(tag) has unknown or missing keys")
        }
    }

    @Test("a regional tag uses its language's table (#81)",
          arguments: [("de-CH", "Berufserfahrung"), ("es-419", "Experiencia laboral"), ("fr-CA", "Expérience professionnelle"),
                      ("pt-BR", "Experiência profissional"), ("pt-PT", "Experiência profissional")])
    func regionalTags(tag: String, experience: String) throws {
        #expect(try headingsCatalog.headings(for: tag).experience == experience)
    }

    @Test("a document in each new language prints its own headings, period end and native level (#81)",
          arguments: [("de", "Berufserfahrung", "Heute", "Muttersprache"), ("es", "Experiencia laboral", "Actualidad", "Lengua materna"),
                      ("fr", "Expérience professionnelle", "Aujourd’hui", "Langue maternelle"), ("pt", "Experiência profissional", "Presente", "Língua materna")])
    func newLanguages(tag: String, experience: String, present: String, native: String) throws {
        let doc = CVDocument(language: tag, person: fixture.person, sections: fixture.sections)
        let html = DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: tag))
        #expect(html.contains(#"<html lang="\#(tag)">"#))
        #expect(html.contains(#"<h2 class="cv-section-title">\#(experience)</h2>"#))
        #expect(html.contains("03/2019 – \(present)"))
        #expect(html.contains(#"<span class="cv-language-level">\#(native)</span>"#))
    }

    /// Golden test (R10): the committed file is the reviewed output. To change it on purpose, set
    /// UPDATE_GOLDEN=1, run once, and review the diff of Golden/fixture-it.html like code.
    @Test("golden output: the fixture renders exactly to the reviewed HTML")
    func golden() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        try GoldenFile.updateIfRequested("fixture-it.html", with: html)
        let url = try #require(Bundle.module.url(forResource: "Golden/fixture-it", withExtension: "html"))
        #expect(html == (try String(contentsOf: url, encoding: .utf8)))
    }

    @Test("contact fields, certifications and links are rendered in their contract classes; links print their destination")
    func contactAndCertifications() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        for needle in [#"<p class="cv-phone">+39 06 1234567</p>"#, #"<p class="cv-location">Roma</p>"#, #"<a class="cv-website" href="https://ada.example">https://ada.example</a>"#,
                       #"<section class="cv-section" data-section="certifications"><div class="cv-section-start"><h2 class="cv-section-title">Certificazioni</h2>"#,
                       #"<h3 class="cv-entry-title">Swift Certified</h3><p class="cv-entry-subtitle">Apple</p><p class="cv-entry-period">2021</p>"#,
                       #"<a class="cv-entry-link" href="https://cert.example/1">https://cert.example/1</a>"#,
                       #"<a class="cv-profile" href="https://github.com/ada"><span class="cv-profile-platform">GitHub</span> <span class="cv-profile-url">https://github.com/ada</span></a>"#] {
            #expect(html.contains(needle), "\(needle)")
        }
    }

    @Test("completeness counts occurrences: repeated, contained and duplicated values, and dates")
    func completenessOccurrences() throws {
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [
            .summary("I write Swift every day"),
            .experience([ExperienceItem(role: "Dev", company: "A", period: DocumentPeriod(start: DocumentDate(year: 2019), end: .present)),
                         ExperienceItem(role: "Dev", company: "A", period: DocumentPeriod(start: DocumentDate(year: 2015), end: .date(DocumentDate(year: 2018))))]),
            .skills([SkillItem(name: "Swift"), SkillItem(name: "Git")]),
        ])
        let rendered = DocumentHTMLBuilder().render(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        let full = rendered.textNodes.joined(separator: "\n")
        #expect(DocumentCompleteness.missing(in: full.uppercased(), expected: rendered.textNodes).isEmpty)          // case-insensitive
        // The Swift skill removed: "Swift" still appears in the summary, but one occurrence is missing.
        #expect(DocumentCompleteness.missing(in: full.replacingOccurrences(of: "\nSwift\n", with: "\n"), expected: rendered.textNodes) == ["Swift"])
        // One of two identical "Dev" entries removed.
        let oneDev = full.replacingOccurrences(of: "Dev\nA\n2015 – 2018", with: "")
        #expect(!DocumentCompleteness.missing(in: oneDev, expected: rendered.textNodes).isEmpty)
        // Every date removed.
        let noDates = full.replacingOccurrences(of: "2019 – Present", with: "").replacingOccurrences(of: "2015 – 2018", with: "")
        #expect(Set(DocumentCompleteness.missing(in: noDates, expected: rendered.textNodes)) == ["2019 – Present", "2015 – 2018"])
    }

    @Test("a field made of the end of one value and the start of the next does not count (final gate)")
    func completenessDistinctSpans() {
        #expect(DocumentCompleteness.missing(in: "Greg\nOfficer\nSkills", expected: ["Greg", "Officer", "Skills", "Go"]) == ["Go"])
        #expect(DocumentCompleteness.missing(in: "Greg\nOfficer\nSkills\nGo", expected: ["Greg", "Officer", "Skills", "Go"]).isEmpty)
        #expect(DocumentCompleteness.missing(in: "Dev A Dev", expected: ["Dev", "A", "Dev"]).isEmpty)
        #expect(DocumentCompleteness.missing(in: "Dev A", expected: ["Dev", "A", "Dev"]) == ["Dev"])
    }

    @Test("an intact document is complete even when one value runs into the next (final gate, delta)")
    func completenessNoFalseAlarm() {
        #expect(DocumentCompleteness.missing(in: "Ann\nAnna", expected: ["Ann", "Anna"]).isEmpty)
        #expect(DocumentCompleteness.missing(in: "Anna\nAnn", expected: ["Ann", "Anna"]).isEmpty)
        #expect(DocumentCompleteness.missing(in: "ababa", expected: ["aba", "ab"]).isEmpty)        // needs backtracking
        #expect(DocumentCompleteness.missing(in: "Ann", expected: ["Ann", "Anna"]) == ["Anna"])
        // Repeated values must not turn the search factorial (final gate, delta 2).
        let nodes = ["Anna", "An Naan"] + Array(repeating: "Paris", count: 9)
        #expect(DocumentCompleteness.missing(in: nodes.joined(separator: "\n"), expected: nodes).isEmpty)
        let many = ["Anna", "An Naan"] + Array(repeating: "Paris", count: 60) + Array(repeating: "Go", count: 40)
        #expect(DocumentCompleteness.missing(in: many.joined(separator: "\n"), expected: many).isEmpty)
        #expect(DocumentCompleteness.missing(in: many.dropLast().joined(separator: "\n"), expected: many) == ["Go"])
        // Overlapping repeated values with no whitespace between fields (fix check).
        let overlapping = Array(repeating: "aba", count: 15) + Array(repeating: "ab", count: 15)
        #expect(DocumentCompleteness.missing(in: String(repeating: "ababa", count: 15), expected: overlapping).isEmpty)
        #expect(!DocumentCompleteness.missing(in: String(repeating: "ababa", count: 14) + "abab", expected: overlapping).isEmpty)
    }

    @Test("an experience's location and an education's description are rendered (final gate)")
    func locationAndEducationDescription() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        #expect(html.contains(#"<p class="cv-entry-subtitle">Babbage &amp; Co</p><p class="cv-entry-location">London</p>"#))
        #expect(html.contains(#"<p class="cv-entry-description">Tutored</p>"#))
    }

    @Test("inline entries and a profile's parts are separated, so printed text never runs together")
    func inlineSeparators() throws {
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [
            .skills([SkillItem(name: "Swift"), SkillItem(name: "Git")]),
            .profiles([ProfileLink(platform: "GitHub", url: "https://github.com/ada"), ProfileLink(platform: "LinkedIn", url: "https://linkedin.com/in/ada")]),
            .interests(["Chess", "Running"]),
        ])
        let rendered = DocumentHTMLBuilder().render(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        let body = String(rendered.html[rendered.html.range(of: "<body>")!.upperBound...])
        let visible = body.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for phrase in ["Swift Git", "GitHub https://github.com/ada LinkedIn https://linkedin.com/in/ada", "Chess Running"] {
            #expect(visible.contains(phrase), "\(phrase)")
        }
        #expect(!rendered.textNodes.contains { $0.allSatisfy(\.isWhitespace) })            // separators are not fields
    }

    @Test("a rated skill prints its level as n/5 in a span of its own, tied to the name by a no-break space; an unrated skill prints its name only (#619)")
    func skillLevel() throws {
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [
            .skills([SkillItem(name: "Swift", rating: 4), SkillItem(name: "Git"), SkillItem(name: "Welding", rating: 1)]),
        ])
        let rendered = DocumentHTMLBuilder().render(doc, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "en"))
        #expect(rendered.html.contains(#"<span class="cv-skill" data-rating="4">Swift&nbsp;<span class="cv-skill-level">4/5</span></span> "#
                                       + #"<span class="cv-skill">Git</span> "#
                                       + #"<span class="cv-skill" data-rating="1">Welding&nbsp;<span class="cv-skill-level">1/5</span></span></section>"#))
        #expect(Array(rendered.textNodes.suffix(5)) == ["Swift", "4/5", "Git", "Welding", "1/5"])   // the no-break space is not a field
    }

    @Test("a section's start holds its title and first block; an inline section's start holds its title alone, its entries follow (#467)")
    func titleStartsWithFirstBlock() throws {
        let h = try headingsCatalog.headings(for: "it")
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: h)
        func start(_ kind: String, _ title: String) -> String {
            #"<section class="cv-section" data-section="\#(kind)"><div class="cv-section-start"><h2 class="cv-section-title">\#(title)</h2>"#
        }
        #expect(html.contains(start("summary", h.summary) + #"<p class="cv-summary">Writes {{title}} literally &amp; &lt;script&gt;alert(1)&lt;/script&gt;</p></div></section>"#))
        #expect(html.contains(start("experience", h.experience) + #"<article class="cv-entry"><h3 class="cv-entry-title">Analyst</h3>"#))
        #expect(html.contains(#"</article></div><article class="cv-entry"><h3 class="cv-entry-title">Clerk</h3>"#))
        #expect(html.contains(#"</p></div><p class="cv-language">Italiano "#))
        #expect(html.contains(start("skills", h.skills) + #"</div><span class="cv-skill" data-rating="5">Swift&nbsp;<span class="cv-skill-level">5/5</span></span> <span class="cv-skill">Git</span></section>"#))
        #expect(html.contains(start("profiles", h.profiles) + #"</div><a class="cv-profile" href="https://github.com/ada">"#))
        #expect(html.contains(start("interests", h.interests) + #"</div><span class="cv-interest">Poetry</span></section>"#))
        #expect(html.components(separatedBy: "<div").count - 1 == 8 && html.components(separatedBy: "<section").count - 1 == 8)
    }

    @Test("the base style keeps the start of a section whole and ends the document at its last line, whatever the design says (#467)")
    func baseStyleKeepsAndEnds() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        let base = try #require(html.firstMatch(of: #/<style>([^<]*)</style>/#)?.1)
        // A title, kept whole, reserves room for what may follow its last line at a page's foot: its bottom padding and
        // margin and its bottom border at the contract's limits, then the next line, or at least 150pt above a
        // description (bundled designs: 23pt, 143pt). All but 1px is given back, so a pushed reserve makes the title
        // cross the page's end.
        let reserve = "calc(2*max(1em,12pt) + max(0.3em,4pt) + max(2.5em,30pt))"
        let descriptionReserve = "calc(2*max(1em,12pt) + max(0.3em,4pt) + max(2.5em,150pt))"
        // An iPhone's text autosizing is off: with it, the iOS print path left titles alone at a page's foot.
        #expect(base.contains("html{-webkit-text-size-adjust:none!important}"))
        let spacing = MarkupContract.titleBottomSpacing, border = MarkupContract.borderWidth
        #expect([spacing.em, spacing.pt, border.em, border.pt] == [1, 12, 0.3, 4])
        #expect(base.contains(".cv-section-start>.cv-section-title{display:flow-root!important;break-inside:avoid!important}"))
        #expect(base.contains(#".cv-section-title::after{content:"";display:block;height:\#(reserve);margin-bottom:calc(1px - \#(reserve));break-inside:avoid}"#))
        #expect(base.contains(".cv-section-start:has(>.cv-entry>.cv-entry-description)>.cv-section-title::after"
                              + "{height:\(descriptionReserve);margin-bottom:calc(1px - \(descriptionReserve))}"))
        // No forced break separates a title from what follows it.
        #expect(base.contains(".cv-section-title{break-after:auto!important}.cv-section-title~*,.cv-section-title~* *{break-before:auto!important}"
                              + ".cv-section-start:has(>.cv-section-title:only-child){break-after:auto!important}"
                              + ".cv-section-start:has(>.cv-section-title:only-child)+*{break-before:auto!important}"))
        #expect(base.contains(".cv-section-start{break-inside:avoid!important}.cv-section-start>*{break-inside:auto!important}"))
        // A start whose first entry has a description breaks where it falls: its reserve keeps the head under the title,
        // and moved whole, it left most of a page empty (#620).
        #expect(base.contains(".cv-section-start:has(>.cv-entry>.cv-entry-description){break-inside:auto!important}"))
        #expect(base.contains("body,.cv{margin-bottom:0!important}") && base.contains(".cv{padding-bottom:0!important}"))
        // The last element at every depth the builder nests below `main.cv` has no bottom margin: the fixture has every kind of section.
        let reset = try #require(base.firstMatch(of: #/([^}]*)\{margin-bottom:0!important\}$/#)?.1)
        let chains = (1...Self.depthBelowMain(html)).map { ".cv" + String(repeating: ">:last-child", count: $0) }
        #expect(Set(reset.split(separator: ",").map(String.init)) == Set(chains))
    }

    @Test("the base style splits a long later entry between two lines, two on each side (#467)")
    func baseStyleSplitsLongEntries() throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        let base = try #require(html.firstMatch(of: #/<style>([^<]*)</style>/#)?.1)
        let constants: [Int] = [DocumentHTMLBuilder.longEntryDescriptions, DocumentHTMLBuilder.entryHeadReservePoints,
                                DocumentHTMLBuilder.entryTailReservePoints]
        #expect(constants == [6, 170, 60])
        let d = ".cv-entry-description"
        let long = ".cv-entry:has(>\(d)+\(d)+\(d)+\(d)+\(d)+\(d))", later = ".cv-section-start~\(long)"
        func reserve(_ block: String, _ points: Int) -> String {
            block + "{display:flow-root!important;break-inside:avoid!important}"
                + block + #"::after{content:"";display:block;height:\#(points)pt;margin-bottom:calc(1px - \#(points)pt);break-inside:avoid}"#
        }
        // A later long entry may break inside; its head holds the room for the rest of the head and two lines, and its third
        // description from the end the room for the last two.
        let split = later + "{break-inside:auto!important}" + reserve(later + ">:first-child", 170)
            + reserve("\(long)>\(d):nth-last-child(3)", 60)
        #expect(base.contains(split))
        // The reset of the last elements still wins over the split rules.
        let reset = try #require(base.range(of: "body,.cv{margin-bottom:0!important}"))
        #expect(try #require(base.range(of: split)).upperBound <= reset.lowerBound)
    }

    @Test("the base style makes every entry a block and keeps a later one whole, whatever the design says (#638)",
          arguments: [cleanCSS, ".cv-entry{display:grid;grid-template-columns:1fr 1fr;column-gap:3pt}",
                      ".cv-entry{display:flex;flex-direction:column;column-gap:3pt;break-inside:auto}"])
    func baseStyleKeepsShortEntriesWhole(css: String) throws {
        let html = DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(css), palette: palette,
                                               headings: try headingsCatalog.headings(for: "it"))
        let base = try #require(html.firstMatch(of: #/<style>([^<]*)</style>/#)?.1)
        // Printed across pages, a flex or grid entry is cut through its lines: every entry is a block.
        let block = try #require(base.range(of: ".cv-entry{display:block!important}"))
        // An entry after its section's first is kept whole, whether the design keeps it whole, lets it break or says
        // nothing. The split rule of a long later entry is more specific, and comes after it.
        let whole = try #require(base.range(of: ".cv-section-start~.cv-entry{break-inside:avoid!important}"))
        let split = try #require(base.range(of: ".cv-section-start~.cv-entry:has("))
        #expect(block.upperBound <= split.lowerBound && whole.upperBound <= split.lowerBound)
        // The first entry keeps the rules of its section's start: nothing in the base style keeps it whole.
        #expect(!base.contains(".cv-section-start>.cv-entry{"))
    }

    /// The `~` rules of the split style rely on this: in a section of blocks, the first entry is inside `div.cv-section-start`
    /// and every later entry is a sibling of that div, a child of the section.
    @Test("the first entry of a blocks section is in its start div and the later entries follow the div as siblings")
    func entriesAfterTheStartAreSiblingsOfIt() throws {
        let document = CVDocument(language: "it", person: Person(name: "Ada"), sections: [
            .experience([ExperienceItem(role: "A", company: "X"), ExperienceItem(role: "B", company: "Y"), ExperienceItem(role: "C", company: "Z")]),
            .education([EducationItem(degree: "D", school: "S"), EducationItem(degree: "E", school: "T")]),
        ])
        let html = DocumentHTMLBuilder().build(document, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        // For each `article.cv-entry`: its section, the class of its parent and whether it is inside a start div.
        var open: [String] = [], entries: [(section: String, parent: String, inStart: Bool)] = []
        var section = ""
        for tag in html[(try #require(html.range(of: "<main"))).lowerBound...].matches(of: #/<(/?)([a-z0-9]+)([^>]*)>/#) {
            if !tag.1.isEmpty { if open.popLast() == nil { break }; continue }   // past `</main>`
            let cls = tag.3.firstMatch(of: #/class="([^"]*)"/#).map { String($0.1) } ?? ""
            if let kind = tag.3.firstMatch(of: #/data-section="([^"]*)"/#)?.1 { section = String(kind) }
            if cls == "cv-entry" { entries.append((section, open.last ?? "", open.contains("cv-section-start"))) }
            open.append(cls)
        }
        #expect(entries.map(\.section) == ["experience", "experience", "experience", "education", "education"])
        // The first entry of each section is a child of the start div; the others are children of the section.
        #expect(entries.map(\.parent) == ["cv-section-start", "cv-section", "cv-section", "cv-section-start", "cv-section"])
        #expect(entries.map(\.inStart) == [true, false, false, true, false])
    }

    /// How deep the elements nest below `main.cv`: 1 for a section, 2 for what a section holds, and so on. Text is escaped,
    /// so every `<` opens a tag.
    static func depthBelowMain(_ html: String) -> Int {
        guard let main = html.range(of: "<main") else { return 0 }
        var depth = 0, deepest = 0
        for tag in html[main.lowerBound...].matches(of: #/<(/?)[a-z0-9]+/#) {
            if tag.1.isEmpty { depth += 1; deepest = max(deepest, depth) } else { depth -= 1 }
        }
        return deepest - 1
    }

    @Test("a PDF that keeps link labels but loses their destinations is incomplete")
    func completenessLinkDestinations() throws {
        let rendered = DocumentHTMLBuilder().render(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
        let full = rendered.textNodes.joined(separator: "\n")
        #expect(DocumentCompleteness.missing(in: full, expected: rendered.textNodes).isEmpty)
        let noDestinations = ["https://ada.example", "https://cert.example/1", "https://github.com/ada"]
            .reduce(full) { $0.replacingOccurrences(of: $1, with: "") }
        // Occurrences count substrings too, so "GitHub" and "Git" inside the removed URL are reported as well.
        #expect(Set(DocumentCompleteness.missing(in: noDestinations, expected: rendered.textNodes)).isSuperset(of: ["https://ada.example", "https://cert.example/1", "https://github.com/ada"]))
    }
}

/// A design chooses the form of an entry's head in its manifest (#644). The two-line form puts the title and the dates on
/// one line and the organisation and the place on the next, and its markup is in that order, which is the PDF's text.
@Suite("#644 · entry heads")
struct EntryHeadTests {
    func built(_ doc: CVDocument = fixture, _ head: EntryHead = .stacked, language: String = "it",
               layout: PageLayout = .single) throws -> String {
        DocumentHTMLBuilder().build(doc, stylesheet: try stylesheet(entryHead: head, layout: layout), palette: palette,
                                    headings: try headingsCatalog.headings(for: language))
    }

    func baseStyle(of html: String) throws -> Substring {
        try #require(html.firstMatch(of: #/<style>([^<]*)</style>/#)?.1)
    }

    @Test("a two-line head holds the title and the dates, then the organisation and the place, in reading order")
    func twoLines() throws {
        let rendered = DocumentHTMLBuilder().render(fixture, stylesheet: try stylesheet(entryHead: .twoLines),
                                                    palette: palette, headings: try headingsCatalog.headings(for: "it"))
        let html = rendered.html
        #expect(html.contains([#"<article class="cv-entry"><div class="cv-entry-head"><div class="cv-entry-title-line">"#,
                                #"<h3 class="cv-entry-title">Analyst</h3>"#,
                                #"<p class="cv-entry-period">03/2019 – Oggi</p></div>"#,
                                #"<p class="cv-entry-subtitle-line"><span class="cv-entry-subtitle">Babbage &amp; Co</span>"#,
                                #" · <span class="cv-entry-location">London</span></p></div>"#,
                                #"<p class="cv-entry-description">Line 1</p></article>"#].joined()))
        #expect(html.contains([#"<h3 class="cv-entry-title">Clerk</h3><p class="cv-entry-period">2015</p></div>"#,
                                #"<p class="cv-entry-subtitle-line"><span class="cv-entry-subtitle">Old Firm</span></p>"#,
                                #"</div></article>"#].joined()))
        #expect(html.contains([#"<h3 class="cv-entry-title">Mathematics</h3>"#,
                                #"<p class="cv-entry-period">2010 – 2014</p></div>"#,
                                #"<p class="cv-entry-subtitle-line"><span class="cv-entry-subtitle">Home</span></p></div>"#,
                                #"<p class="cv-entry-description">Tutored</p></article>"#].joined()))
        #expect(html.contains([#"<h3 class="cv-entry-title">Swift Certified</h3><p class="cv-entry-period">2021</p></div>"#,
                                #"<p class="cv-entry-subtitle-line"><span class="cv-entry-subtitle">Apple</span></p></div>"#,
                                #"<p class="cv-entry-description">Concurrency</p>"#,
                                #"<a class="cv-entry-link" href="https://cert.example/1">https://cert.example/1</a>"#,
                                #"</article>"#].joined()))
        // The text reads the title, the dates, the organisation, the place; the middle dot is not a field.
        let nodes = rendered.textNodes
        let analyst = try #require(nodes.firstIndex(of: "Analyst"))
        #expect(Array(nodes[analyst..<(analyst + 5)]) == ["Analyst", "03/2019 – Oggi", "Babbage & Co", "London", "Line 1"])
        #expect(!nodes.contains { $0.contains("·") })
    }

    @Test("a two-line head leaves out a part with no value, its dot too, and a line with no part")
    func twoLinesLeaveOutWhatIsMissing() throws {
        let doc = CVDocument(language: "en", person: Person(name: "A"), sections: [
            .experience([
                ExperienceItem(role: "", company: "", location: "Rome"),
                ExperienceItem(role: "Dev", company: ""),
                ExperienceItem(role: "", company: "Co", location: nil,
                               period: DocumentPeriod(start: DocumentDate(year: 2020), end: .unspecified)),
                ExperienceItem(role: "", company: "", description: "Only"),
            ]),
        ])
        let html = try built(doc, .twoLines, language: "en")
        let head = #"<article class="cv-entry"><div class="cv-entry-head">"#
        #expect(html.contains([head, #"<p class="cv-entry-subtitle-line"><span class="cv-entry-location">Rome</span></p>"#,
                                #"</div></article>"#].joined()))
        #expect(html.contains([head, #"<div class="cv-entry-title-line"><h3 class="cv-entry-title">Dev</h3></div></div>"#,
                                #"</article>"#].joined()))
        #expect(html.contains([head, #"<div class="cv-entry-title-line"><p class="cv-entry-period">2020</p></div>"#,
                                #"<p class="cv-entry-subtitle-line"><span class="cv-entry-subtitle">Co</span></p>"#,
                                #"</div></article>"#].joined()))
        #expect(html.contains(#"<article class="cv-entry"><p class="cv-entry-description">Only</p></article>"#))
        #expect(!html.contains("·"), "no dot without a part on each side")
    }

    @Test("a design that names no form keeps the stacked head, the markup every design had")
    func stacked() throws {
        let html = try built()
        #expect(html.contains([#"<article class="cv-entry"><h3 class="cv-entry-title">Analyst</h3>"#,
                                #"<p class="cv-entry-subtitle">Babbage &amp; Co</p><p class="cv-entry-location">London</p>"#,
                                #"<p class="cv-entry-period">03/2019 – Oggi</p><p class="cv-entry-description">Line 1</p>"#,
                                #"</article>"#].joined()))
        #expect(!html.contains("cv-entry-head") && !html.contains("cv-entry-title-line") && !html.contains("·"))
    }

    @Test("the base style keeps a two-line head whole and ends the document at its last line at the head's depth")
    func baseStyle() throws {
        let html = try built(fixture, .twoLines)
        let base = try baseStyle(of: html)
        let keep = try #require(base.range(of: ".cv-entry-head{break-inside:avoid!important}"))
        #expect(keep.upperBound <= (try #require(base.range(of: "body,.cv{margin-bottom:0!important}"))).lowerBound)
        let reset = try #require(base.firstMatch(of: #/([^}]*)\{margin-bottom:0!important\}$/#)?.1)
        let depth = BuilderTests.depthBelowMain(html)
        #expect(depth == 6)
        let lastChildren = (1...depth).map { ".cv" + String(repeating: ">:last-child", count: $0) }
        #expect(Set(reset.split(separator: ",").map(String.init)) == Set(lastChildren))
        // The stacked base style is the one the designs had: no rule for a head it does not print.
        #expect(!(try baseStyle(of: try built())).contains("cv-entry-head"))
    }

    /// The contract's classes are the page's (`MarkupContractPageTests`), so this holds the page to what the builder
    /// prints: the fixture has every kind of section and every field.
    @Test("the builder prints only the contract's classes and elements, and the forms and layouts together print every one of them")
    func classesAreTheContracts() throws {
        var document = fixture
        document.sections.append(.experience([ExperienceItem(role: "Long", company: "Firm", description: "1\n2\n3\n4\n5\n6")]))
        func printed(_ head: EntryHead, _ layout: PageLayout = .single) throws -> (classes: Set<String>, elements: Set<String>) {
            let html = try built(document, head, layout: layout)
            let body = html[(try #require(html.range(of: "<main"))).lowerBound...]
            return (Set(body.matches(of: #/class="([^"]*)"/#).flatMap { $0.1.split(separator: " ").map(String.init) }),
                    Set(body.matches(of: #/<([a-z0-9]+)/#).map { String($0.1) }))
        }
        let stacked = try printed(.stacked), twoLines = try printed(.twoLines)
        let columns = try printed(.twoLines, .sideColumn(Set(SideSection.allCases)))
        let columnClasses: Set<String> = ["cv-columns", "cv-side", "cv-contacts", "cv-main", "cv-entry-start"]
        let headClasses: Set<String> = ["cv-entry-head", "cv-entry-title-line", "cv-entry-subtitle-line"]
        let contract = MarkupContract.classes
        #expect(stacked.classes.isSubset(of: contract) && twoLines.classes.isSubset(of: contract))
        #expect(stacked.classes.union(columns.classes) == contract)
        #expect(twoLines.classes == columns.classes.subtracting(columnClasses))
        #expect(stacked.classes.isDisjoint(with: headClasses) && twoLines.classes.isSuperset(of: headClasses))
        #expect(stacked.elements.union(columns.elements) == MarkupContract.elements)
        #expect(twoLines.elements == MarkupContract.elements.subtracting(["aside"]))
    }
}

@Suite("ADR 0002 · CVDocument is a JSON contract")
struct DocumentContractTests {
    @Test("sections carry an explicit kind; round trip is lossless")
    func roundTrip() throws {
        let data = try JSONEncoder().encode(fixture)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains(#""kind":"summary""#) && !json.contains("_0"))
        #expect(try JSONDecoder().decode(CVDocument.self, from: data) == fixture)
    }
    @Test("an unknown schema version is rejected")
    func version() {
        let json = #"{"schemaVersion":99,"language":"en","person":{"name":"A"},"sections":[]}"#
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(CVDocument.self, from: Data(json.utf8)) }
    }
    @Test("the validator rejects what a backend must not accept", arguments: [
        CVDocument(language: "en", person: Person(name: " "), sections: []),
        CVDocument(language: "en", person: Person(name: "A"), sections: [.skills([SkillItem(name: "x", rating: 9)])]),
        CVDocument(language: "en", person: Person(name: "A"), sections: [.summary(String(repeating: "x", count: 16_385))]),
        CVDocument(language: "en", person: Person(name: "A"), sections: [.interests(Array(repeating: "x", count: 201))]),
        CVDocument(language: "en", person: Person(name: "A\u{0007}"), sections: []),
        CVDocument(language: "en", person: Person(name: "A"), sections: [.experience([ExperienceItem(role: "r", company: "c", period: DocumentPeriod(start: DocumentDate(year: 2020), end: .date(DocumentDate(year: 2019))))])]),
    ])
    func validator(doc: CVDocument) {
        #expect(throws: CVDocumentValidator.Invalid.self) { try CVDocumentValidator.validate(doc) }
    }
    @Test("the fixture is valid") func fixtureValid() throws { try CVDocumentValidator.validate(fixture) }

    @Test("text is bounded in bytes: a letter with endless combining marks is refused (final gate)")
    func combiningMarks() {
        let zalgo = "a" + String(repeating: "\u{0301}", count: 20_000)
        #expect(zalgo.count == 1)
        #expect(throws: CVDocumentValidator.Invalid.self) { try CVDocumentValidator.validate(CVDocument(language: "en", person: Person(name: zalgo), sections: [])) }
    }

    @Test("the whole document has a budget, not only each field (final gate)")
    func documentBudget() {
        let field = String(repeating: "x", count: 10_000)
        let doc = CVDocument(language: "en", person: Person(name: "Ada"), sections: [.interests(Array(repeating: field, count: 30))])
        #expect(throws: CVDocumentValidator.Invalid.self) { try CVDocumentValidator.validate(doc) }
    }

    @Test("bidirectional overrides are refused, since they reorder what is printed (final gate)", arguments: ["\u{202E}evil", "a\u{2066}b", "x\u{202A}y"])
    func bidiOverrides(text: String) {
        #expect(throws: CVDocumentValidator.Invalid.self) { try CVDocumentValidator.validate(CVDocument(language: "en", person: Person(name: text), sections: [])) }
    }

    @Test("JSON documents are size-checked before decoding and validated after (final gate)")
    func jsonEntryPoint() throws {
        let data = try JSONEncoder().encode(fixture)
        #expect(try CVDocumentValidator.decode(json: data) == fixture)
        #expect(throws: CVDocumentValidator.Invalid.self) { _ = try CVDocumentValidator.decode(json: Data(repeating: 0x20, count: CVDocumentValidator.maxJSONBytes + 1)) }
        #expect(throws: CVDocumentValidator.Invalid.self) { _ = try CVDocumentValidator.decode(json: Data("{}".utf8)) }
    }
}

@Suite("ADR 0003 · PDFRendering contract")
struct ContractTests {
    func fixtureHTML() throws -> String {
        DocumentHTMLBuilder().build(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it"))
    }
    var expected: [String] { get throws {
        DocumentHTMLBuilder().render(fixture, stylesheet: try stylesheet(), palette: palette, headings: try headingsCatalog.headings(for: "it")).textNodes
    } }

    @Test("the fake renderer passes the contract, checked by reading the PDF it wrote")
    func fakePassesContract() async throws {
        try await PDFRenderingContract.verify(FakePDFRenderer(), inspector: MinimalPDFInspector(), html: try fixtureHTML(), expectedText: try expected)
    }

    struct Fabricating: PDFRendering {   // Review probe: bytes that are not a PDF, invented metadata
        func render(html: String, page: PageSetup) async throws -> RenderedPDF {
            RenderedPDF(data: Data("not a PDF".utf8), pageCount: 999, requiredPages: 999)
        }
    }
    @Test("fabricated output fails")
    func fabricatedFails() async throws {
        await #expect(throws: PDFRenderingContractFailure.notAPDF) {
            try await PDFRenderingContract.verify(Fabricating(), inspector: MinimalPDFInspector(), html: try fixtureHTML(), expectedText: try expected)
        }
    }

    struct DroppingContent: PDFRendering {
        func render(html: String, page: PageSetup) async throws -> RenderedPDF {
            try await FakePDFRenderer().render(html: html.replacingOccurrences(of: "Mathematics", with: ""), page: page)
        }
    }
    @Test("a renderer that loses content fails")
    func droppedContentFails() async throws {
        await #expect(throws: PDFRenderingContractFailure.self) {
            try await PDFRenderingContract.verify(DroppingContent(), inspector: MinimalPDFInspector(), html: try fixtureHTML(), expectedText: try expected)
        }
    }

    struct PaddingTruncates: PDFRendering {   // a design that pushes the fixture past the page limit
        func render(html: String, page: PageSetup) async throws -> RenderedPDF {
            try await FakePDFRenderer().render(html: html + String(repeating: "<p>pad</p>", count: 400), page: page)
        }
    }
    @Test("a truncated fixture fails instead of skipping the content check (security C4)")
    func truncatedFixtureFails() async throws {
        await #expect(throws: PDFRenderingContractFailure.fixtureTruncated) {
            try await PDFRenderingContract.verify(PaddingTruncates(), inspector: MinimalPDFInspector(), html: try fixtureHTML(), expectedText: try expected)
        }
    }

    struct SilentlyTruncating: PDFRendering {   // today's behaviour (#8): cuts pages, claims nothing was needed
        func render(html: String, page: PageSetup) async throws -> RenderedPDF {
            let r = try await FakePDFRenderer().render(html: html, page: page)
            return RenderedPDF(data: r.data, pageCount: r.pageCount, requiredPages: r.pageCount)
        }
    }
    @Test("a renderer that truncates silently fails (#8)")
    func silentTruncationFails() async throws {
        await #expect(throws: PDFRenderingContractFailure.truncationNotReported) {
            try await PDFRenderingContract.verify(SilentlyTruncating(), inspector: MinimalPDFInspector(), html: try fixtureHTML(), expectedText: try expected)
        }
    }

    struct OverReporting: PDFRendering {   // review probe: claims truncation it did not do, drops content
        func render(html: String, page: PageSetup) async throws -> RenderedPDF {
            let r = try await FakePDFRenderer().render(html: html.replacingOccurrences(of: "Babbage", with: ""), page: page)
            return RenderedPDF(data: r.data, pageCount: r.pageCount, requiredPages: r.pageCount + 1)
        }
    }
    @Test("a renderer that declares truncation it did not do fails (review: H2)")
    func overReportingFails() async throws {
        await #expect(throws: PDFRenderingContractFailure.self) {
            try await PDFRenderingContract.verify(OverReporting(), inspector: MinimalPDFInspector(), html: try fixtureHTML(), expectedText: try expected)
        }
    }

    struct Misreporting: PDFRendering {
        func render(html: String, page: PageSetup) async throws -> RenderedPDF {
            let r = try await FakePDFRenderer().render(html: html, page: page)
            return RenderedPDF(data: r.data, pageCount: r.pageCount + 3, requiredPages: r.requiredPages + 3)
        }
    }
    @Test("a renderer that misreports its page count fails")
    func misreportedPagesFail() async throws {
        await #expect(throws: PDFRenderingContractFailure.self) {
            try await PDFRenderingContract.verify(Misreporting(), inspector: MinimalPDFInspector(), html: try fixtureHTML(), expectedText: try expected)
        }
    }
}

/// Minimal start-tag tokenizer working on Unicode scalars, the way an HTML parser does.
func startTags(in html: String) -> [(name: String, attributes: [String: String])] {
    let scalars = Array(html.unicodeScalars)
    var tags: [(String, [String: String])] = []
    var i = 0
    func isSpace(_ c: Unicode.Scalar) -> Bool { c == " " || c == "\n" || c == "\t" || c == "\r" }
    while i < scalars.count {
        guard scalars[i] == "<", i + 1 < scalars.count, scalars[i + 1] != "/", scalars[i + 1] != "!" else { i += 1; continue }
        i += 1
        var name = ""
        while i < scalars.count, !isSpace(scalars[i]), scalars[i] != ">" { name.unicodeScalars.append(scalars[i]); i += 1 }
        var attrs: [String: String] = [:]
        while i < scalars.count, scalars[i] != ">" {
            while i < scalars.count, isSpace(scalars[i]) { i += 1 }
            var key = ""
            while i < scalars.count, !isSpace(scalars[i]), scalars[i] != "=", scalars[i] != ">" { key.unicodeScalars.append(scalars[i]); i += 1 }
            var value = ""
            if i < scalars.count, scalars[i] == "=" {
                i += 1
                if i < scalars.count, scalars[i] == "\"" {
                    i += 1
                    while i < scalars.count, scalars[i] != "\"" { value.unicodeScalars.append(scalars[i]); i += 1 }
                    i += 1
                } else {
                    while i < scalars.count, !isSpace(scalars[i]), scalars[i] != ">" { value.unicodeScalars.append(scalars[i]); i += 1 }
                }
            }
            if !key.isEmpty { attrs[key] = value }
        }
        tags.append((name, attrs)); i += 1
    }
    return tags
}

@Suite("ADR 0011 · installing a design goes through the rendering gate")
struct InstallTests {
    let noBundledDesigns = FixedBundledSource(packages: [])
    func gate(_ renderer: any PDFRendering) throws -> FixtureRenderingGate {
        FixtureRenderingGate(renderer: renderer, inspector: MinimalPDFInspector(), fixture: fixture,
                             headings: try headingsCatalog.headings(for: "it"))
    }
    @Test("a valid design that renders completely is stored")
    func installs() async throws {
        let store = InMemoryDesignStore()
        _ = try await InstallDesign(source: noBundledDesigns, gate: try gate(FakePDFRenderer()), store: store)(designData(cleanCSS, id: "clean"))
        #expect(try await store.design(id: "clean") != nil)
    }
    @Test("a design whose rendering loses content is not stored")
    func dropped() async throws {
        struct Dropping: PDFRendering {
            func render(html: String, page: PageSetup) async throws -> RenderedPDF {
                try await FakePDFRenderer().render(html: html.replacingOccurrences(of: "Mathematics", with: ""), page: page)
            }
        }
        let store = InMemoryDesignStore()
        await #expect(throws: FixtureRenderingGate.Rejection.self) { _ = try await InstallDesign(source: noBundledDesigns, gate: try gate(Dropping()), store: store)(designData(cleanCSS, id: "clean")) }
        #expect(try await store.design(id: "clean") == nil)
    }
    @Test("an invalid package is not stored and never rendered")
    func invalid() async throws {
        struct Unreachable: PDFRendering { func render(html: String, page: PageSetup) async throws -> RenderedPDF { Issue.record("rendered"); throw CancellationError() } }
        let store = InMemoryDesignStore()
        await #expect(throws: DesignPackageRejected.self) { _ = try await InstallDesign(source: noBundledDesigns, gate: try gate(Unreachable()), store: store)(designData(".cv{display:none}", id: "bad")) }
        #expect(try await store.design(id: "bad") == nil)
    }
}

/// Heading tables held in memory, as an Android app's edge passes them from its assets (ADR 0026).
struct InMemoryHeadingTables: HeadingTableSource {
    struct Unreadable: Error {}
    /// nil: the index cannot be read.
    var indexData: Data?
    var tables: [String: Data]
    /// The tags whose table cannot be read.
    var unreadable: Set<String> = []
    func index() throws -> Data {
        guard let indexData else { throw Unreadable() }
        return indexData
    }
    func table(_ tag: String) throws -> Data? {
        if unreadable.contains(tag) { throw Unreadable() }
        return tables[tag]
    }
}

@Suite("ADR 0026 · the rendering reads its heading tables through a port")
struct HeadingTableSourceTests {
    static let italian = Data(#"{"experience":"Esperienze","education":"Studi","skills":"Competenze","languages":"Lingue","certifications":"Certificazioni","profiles":"Profili","interests":"Interessi","summary":"Profilo","present":"Oggi","native":"Madrelingua"}"#.utf8)

    @Test("the catalog reads the tables of the source it is given, not a bundle")
    func injected() throws {
        let catalog = HeadingsCatalog(source: InMemoryHeadingTables(indexData: Data(#"["it"]"#.utf8), tables: ["it": Self.italian]))
        #expect(try catalog.headings(for: "it-CH").experience == "Esperienze")
        #expect(try catalog.supportedLanguages() == ["it"])
    }

    @Test("a language the source has no table for is unsupported")
    func missing() {
        let catalog = HeadingsCatalog(source: InMemoryHeadingTables(indexData: nil, tables: ["it": Self.italian]))
        #expect(throws: HeadingsCatalog.Failure.unsupportedLanguage("de-AT")) { _ = try catalog.headings(for: "de-AT") }
    }

    @Test("a table or an index the source cannot read, or that is not a table, is corrupt, never a missing language (R7)")
    func unreadable() {
        let catalog = HeadingsCatalog(source: InMemoryHeadingTables(indexData: nil, tables: ["pt": Data("not json".utf8)], unreadable: ["it"]))
        #expect(throws: HeadingsCatalog.Failure.corruptTable("it")) { _ = try catalog.headings(for: "it") }
        #expect(throws: HeadingsCatalog.Failure.corruptTable("pt")) { _ = try catalog.headings(for: "pt-BR") }
        #expect(throws: HeadingsCatalog.Failure.corruptTable("index")) { _ = try catalog.supportedLanguages() }
    }

    @Test("only a tag that reads as BCP 47 reaches the source, so a source may name a file after it", arguments: ["../it", "it/../en", "it\n", ""])
    func validatedTag(tag: String) {
        // Every read of this source fails, so a tag that reached it would be reported as a corrupt table.
        let catalog = HeadingsCatalog(source: InMemoryHeadingTables(indexData: nil, tables: [:], unreadable: [tag, "it", "en"]))
        #expect(throws: HeadingsCatalog.Failure.unsupportedLanguage(tag)) { _ = try catalog.headings(for: tag) }
        #expect(throws: HeadingsCatalog.Failure.corruptTable("it")) { _ = try catalog.headings(for: "it") }
    }

    @Test("the bundled source serves the index and the tables the package ships, and no table for a language it does not ship")
    func bundled() throws {
        let source = BundleHeadingTableSource()
        #expect(try JSONDecoder().decode([String].self, from: source.index()) == ["en", "it", "de", "es", "fr", "pt"])
        #expect(try source.table("it") != nil)
        #expect(try source.table("ja") == nil)
    }
}
