#if os(macOS)   // macOS only (R11)
import Testing
import Foundation
import AppKit
import PDFKit
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVRenderingMacOS
import CVRenderingWebKitSupport
import CVRenderingPDFKitInspector
import CVRenderingTestSupport
import CVBundledDesigns
import CVBundledHeadings

/// #3: each bundled design on the real render path: it passes the rendering gate, and its preview is printed there.
@MainActor
@Suite("#3 · bundled designs on the macOS renderer", .serialized, .timeLimit(.minutes(10)))
struct BundledDesignsPreviewTests {
    /// What #3 asks: the contract fixture prints completely with each design, in its default palette, under every font
    /// scheme (the gate renders them all). PDFKit reads every text node back, inside
    /// the page and at a readable size.
    @Test("every bundled design passes the rendering gate with the macOS renderer, read with PDFKit")
    func gate() async throws {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "it")
        let rules = try await SecureWebViewConfiguration.compileRules()
        let gate = FixtureRenderingGate(renderer: MacPDFRenderer(rules: rules, clock: ContinuousClock()),
                                        inspector: PDFKitInspector(), fixture: ContractFixture.document,
                                        headings: headings)
        let packages = try await BundleDesignSource().bundledPackages()
        #expect(packages.count == 4)
        for package in packages {
            do { try await gate.verify(try DesignPackageValidator().validate(package.data)) } catch { Issue.record("\(package.name): \(error)") }
        }
    }

    /// UPDATE_PREVIEWS=1 prints the English sample with each design, in its default palette and fonts, and stores the first page as the package's preview,
    /// over the file in the checkout; UPDATE_PREVIEWS=compact,minimal does it for the designs named only, so a new
    /// design leaves the shipped packages as they are. The package's hash changes: pin the new one in
    /// `BundledDesignsRenderingTests`.
    @Test("UPDATE_PREVIEWS=1 stores the first page of each design as its preview; UPDATE_PREVIEWS=<ids>, of those named",
          .enabled(if: !(ProcessInfo.processInfo.environment["UPDATE_PREVIEWS"] ?? "").isEmpty,
                   "runs only with UPDATE_PREVIEWS set"))
    func previews() async throws {
        let renderer = MacPDFRenderer(rules: try await SecureWebViewConfiguration.compileRules(), clock: ContinuousClock())
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        let named = ProcessInfo.processInfo.environment["UPDATE_PREVIEWS"] ?? ""
        let packages = try await BundleDesignSource().bundledPackages()
            .filter { named == "1" || named.split(separator: ",").contains(Substring($0.name)) }
        #expect(!packages.isEmpty, "UPDATE_PREVIEWS=\(named) names no bundled design")
        for package in packages {
            let design = try DesignPackageValidator().validate(package.data)
            let html = DocumentHTMLBuilder().build(Self.sample, stylesheet: design.stylesheet,
                                                       palette: design.manifest.defaultPalette.palette, fonts: design.manifest.defaultFonts, headings: headings)
            let pdf = try await renderer.render(html: html, page: .a4)
            #expect(!pdf.truncated, "\(design.manifest.id): truncated")
            try Self.store(try Self.firstPagePNG(pdf.data), in: package.name, data: package.data)
        }
    }

    /// An invented CV with three roles, two degrees and every other section; the names, employers and contacts are made up.
    static let sample = CVDocument(language: "en", person: Person(
        name: "Marta Bellini", professionalTitle: "Food safety specialist", email: "marta.bellini@example.org",
        phone: "+39 333 000 0000", location: "Bologna", website: "https://marta.example.org"), sections: [
        .summary("Eight years of quality work in food production, from the line to the audit."),
        .experience([
            ExperienceItem(role: "Head of quality", company: "Forno Aurora", location: "Bologna",
                           period: DocumentPeriod(start: DocumentDate(year: 2021, month: 4), end: .present), description: "Ran the audits of two plants."),
            ExperienceItem(role: "Quality engineer", company: "Pasta Dorata", location: "Modena",
                           period: DocumentPeriod(start: DocumentDate(year: 2017, month: 9), end: .date(DocumentDate(year: 2021, month: 3))), description: "Cut rejects by a third."),
            ExperienceItem(role: "Line technician", company: "Latteria Verde", period: DocumentPeriod(start: DocumentDate(year: 2014), end: .date(DocumentDate(year: 2017)))),
        ]),
        .education([
            EducationItem(degree: "Food technology", school: "University of Example", period: DocumentPeriod(start: DocumentDate(year: 2011), end: .date(DocumentDate(year: 2014)))),
            EducationItem(degree: "Chemistry diploma", school: "Istituto Esempio", period: DocumentPeriod(start: DocumentDate(year: 2006), end: .date(DocumentDate(year: 2011)))),
        ]),
        .skills([SkillItem(name: "Root cause analysis", rating: 5), SkillItem(name: "Audits"), SkillItem(name: "HACCP", rating: 4)]),
        .languages([LanguageItem(language: "Italiano", level: .native), LanguageItem(language: "English", level: .c1)]),
        .certifications([CertificationItem(name: "Lead auditor", issuer: "Example Institute", year: 2020, url: "https://cert.example.org/1")]),
        .profiles([ProfileLink(platform: "Web", url: "https://marta.example.org/cv")]),
        .interests(["Hiking", "Chess"]),
    ])

    static func firstPagePNG(_ pdf: Data) throws -> Data {
        let page = try #require(PDFDocument(data: pdf)?.page(at: 0))
        let image = page.thumbnail(of: CGSize(width: 480, height: 679), for: .mediaBox)
        let tiff = try #require(image.tiffRepresentation)
        return try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
    }

    /// Writes the preview as the package's last key and leaves the rest of the file as written, so that its diff shows only
    /// the preview; a preview stored before is replaced.
    static func store(_ png: Data, in name: String, data: Data) throws {
        try #require(DesignManifest.isValidID(name), "\(name) cannot name a design file")
        let key = ",\n  \"previewImageBase64\": \"", preview = png.base64EncodedString()
        var text = try #require(String(data: data, encoding: .utf8)).trimmingCharacters(in: .whitespacesAndNewlines)
        if let old = text.range(of: key) { text = String(text[..<old.lowerBound]) + "\n}" }
        try #require(text.hasSuffix("\n}"), "\(name): the package must end with a closing brace on a line of its own")
        let stored = Data((String(text.dropLast(2)) + key + preview + "\"\n}\n").utf8)
        let before = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let after = try #require(try JSONSerialization.jsonObject(with: stored) as? [String: Any])
        try #require(after["previewImageBase64"] as? String == preview, "\(name): the preview is not the stored one")
        try #require(NSDictionary(dictionary: after.filter { $0.key != "previewImageBase64" })
                     == NSDictionary(dictionary: before.filter { $0.key != "previewImageBase64" }), "\(name): the rest of the package changed")
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CVBundledDesigns/Designs/\(name).mcvt")
        try stored.write(to: file)
    }
}
#endif
