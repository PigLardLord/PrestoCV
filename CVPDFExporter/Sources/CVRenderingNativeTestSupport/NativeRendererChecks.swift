#if canImport(WebKit) && canImport(PDFKit)   // Apple platforms only (R11)
import Foundation
import PDFKit
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVRenderingTestSupport
import CVRenderingPDFKitInspector
import CVBundledHeadings
import CVBundledDesigns

/// Why a check of a native renderer failed, with what it read, so a failing run says what the PDF held.
public enum NativeCheckFailure: Error, Equatable {
    case unreadablePDF
    case fixtureLacks(String)
    case incomplete(missing: [String])
    case droppedNodeNotReported(missing: [String])
    case wordsRunTogether(missing: [String], text: String)
    /// A bundled design printed a rated skill without its level after its name, or a level after an unrated skill (#619).
    case skillLevels(design: String, faults: [String], text: String)
    /// A bundled design's PDF read an entry's head out of its form's order, or a two-line head off its two lines (#644).
    case entryHeads(design: String, faults: [String], text: String)
    case scriptRan
    case requestEscaped(connections: Int)
    case controlMadeNoRequest
    case annotationsDiffer(found: [String], expected: [String])
    case noHrefs
    case annotationsAppeared(count: Int)
    case geometry([GeometryViolation])
    case pageCountDiffers(layout: Int, rendered: Int)
    case budget(steps: Int, exhausted: Bool)
    /// The faults of a design's PDFs of one body, by the number of profile lines of the document that showed them.
    case pageBreaks(design: String, body: PageBreakDocument.Body, faults: [Int: [PageBreakFault]])
    /// A design's page-break document of `summaryLines` profile lines needed more pages than `PageBreakDocument.page` keeps.
    case pageBreakDocumentTruncated(design: String, summaryLines: Int, requiredPages: Int)
    /// The faults of the PDFs in two columns, by the points the main column's text starts below the header (#469).
    case sideColumn(head: EntryHead, faults: [Int: [String]])
    /// What a PDF in two columns of one case of `SideColumnChecks` got wrong (#469).
    case sideColumnCase(String, faults: [String])
    /// The lines of a design's PDF whose glyph height the inspector gives otherwise than PDFKit's font attributes, each
    /// as its page, its text, the inspector's height and PDFKit's.
    case glyphHeightsDiffer(design: String, lines: [String])
    /// A design's layout document needed more pages than its page setup keeps.
    case layoutDocumentTruncated(design: String, document: LayoutDocument, requiredPages: Int)
    /// A design's layout does not match the reference of its kind of device and system version: the verdict says which.
    case layoutDiffers(design: String, document: LayoutDocument, verdict: String)
    /// A recording run wrote a design's layout at `path`, inside the `RECORD_LAYOUTS` folder. It fails on purpose, so a
    /// run that keeps the variable set never passes: review and commit the recording, then run the tests without it.
    case layoutRecorded(design: String, document: LayoutDocument, path: String)
}

/// A design that lays each profile (its platform, then its address) out with `display:flex` or `display:grid` and the
/// minimum column gap the CSS policy requires. The builder separates the two with a space, which flex and grid drop, so
/// only the gap keeps the words apart in the printed text. The skills and the interests stay apart by their spaces: a
/// section stays a block (#467).
public enum SeparationDesign: String, Sendable, CaseIterable {
    case flex, grid

    public var css: String {
        switch self {
        case .flex:
            ".cv{padding:0 36pt}.cv-profile{display:flex;flex-wrap:wrap;column-gap:3pt}"
        case .grid:
            ".cv{padding:0 36pt}.cv-profile{display:grid;grid-template-columns:1fr 1fr;column-gap:3pt}.cv-profile-platform{text-align:right}"
        }
    }

