import Testing
import Foundation
import CVDocumentModel
import CVDesignCatalog
@testable import CVRendering
import CVRenderingTestSupport
import CVBundledDesigns
import CVBundledHeadings

/// What the bundled designs do to a document (#3, ADR 0011): they render it completely, they print the HTML reviewed in
/// the golden files, and a package changes only with a new version.
@Suite("The bundled designs render the fixture (#3)")
struct BundledDesignsRenderingTests {
    /// The SHA-256 of each bundled package, by `id@version`. The catalog's sync never replaces an installed design of the
    /// same version, so a shipped package that changes needs a new version; `Designs/README.md` gives the steps, and the
    /// new hash is pinned here last.
    static let pins: [String: String] = [
        "compact@1.0.0": "194bebcbbe7c429857139449f4859f1572f3b27bb2b42a22cdd7fbfe14dbcb13",
        "e1e7abef-7f76-418a-92db-c3da1de91f02@1.0.0": "0bb6fccc1468866f918ed47a6a8440e28669289c75ad93288b13de36635e5516",
        "minimal@1.4.0": "df9fd572c5f921b3a9617d0bdd6677f623417e5e06106c273d75a056bf36cf48",
        "modern@1.5.0": "0bff3b369cb74f4416af37c520c526e59c3c327118911b8931b9cebc3319b994",
        "professional@1.4.0": "9bb2525178296c8a475930d22e5785a9f00d4bf37a3477b69c94d5811ee5a36a",
    ]

    static func packages() async throws -> [(name: String, data: Data, design: ValidatedDesign)] {
        try await BundleDesignSource().bundledPackages().map { ($0.name, $0.data, try DesignPackageValidator().validate($0.data)) }
    }

    /// The standard vectors, with lengths of 32 bytes and more (the length field then takes two bytes) and two blocks.
    @Test("SHA-256 is the standard one", arguments: [
        ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        (String(repeating: "a", count: 55), "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318"),
        ("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
        (String(repeating: "a", count: 1000), "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3"),
    ])
    func sha256(text: String, hex: String) {
        #expect(SHA256.hex(Data(text.utf8)) == hex, "\(text.utf8.count) bytes")
    }

    /// The gate's text and geometry checks over the fake renderer's PDF; the real renderer runs the same gate in the macOS
    /// suite `BundledDesignsPreviewTests.gate`.
    @Test("every bundled design passes the rendering gate with the fake renderer and the minimal PDF reader")
    func gate() async throws {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "it")
        let gate = FixtureRenderingGate(renderer: FakePDFRenderer(), inspector: MinimalPDFInspector(), fixture: ContractFixture.document,
                                        headings: headings)
        let designs = try await Self.packages()
        #expect(designs.count == 5)
        for (name, _, design) in designs {
            do { try await gate.verify(design) } catch { Issue.record("\(name): \(error)") }
        }
    }

    /// The text check over the fake renderer's PDF; the real renderers print the same document in the macOS and iOS
    /// suites (`NativeRendererChecks.skillLevelsPrinted`).
    @Test("#619 · every bundled design prints a rated skill's level as n/5 after its name, and no level after an unrated skill")
    func skillLevels() async throws {
        for (name, _, design) in try await Self.packages() {
            let rendered = try SkillLevelDocument.rendered(with: design)
            let pdf = try await FakePDFRenderer().render(html: rendered.html, page: .a4)
            let text = try #require(MinimalPDFInspector().text(of: pdf.data), "\(name)")
            #expect(SkillLevelDocument.faults(in: text).isEmpty, "\(name): \(SkillLevelDocument.faults(in: text))")
            #expect(DocumentCompleteness.missing(in: text, expected: rendered.textNodes).isEmpty, "\(name)")
        }
    }

    /// The text check over the fake renderer's PDF, which prints the markup's text in its order; the real renderers print
    /// the same document in the macOS and iOS suites and check the lines too (`NativeRendererChecks.entryHeadsRead`).
    @Test("#644 · each bundled design's text reads every entry head in its form's order; compact and line have the two-line head")
    func entryHeads() async throws {
        let packages = try await Self.packages()
        #expect(packages.filter { $0.design.stylesheet.forms.entryHead == .twoLines }.map(\.name) == ["compact", "line"])
        for (name, _, design) in packages {
            let rendered = try EntryHeadDocument.rendered(with: design)
            let pdf = try await FakePDFRenderer().render(html: rendered.html, page: .a4)
            let text = try #require(MinimalPDFInspector().text(of: pdf.data), "\(name)")
            let faults = EntryHeadDocument.faults(in: text, form: design.stylesheet.forms.entryHead, lines: false)
            #expect(faults.isEmpty, "\(name): \(faults)")
            #expect(DocumentCompleteness.missing(in: text, expected: rendered.textNodes).isEmpty, "\(name)")
        }
    }