    /// The document whose inline entries the design lays out, and the words that must stay apart in the PDF's text.
    public static let document = CVDocument(language: "en", person: Person(name: "Ada Lovelace"), sections: [
        .skills([SkillItem(name: "Swift"), SkillItem(name: "Git")]),
        .profiles([ProfileLink(platform: "GitHub", url: "https://github.com/ada"),
                   ProfileLink(platform: "LinkedIn", url: "https://linkedin.com/in/ada")]),
        .interests(["Chess", "Running"]),
    ])
    public static let words = ["Swift", "Git", "GitHub", "https://github.com/ada", "LinkedIn", "https://linkedin.com/in/ada",
                               "Chess", "Running"]

    public func rendered() throws -> RenderedDocument {
        DocumentHTMLBuilder().render(Self.document, stylesheet: try ContractFixture.stylesheet(css), palette: ContractFixture.palette,
                                     headings: try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en"))
    }
}

/// How the annotations of a PDF are compared with the links of the document it was made from.
public enum AnnotationDestinations {
    /// Whether the annotations' destinations are exactly the links' `href`s, one annotation per link: as multisets, so a
    /// link with two annotations, or a link with none, does not match.
    public static func match(found: [String], expected: [String]) -> Bool {
        found.sorted() == expected.sorted()
    }
}

/// The checks of a native renderer on the PDFs it really prints, read back with PDFKit (#78, #80). The iOS and macOS
/// tests call them one line each, so a check cannot differ between the platforms.
@MainActor
public struct NativeRendererChecks<Renderer: PDFRendering> {
    let renderer: Renderer
    let inspector = PDFKitInspector()
    /// How many documents of a page-break sweep print at once (#557).
    private let concurrentRenders: Int

    /// `concurrentRenders` documents of a page-break sweep print at once; every other check prints one document at a
    /// time. A sweep reports the same faults, and the same error, at any width.
    public init(renderer: Renderer, concurrentRenders: Int = 1) {
        precondition(concurrentRenders >= 1, "at least one document prints at a time")
        self.renderer = renderer
        self.concurrentRenders = concurrentRenders
    }

    // MARK: Completeness

    /// A PDF that lacks one of the builder's text nodes is reported incomplete, naming that node and only it.
    public func droppedField() async throws {
        let fixture = try ContractFixture.rendered()
        let html = try Self.replacing(">Tutored<", with: "><", in: fixture.html)
        let missing = DocumentCompleteness.missing(in: try await printedText(of: html), expected: fixture.textNodes)
        guard missing == ["Tutored"] else { throw NativeCheckFailure.droppedNodeNotReported(missing: missing) }
    }

    /// The inline entries of `design` are separate words in the PDF's text.
    public func inlineEntriesStayApart(design: SeparationDesign) async throws {
        let text = try await printedText(of: try design.rendered().html)
        let words = Set(text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).map(String.init))
        let missing = SeparationDesign.words.filter { !words.contains($0) }
        guard missing.isEmpty else { throw NativeCheckFailure.wordsRunTogether(missing: missing, text: text) }
    }

    /// The bundled design `name` prints each rated skill's level as "n/5" after the skill's name, no level after an
    /// unrated skill, and the whole document (#619).
    public func skillLevelsPrinted(design name: String) async throws {
        let rendered = try SkillLevelDocument.rendered(with: try await Self.bundledDesign(name))
        let text = try await printedText(of: rendered.html)
        try Self.complete(text, rendered.textNodes)
        let faults = SkillLevelDocument.faults(in: text)
        guard faults.isEmpty else { throw NativeCheckFailure.skillLevels(design: name, faults: faults, text: text) }
    }

    /// The PDF of the bundled design `name`, read back by PDFKit as a reader or a screening system copies it, gives each
    /// entry's head in the order of the design's form, a two-line head's title with its dates and its organisation with
    /// its place, and the whole document (#644).
    public func entryHeadsRead(design name: String) async throws {
        let design = try await Self.bundledDesign(name)
        let rendered = try EntryHeadDocument.rendered(with: design)
        let text = try await printedText(of: rendered.html)
        try Self.complete(text, rendered.textNodes)
        let faults = EntryHeadDocument.faults(in: text, form: design.stylesheet.forms.entryHead, lines: true)
        guard faults.isEmpty else { throw NativeCheckFailure.entryHeads(design: name, faults: faults, text: text) }
    }

    // MARK: R8 on the renderer

    /// A script in the document does not run: the text it appends is not printed, and the document's text is.
    public func scriptDoesNotRun() async throws {
        let fixture = try ContractFixture.rendered()
        let html = try Self.hostile(fixture.html, head: "", body: Self.injectingScript)
        let text = try await printedText(of: html)
        guard !text.contains("INJECTED") else { throw NativeCheckFailure.scriptRan }
        try Self.complete(text, fixture.textNodes)
    }

    /// A remote image, stylesheet and font make no connection to the local listener they point at.
    public func remoteResourcesMakeNoConnection() async throws {
        try await makesNoConnection { base in
            (head: "<link rel=\"stylesheet\" href=\"\(base)/s.css\">"
                + "<style>@font-face{font-family:R;src:url(\"\(base)/f.woff2\")} main{font-family:R}</style>",
             body: "<p><img src=\"\(base)/i.png\"></p>")
        }
    }

    /// A link and a meta refresh are not followed: neither connects to the local listener. On macOS the check fails
    /// when the navigation policy allows them. On the iOS simulator the render ends before a refresh starts, so there the
    /// check passes even without the policy; the secure web view's own tests (#79) show the policy on iOS.
    public func linkAndRefreshAreNotFollowed() async throws {
        try await makesNoConnection { base in
            (head: "<meta http-equiv=\"refresh\" content=\"0; url=\(base)/refresh\">", body: "<p><a href=\"\(base)/link\">link</a></p>")
        }
    }

    /// After every attempt above at once, the PDF still holds the whole document and nothing the script added.
    public func documentKeepsItsText() async throws {
        let listener = try LoopbackListener()
        defer { listener.stop() }
        let base = try await listener.start()
        let fixture = try ContractFixture.rendered()
        let html = try Self.hostile(fixture.html,
            head: "<meta http-equiv=\"refresh\" content=\"0; url=\(base)/refresh\"><link rel=\"stylesheet\" href=\"\(base)/s.css\">"
                + "<style>@font-face{font-family:R;src:url(\"\(base)/f.woff2\")} main{font-family:R}</style>",
            body: "<p><img src=\"\(base)/i.png\"><a href=\"\(base)/link\">link</a></p>" + Self.injectingScript)
        let text = try await printedText(of: html)
        guard !text.contains("INJECTED") else { throw NativeCheckFailure.scriptRan }
        try Self.complete(text, fixture.textNodes)
    }

    // MARK: Link annotations

    /// Where the platform keeps link annotations (`kept`), their destinations are the builder's `href`s; where it keeps
    /// none, the PDF has no annotation at all, so a change of the platform's behaviour fails the check either way.
    public func linkAnnotations(kept: Bool) async throws {
        let fixture = try ContractFixture.rendered()
        let pdf = try await renderer.render(html: fixture.html, page: .a4)
        guard let document = PDFDocument(data: pdf.data) else { throw NativeCheckFailure.unreadablePDF }
        let annotations = (0..<document.pageCount).compactMap { document.page(at: $0) }.flatMap(\.annotations)
        guard kept else {
            guard annotations.isEmpty else { throw NativeCheckFailure.annotationsAppeared(count: annotations.count) }
            return
        }
        let found = annotations.map { annotation in
            (annotation.url ?? (annotation.action as? PDFActionURL)?.url).map(Self.normalised)
                ?? "no destination (\(annotation.type ?? "untyped"))"
        }
        let expected = Self.hrefs(in: fixture.html)
        guard !expected.isEmpty else { throw NativeCheckFailure.noHrefs }
        guard AnnotationDestinations.match(found: found, expected: expected) else {
            throw NativeCheckFailure.annotationsDiffer(found: found.sorted(), expected: expected.sorted())
        }
    }

    // MARK: Geometry