    /// A design is only the form of a CV. The signs the builder writes between two texts (the comma and the dot, the
    /// bullet, the spaces) are form, and no text nodes; a name in two weights is two nodes, so the texts are compared by
    /// their words. The order of the sections is the CV's too; inside a head each design has its own.
    @Test("every bundled design prints the same words of a CV, under the same headings in the same order (#1052)")
    func sameTexts() async throws {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "it")
        let all = [headings.summary, headings.experience, headings.education, headings.skills, headings.languages,
                   headings.certifications, headings.profiles, headings.interests]
        var texts: [(name: String, words: [String], titles: [String])] = []
        for (name, _, design) in try await Self.packages() {
            let rendered = DocumentHTMLBuilder().render(ContractFixture.document, stylesheet: design.stylesheet,
                                                        palette: NamedPalette.ink.palette, fonts: .system, headings: headings)
            let pdf = try await FakePDFRenderer().render(html: rendered.html, page: .a4)
            let text = try #require(MinimalPDFInspector().text(of: pdf.data), "\(name)")
            #expect(DocumentCompleteness.missing(in: text, expected: rendered.textNodes).isEmpty, "\(name)")
            let words = rendered.textNodes.flatMap { $0.split(whereSeparator: { $0.isWhitespace }).map(String.init) }
            let titles = rendered.textNodes.filter(all.contains)
            texts.append((name, words.sorted(), titles))
        }
        let professional = try #require(texts.first { $0.name == "professional" })
        #expect(!professional.words.isEmpty && professional.titles.count > 1)
        for other in texts {
            #expect(other.words == professional.words, "\(other.name)")
            #expect(other.titles == professional.titles, "\(other.name)")
        }
    }

    @Test("#644 · the head check names a part printed twice or missing, two parts out of order, and a two-line head's lines")
    func entryHeadFaults() {
        func faults(_ text: String, _ form: EntryHead = .twoLines, lines: Bool = true) -> [String] {
            EntryHeadDocument.faults(in: text, form: form, lines: lines)
        }
        let stacked = "Quartermaster Zephyr Freight Ravenna 03/2019 – Present\nOceanography Tirrenia Institute 2010 – 2014\n"
            + "Rigging Licence Harbour Board 2021"
        #expect(faults(stacked, .stacked, lines: false).isEmpty)
        #expect(faults(stacked, lines: false).contains("Zephyr Freight before 03/2019 – Present"))
        let twoLines = "Quartermaster 03/2019 – Present\nZephyr Freight · Ravenna\n"
            + "Oceanography 2010 – 2014\nTirrenia Institute\nRigging Licence 2021\nHarbour Board"
        func changed(_ part: String, to other: String) -> String { twoLines.replacingOccurrences(of: part, with: other) }
        #expect(faults(twoLines).isEmpty)
        #expect(faults(changed("Quartermaster ", to: "Quartermaster\n"))
                == ["Quartermaster and 03/2019 – Present on two lines"])
        #expect(faults(changed("Present\nZephyr", to: "Present Zephyr"))
                == ["Zephyr Freight on the line of 03/2019 – Present"])
        #expect(faults(changed(" · Ravenna", to: "\nRavenna")) == ["Zephyr Freight and Ravenna on two lines"])
        #expect(faults(changed("Ravenna", to: "")) == ["Ravenna printed 0 times"])
        #expect(faults(twoLines + " 2021") == ["2021 printed 2 times"])
        // A fault in one head leaves the line checks of the heads after it in place
        let both = changed("Ravenna", to: "").replacingOccurrences(of: "2014\nTirrenia", with: "2014 Tirrenia")
        #expect(faults(both) == ["Ravenna printed 0 times", "Tirrenia Institute on the line of 2010 – 2014"])
    }

    @Test("#619 · the skill-level check names a missing or wrong level and a level after an unrated skill; any white space separates the two")
    func skillLevelFaults() {
        let printed = "Skills Welding\u{00A0}1/5 Plumbing 2/5\nCarpentry\n3/5 Tiling 4/5 Masonry 5/5 Driving"
        #expect(SkillLevelDocument.faults(in: printed).isEmpty)
        #expect(SkillLevelDocument.faults(in: "Welding Plumbing Carpentry Tiling Masonry Driving").count == 5)
        #expect(SkillLevelDocument.faults(in: printed.replacingOccurrences(of: "Masonry 5/5", with: "Masonry 3/5")) == ["no level after Masonry: 5/5"])
        #expect(SkillLevelDocument.faults(in: printed + " 3/5") == ["a level after Driving"])
    }

    @Test("each bundled package is pinned to its id and version: a change needs a new version (#3)")
    func pinned() async throws {
        let hashes = try await Self.packages().map { (key: "\($0.design.manifest.id)@\($0.design.manifest.version.text)", hex: SHA256.hex($0.data)) }
        #expect(Set(hashes.map(\.key)).count == hashes.count, "two packages share an id and a version: \(hashes.map(\.key))")
        #expect(Dictionary(hashes.map { ($0.key, $0.hex) }, uniquingKeysWith: { first, _ in first }) == Self.pins)
    }

    @Test("golden output: the fixture renders exactly to the reviewed HTML of each design, in its default palette and fonts")
    func golden() async throws {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "it")
        for (name, _, design) in try await Self.packages() {
            let html = DocumentHTMLBuilder().build(ContractFixture.document, stylesheet: design.stylesheet,
                                                       palette: design.manifest.defaultPalette.palette, fonts: design.manifest.defaultFonts, headings: headings)
            try GoldenFile.updateIfRequested("design-\(name).html", with: html)
            let url = try #require(Bundle.module.url(forResource: "Golden/design-\(name)", withExtension: "html"), "no golden file for \(name)")
            #expect(html == (try String(contentsOf: url, encoding: .utf8)), "\(name)")
        }
    }
}