    /// The fixture's PDF has every line inside its page and tall enough to read, on every page the renderer reports.
    public func fixtureGeometry() async throws {
        let pdf = try await renderer.render(html: try ContractFixture.rendered().html, page: .a4)
        guard let layout = inspector.layout(of: pdf.data) else { throw NativeCheckFailure.unreadablePDF }
        let violations = GeometricCompleteness.violations(in: layout, minimumGlyphHeight: GeometricCompleteness.minimumGlyphHeight)
        guard violations.isEmpty else { throw NativeCheckFailure.geometry(violations) }
        guard layout.pages.count == pdf.pageCount else {
            throw NativeCheckFailure.pageCountDiffers(layout: layout.pages.count, rendered: pdf.pageCount)
        }
    }

    /// #562: the inspector gives every line of the contract fixture's PDF, in the bundled design `name` with its default
    /// palette and fonts, the glyph height PDFKit's font attributes give it (the system font's, for these designs).
    /// Returns the PDF, so a test can check how the inspector read it.
    @discardableResult
    public func glyphHeightsAgreeWithPDFKit(design name: String) async throws -> Data {
        guard let package = try await BundleDesignSource().bundledPackages().first(where: { $0.name == name }) else {
            throw NativeCheckFailure.fixtureLacks(name)
        }
        let design = try DesignPackageValidator().validate(package.data)
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        let document = DocumentHTMLBuilder().render(ContractFixture.document, stylesheet: design.stylesheet,
                                                    palette: design.manifest.defaultPalette.palette,
                                                    fonts: design.manifest.defaultFonts, headings: headings)
        let pdf = try await renderer.render(html: document.html, page: .a4)
        guard let layout = inspector.layout(of: pdf.data), let expected = PDFKitFonts.lines(of: pdf.data) else {
            throw NativeCheckFailure.unreadablePDF
        }
        let found = layout.lines.map { (page: $0.pageIndex, text: $0.text, height: $0.glyphHeight) }
        let differing = found.count == expected.count
            ? zip(found, expected).filter { line, oracle in
                line.page != oracle.page || line.text != oracle.text || !Self.same(line.height, oracle.height)
            }.map { line, oracle in "p\(line.page) \(line.text): \(String(describing: line.height)), PDFKit \(String(describing: oracle.height))" }
            : ["\(found.count) lines, PDFKit \(expected.count)"]
        guard differing.isEmpty, !found.isEmpty else {
            throw NativeCheckFailure.glyphHeightsDiffer(design: name, lines: differing)
        }
        return pdf.data
    }

    // MARK: Page breaks

    /// #467: the bundled design `name`, in its default palette and fonts, prints every `PageBreakDocument` of `body` whole
    /// on `PageBreakDocument.page` with no section's start (its title, or the head of its first entry) at a page's foot, no
    /// blank page, no line cut by a page's edge or hidden in its margin, every text node and no line outside its page; and
    /// the page count is the PDF's own.
    public func pageBreaks(design name: String, body: PageBreakDocument.Body) async throws {
        let design = try await Self.bundledDesign(name)
        try await pageBreaks(name, stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette,
                             fonts: design.manifest.defaultFonts, body: body)
    }

    /// #1052: the same in the font scheme `fonts`, which a person may choose for any design, and with no line twice in
    /// the PDF's text, not even where a page clips it.
    public func pageBreaks(design name: String, fonts: FontScheme, body: PageBreakDocument.Body) async throws {
        let design = try await Self.bundledDesign(name)
        try await pageBreaks("\(name) in \(fonts.rawValue)", stylesheet: design.stylesheet,
                             palette: design.manifest.defaultPalette.palette, fonts: fonts, body: body,
                             allowsClippedCopies: false)
    }

    /// #467: the same for an imported design at the markup contract's limits for a section title, in the contract
    /// fixture's palette and the system fonts.
    public func pageBreaks(imported design: PageBreakDocument.LimitDesign, body: PageBreakDocument.Body) async throws {
        try await pageBreaks("imported-\(design.rawValue)", stylesheet: try ContractFixture.stylesheet(design.css),
                             palette: ContractFixture.palette, fonts: .system, body: body)
    }

    /// #1052: the bundled design `name` in `fonts` prints no line twice, wherever the page breaks, when its name, title,
    /// contacts, section titles and job titles wrap: not on paper, and not in the PDF's text where a page clips it. The
    /// heads are longer than the room a title keeps free, so the other faults of `PageBreaks` are not looked for.
    public func wrappedHeadsPrintOnce(design name: String, fonts: FontScheme) async throws {
        let design = try await Self.bundledDesign(name), body = PageBreakDocument.Body.longLaterRole
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        try await sweep("\(name) in \(fonts.rawValue)", body: body, prints: { lines in
            let document = PageBreakDocument.wrappingHeads(PageBreakDocument.document(summaryLines: lines, body: body))
            return DocumentHTMLBuilder().render(
                document, stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette, fonts: fonts,
                headings: PageBreakDocument.wrappingTitles(headings)
            )
        }, faults: { document, layout in
            let margin = PageBreakDocument.page.verticalMarginPoints
            return PageBreaks.clippedCopies(in: layout, margin: margin)
                + PageBreaks.faults(of: document, printedAs: layout, starts: [], page: PageBreakDocument.page).filter {
                    switch $0 {
                    case .cut, .hidden, .missing, .duplicated: true
                    default: false
                    }
                }
        })
    }

    private func pageBreaks(_ name: String, stylesheet: ValidatedStylesheet, palette: Palette, fonts: FontScheme,
                            body: PageBreakDocument.Body, allowsClippedCopies: Bool = true) async throws {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        try await sweep(name, body: body, prints: { lines in
            DocumentHTMLBuilder().render(PageBreakDocument.document(summaryLines: lines, body: body),
                                         stylesheet: stylesheet, palette: palette, fonts: fonts, headings: headings)
        }, faults: { document, layout in
            let copies = allowsClippedCopies ? []
                : PageBreaks.clippedCopies(in: layout, margin: PageBreakDocument.page.verticalMarginPoints)
            let starts = PageBreakDocument.startLines(headings)
            return copies + PageBreaks.faults(of: document, printedAs: layout, starts: starts,
                                              page: PageBreakDocument.page)
        })
    }

    /// Prints the document `prints` gives for every number of profile lines, and throws the faults `faults` finds.
    private func sweep(
        _ name: String, body: PageBreakDocument.Body, prints: @escaping @Sendable (Int) -> RenderedDocument,
        faults: @escaping @Sendable (RenderedDocument, PDFLayout) -> [PageBreakFault]
    ) async throws {
        let renderer = renderer, inspector = inspector
        // Each document prints in a web view of its own, which spends most of its time waiting for WebKit, so a few
        // can print at once (#557). The first document in order that fails gives the error, as one at a time would.
        let found = try await BoundedConcurrency.map(Array(PageBreakDocument.summaryLines), width: concurrentRenders) { lines in
            let document = prints(lines)
            let pdf = try await renderer.render(html: document.html, page: PageBreakDocument.page)
            guard !pdf.truncated else {
                throw NativeCheckFailure.pageBreakDocumentTruncated(design: name, summaryLines: lines, requiredPages: pdf.requiredPages)
            }
            guard let layout = inspector.layout(of: pdf.data) else {
                throw NativeCheckFailure.unreadablePDF
            }
            guard layout.pages.count == pdf.pageCount else {
                throw NativeCheckFailure.pageCountDiffers(layout: layout.pages.count, rendered: pdf.pageCount)
            }
            return (lines, faults(document, layout))
        }
        let all = Dictionary(uniqueKeysWithValues: found.filter { !$0.1.isEmpty })
        guard all.isEmpty else { throw NativeCheckFailure.pageBreaks(design: name, body: body, faults: all) }
    }

    // MARK: Two columns

    /// #469: a CV in two columns prints whole wherever its pages break: each column holds its own texts in the document's
    /// order, no line is cut or covered, and no job's head or section's title is the last line of the main column on a page.
    public func sideColumns() async throws {
        for head in EntryHead.allCases {
            let found = try await BoundedConcurrency.map(SideColumnDocument.topPaddings, width: concurrentRenders) { padding in
                (padding, try await sideColumnFaults(head: head, topPadding: padding))
            }
            let faults = Dictionary(uniqueKeysWithValues: found.filter { !$0.1.isEmpty })
            guard faults.isEmpty else { throw NativeCheckFailure.sideColumn(head: head, faults: faults) }
        }
    }

    private func sideColumnFaults(head: EntryHead, topPadding: Int) async throws -> [String] {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        let design = try SideColumnDocument.design(head: head, topPadding: topPadding), page = PageBreakDocument.page
        let document = DocumentHTMLBuilder().render(SideColumnDocument.document, stylesheet: design.stylesheet,
                                                    palette: design.manifest.defaultPalette.palette,
                                                    fonts: design.manifest.defaultFonts, headings: headings)
        let pdf = try await renderer.render(html: document.html, page: page)
        guard !pdf.truncated, let layout = inspector.layout(of: pdf.data) else { throw NativeCheckFailure.unreadablePDF }
        try Self.complete(inspector.text(of: pdf.data) ?? "", document.textNodes)
        let main = PDFLayout(pages: layout.pages, lines: layout.lines.filter { $0.box.x > page.widthPoints / 3 })
        let alone = PageBreaks.faults(in: main, starts: SideColumnDocument.startLines(headings, head: head),
                                      margin: page.verticalMarginPoints).filter { if case .startSplit = $0 { true } else { false } }
        return ColumnCompleteness.violations(in: layout, of: document, page: page).map { "\($0)" } + alone.map { "\($0)" }
    }

    // MARK: Layout

    /// #558: the layout of the bundled design `name` in `document`, in the design's default palette and fonts, as this
    /// renderer prints it on this platform and OS version.
    public func layoutReference(design name: String, document: LayoutDocument) async throws -> LayoutReference {
        let design = try await Self.bundledDesign(name)
        let rendered = try document.rendered(stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette,
                                             fonts: design.manifest.defaultFonts)
        let pdf = try await renderer.render(html: rendered.html, page: document.page)
        guard !pdf.truncated else {
            throw NativeCheckFailure.layoutDocumentTruncated(design: name, document: document, requiredPages: pdf.requiredPages)
        }
        guard let layout = inspector.layout(of: pdf.data) else { throw NativeCheckFailure.unreadablePDF }
        guard layout.pages.count == pdf.pageCount else {
            throw NativeCheckFailure.pageCountDiffers(layout: layout.pages.count, rendered: pdf.pageCount)
        }
        return LayoutReference(kind: .running, osVersion: .running, design: name, document: document, layout: layout)
    }

    /// #558: compares the layout of the bundled design `name` in `document` with the stored reference of this kind of
    /// device and system version (the closest lower version when there is none), at 0.5 pt. The failure names the
    /// reference's kind and version and every line that moved, by how much.
    public func checkLayout(
        design name: String, document: LayoutDocument, against store: LayoutReferenceStore
    ) async throws {
        let found = try await layoutReference(design: name, document: document)
        let verdict = try store.verdict(of: found)
        guard verdict == .matches else {
            throw NativeCheckFailure.layoutDiffers(design: name, document: document, verdict: verdict.description)
        }
    }

    /// #558: writes the layout of the bundled design `name` in `document` into `folder`, in the folder of this kind of
    /// device and OS version, then fails with `layoutRecorded`: a recording never passes, so a run that keeps
    /// `RECORD_LAYOUTS` set fails instead of skipping every comparison.
    public func recordLayout(design name: String, document: LayoutDocument, into folder: URL) async throws {
        let reference = try await layoutReference(design: name, document: document)
        try LayoutRecording.write(reference, into: folder)
        throw NativeCheckFailure.layoutRecorded(design: name, document: document, path: reference.path)
    }

    // MARK: Step budget

    /// The completeness search on real documents (the fixture and the two separation designs) finds every node and uses
    /// at most a tenth of its budget. Prints the counts as `STEP-BUDGET <document>=<steps>` and returns them.
    @discardableResult
    public func stepBudget() async throws -> [String: Int] {
        var documents = [("fixture", try ContractFixture.rendered())]
        for design in SeparationDesign.allCases { documents.append((design.rawValue, try design.rendered())) }
        var steps: [String: Int] = [:]
        for (name, document) in documents {
            let report = DocumentCompleteness.report(in: try await printedText(of: document.html), expected: document.textNodes)
            print("STEP-BUDGET \(name)=\(report.steps)")
            steps[name] = report.steps
            guard report.missing.isEmpty else { throw NativeCheckFailure.incomplete(missing: report.missing) }
            guard !report.budgetExhausted, report.steps <= DocumentCompleteness.stepBudget / 10 else {
                throw NativeCheckFailure.budget(steps: report.steps, exhausted: report.budgetExhausted)
            }
        }
        return steps
    }

    // MARK: Helpers

    /// Two glyph heights are the same when both are unknown or they differ by less than a thousandth of a point.
    private static func same(_ found: Double?, _ expected: Double?) -> Bool {
        switch (found, expected) {
        case (nil, nil): true
        case let (found?, expected?): abs(found - expected) < 0.001
        default: false
        }
    }

    /// The bundled design `name`, validated.
    private static func bundledDesign(_ name: String) async throws -> ValidatedDesign {
        guard let package = try await BundleDesignSource().bundledPackages().first(where: { $0.name == name }) else {
            throw NativeCheckFailure.fixtureLacks(name)
        }
        return try DesignPackageValidator().validate(package.data)
    }

    private static var injectingScript: String { "<script>document.querySelector('main').append('INJECTED')</script>" }

    /// Renders `html` on A4 and reads its text back with PDFKit.
    private func printedText(of html: String) async throws -> String {
        let pdf = try await renderer.render(html: html, page: .a4)
        guard let text = inspector.text(of: pdf.data) else { throw NativeCheckFailure.unreadablePDF }
        return text
    }

    /// Renders the fixture with what `attack` adds for a listener's base URL, and shows that nothing connected to the
    /// listener: a later page without the rules makes a request first, which closes the window, and the PDF is complete.
    private func makesNoConnection(_ attack: (String) -> (head: String, body: String)) async throws {
        let listener = try LoopbackListener()
        defer { listener.stop() }
        let base = try await listener.start()
        let fixture = try ContractFixture.rendered()
        let parts = attack(base)
        let text = try await printedText(of: try Self.hostile(fixture.html, head: parts.head, body: parts.body))
        guard try await laterPageMakesARequest() else { throw NativeCheckFailure.controlMadeNoRequest }
        guard listener.count == 0 else { throw NativeCheckFailure.requestEscaped(connections: listener.count) }
        try Self.complete(text, fixture.textNodes)
    }

    /// `html` with `head` added at the end of its head and `body` at the end of its main element.
    private static func hostile(_ html: String, head: String, body: String) throws -> String {
        try replacing("</main>", with: body + "</main>", in: try replacing("</head>", with: head + "</head>", in: html))
    }

    /// `html` with its one occurrence of `marker` replaced; a fixture without it, or with two, cannot make the case.
    private static func replacing(_ marker: String, with replacement: String, in html: String) throws -> String {
        guard html.components(separatedBy: marker).count == 2 else { throw NativeCheckFailure.fixtureLacks(marker) }
        return html.replacingOccurrences(of: marker, with: replacement)
    }

    static func complete(_ text: String, _ nodes: [String]) throws {
        let missing = DocumentCompleteness.missing(in: text, expected: nodes)
        guard missing.isEmpty else { throw NativeCheckFailure.incomplete(missing: missing) }
    }

    /// The destinations of the builder's links, unescaped and normalised as PDFKit reports them.
    private static func hrefs(in html: String) -> [String] {
        html.matches(of: /href="([^"]+)"/).compactMap { match in
            let raw = String(match.output.1).replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
                .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&amp;", with: "&")
            return URL(string: raw).map(normalised)
        }
    }

    /// A URL as a string with an empty path written `/`: PDFKit reports `https://ada.example` as `https://ada.example/`.
    private static func normalised(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        if components.host != nil, components.path.isEmpty { components.path = "/" }
        return components.string ?? url.absoluteString
    }
}
#endif
