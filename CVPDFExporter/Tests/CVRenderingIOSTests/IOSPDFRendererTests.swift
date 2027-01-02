#if os(iOS)   // iOS only (R11)
import Testing
import Foundation
import UIKit
import PDFKit
import WebKit
import CVRendering
@testable import CVRenderingIOS
import CVRenderingWebKitSupport
@testable import CVRenderingPDFKitInspector
import CVRenderingTestSupport
import CVRenderingNativeTestSupport

@MainActor
@Suite("#76 · the iOS renderer, checked with PDFKit", .serialized, .timeLimit(.minutes(3)))
struct IOSPDFRendererTests {
    func renderer() async throws -> IOSPDFRenderer {
        IOSPDFRenderer(rules: try await SecureWebViewConfiguration.compileRules(), clock: ContinuousClock())
    }

    @Test("passes the renderer contract: every field, the real page count, truncation and cancellation")
    func contract() async throws {
        let document = try ContractFixture.rendered()
        try await PDFRenderingContract.verify(try await renderer(), inspector: PDFKitInspector(), html: document.html, expectedText: document.textNodes)
    }

    @Test("pages have the page size and read from the top, and a long document keeps its first pages and says how many it needed")
    func pages() async throws {
        let document = try ContractFixture.rendered()
        let long = document.html.replacingOccurrences(of: "</main>", with: String(repeating: "<p>Line of a long document.</p>", count: 300) + "</main>")
        let pdf = try await renderer().render(html: long, page: PageSetup(widthPoints: 595, heightPoints: 842, maxPages: 2))
        let read = try #require(PDFDocument(data: pdf.data))
        #expect(pdf.pageCount == 2 && read.pageCount == 2 && pdf.requiredPages > 2 && pdf.truncated)
        let first = try #require(read.page(at: 0))
        let bounds = first.bounds(for: .mediaBox)
        #expect(bounds.width == 595 && bounds.height == 842)
        #expect(first.string?.contains("Ada <Lovelace>") == true)
        // The name opens the document, so it sits in the upper half of the first page (PDF space grows upwards):
        // a context drawn upside down puts it at the bottom.
        let name = try #require(read.findString("Lovelace", withOptions: []).first { $0.pages.first == first })
        #expect(name.bounds(for: first).minY > 421, "the name is at \(name.bounds(for: first))")
    }

    @Test("every page keeps its top and bottom margins, the first one and the ones after it")
    func margins() async throws {
        let document = try ContractFixture.rendered()
        let long = document.html.replacingOccurrences(of: "</main>", with: String(repeating: "<p>Line of a long document.</p>", count: 150) + "</main>")
        let pdf = try await renderer().render(html: long, page: PageSetup(widthPoints: 595, heightPoints: 842, maxPages: 10))
        let read = try #require(PDFDocument(data: pdf.data))
        #expect(read.pageCount >= 2)
        for index in 0..<read.pageCount {
            let page = try #require(read.page(at: index))
            let text = try #require(page.selection(for: page.bounds(for: .mediaBox))).bounds(for: page)
            #expect(text.maxY <= 842 - 36 + 1 && text.minY >= 36 - 1, "page \(index + 1): text at \(text)")
        }
    }

    @Test("the inspector reads the page count and the text of every page, and refuses what is not a PDF")
    func inspector() async throws {
        let pdf = try await renderer().render(html: try ContractFixture.rendered().html, page: .a4)
        #expect(PDFKitInspector().pageCount(of: pdf.data) == pdf.pageCount)
        #expect(PDFKitInspector().text(of: pdf.data)?.contains("Mathematics") == true)
        #expect(PDFKitInspector().pageCount(of: Data("not a PDF".utf8)) == nil && PDFKitInspector().text(of: Data()) == nil)
    }

    @Test("a render cancelled while it works ends at once in a cancellation")
    func cancelledInFlight() async throws {
        let document = try ContractFixture.rendered()
        let long = document.html.replacingOccurrences(of: "</main>", with: String(repeating: "<p>Line of a long document.</p>", count: 30_000) + "</main>")
        let renderer = try await renderer()
        #expect(IOSPrintEngine.rendersInFlight == 0)
        let task = Task { try await renderer.render(html: long, page: PageSetup(widthPoints: 595, heightPoints: 842, maxPages: 10_000)) }
        #expect(await Self.renderStarts(), "the render did not start")
        let cancelled = ContinuousClock.now
        task.cancel()
        let result = await task.result
        #expect(throws: CancellationError.self) { _ = try result.get() }
        #expect(ContinuousClock.now - cancelled < Self.patience, "the render should end with the cancellation, not run on")
        #expect(IOSPrintEngine.rendersInFlight == 0)
    }

    /// The bound on a wait for something that must happen: generous, since it costs time only when the code is broken.
    static let patience: Duration = .seconds(60)

    /// Whether a render starts within `patience`. A render counts itself from the start of its load to its end.
    static func renderStarts() async -> Bool {
        let deadline = ContinuousClock.now + patience
        while ContinuousClock.now < deadline {
            if IOSPrintEngine.rendersInFlight > 0 { return true }
            do { try await Task.sleep(for: .milliseconds(10)) } catch { return false }
        }
        return false
    }

    @Test("a print that does not end within its limit is a typed failure")
    func printTimesOut() async throws {
        let rules = try await SecureWebViewConfiguration.compileRules()
        let renderer = IOSPDFRenderer(rules: rules, clock: ContinuousClock(), printTimeout: .zero)
        let html = try ContractFixture.rendered().html
        await #expect(throws: IOSPDFRenderer.Failure.printTimedOut) { _ = try await renderer.render(html: html, page: .a4) }
    }

    @Test("a page setup with no page or no printable height is refused", arguments: [
        PageSetup(widthPoints: 595, heightPoints: 842, maxPages: 0), PageSetup(widthPoints: 595, heightPoints: 60, maxPages: 1),
    ])
    func invalidPageSetup(page: PageSetup) async throws {
        await #expect(throws: IOSPDFRenderer.Failure.invalidPageSetup) { _ = try await renderer().render(html: "<p>x</p>", page: page) }
    }
}


/// #78 on iOS: the checks shared with the other platform, one line each, so a check cannot differ between them. They
/// are nested in the serialized suite above, so no other test's render runs while they do.
extension IOSPDFRendererTests {
    /// A page-break sweep prints 4 documents at once (#557): on the simulator a new web view waits about 0.4 s for WebKit
    /// before its document loads, and those waits overlap. 4 at once took the sweep to about half its time (154 s
    /// instead of 281 s on iOS 26.5); in a probe, 6 at once gained little over 4.
    @MainActor static func checks() async throws -> NativeRendererChecks<IOSPDFRenderer> {
        let rules = try await SecureWebViewConfiguration.compileRules()
        return NativeRendererChecks(renderer: IOSPDFRenderer(rules: rules, clock: ContinuousClock()), concurrentRenders: 4)
    }

    @MainActor
    @Suite("#78 · completeness on real PDFs")
    struct Completeness {
        @Test("a field the renderer drops is incomplete on a real PDF")
        func droppedField() async throws { try await IOSPDFRendererTests.checks().droppedField() }

        @Test("flex and grid keep inline entries apart", arguments: SeparationDesign.allCases)
        func inlineEntries(design: SeparationDesign) async throws { try await IOSPDFRendererTests.checks().inlineEntriesStayApart(design: design) }

        @Test("#619 · every bundled design prints a rated skill's level as n/5 after its name, and no level after an unrated skill",
              arguments: ["compact", "line", "minimal", "modern", "professional"])
        func skillLevels(design: String) async throws { try await IOSPDFRendererTests.checks().skillLevelsPrinted(design: design) }

        @Test("#644 · every bundled design's PDF reads each entry head in its form's order, a two-line head on two lines",
              arguments: ["compact", "line", "minimal", "modern", "professional"])
        func entryHeads(design: String) async throws {
            try await IOSPDFRendererTests.checks().entryHeadsRead(design: design)
        }
    }

    @MainActor
    @Suite("#78 · R8 on the renderer")
    struct R8 {
        @Test("a script in the document does not run")
        func script() async throws { try await IOSPDFRendererTests.checks().scriptDoesNotRun() }

        @Test("a remote image, stylesheet and font make no connection")
        func remoteResources() async throws { try await IOSPDFRendererTests.checks().remoteResourcesMakeNoConnection() }

        @Test("a link and a meta refresh are not followed")
        func linkAndRefresh() async throws { try await IOSPDFRendererTests.checks().linkAndRefreshAreNotFollowed() }

        @Test("the PDF still holds the document's text after those attempts")
        func keepsItsText() async throws { try await IOSPDFRendererTests.checks().documentKeepsItsText() }
    }

    /// Recorded: iOS keeps no link annotation.
    @MainActor
    @Suite("#78 · link annotations")
    struct LinkAnnotations {
        @Test("the annotations match the builder's hrefs, or the platform keeps none, as recorded")
        func annotations() async throws { try await IOSPDFRendererTests.checks().linkAnnotations(kept: false) }
    }

    @MainActor
    @Suite("#78 · the geometry of the real PDFs")
    struct Geometry {
        @Test("no violation for the fixture")
        func fixture() async throws { try await IOSPDFRendererTests.checks().fixtureGeometry() }

        @Test("#562 · every line of a bundled design is sized from the page's content, as PDFKit's fonts size it",
              arguments: ["compact", "line", "minimal", "modern", "professional"])
        func glyphHeights(design: String) async throws {
            let pdf = try await IOSPDFRendererTests.checks().glyphHeightsAgreeWithPDFKit(design: design)
            let reading = try #require(PDFKitInspector().reading(of: pdf))
            #expect(reading.linesSizedByAttributedText == 0, "\(reading.linesSizedByAttributedText) lines sized by PDFKit's fonts")
        }
    }

    @MainActor
    @Suite("#467 · page breaks of the bundled designs and of imported designs at the contract's limits")
    struct PageBreakChecks {
        @Test("no section's start at a page's foot or moved whole off a half-empty page, no blank page, no cut line and no lost text, wherever the page breaks",
              arguments: ["compact", "line", "minimal", "modern", "professional"], PageBreakDocument.Body.allCases)
        func bundled(design: String, body: PageBreakDocument.Body) async throws {
            try await IOSPDFRendererTests.checks().pageBreaks(design: design, body: body)
        }

        /// Avenir's letters are higher than the system font's: in a design with low lines, the line that opens a page
        /// was printed at the foot of the page before too.
        @Test("a design in Avenir prints no line twice, wherever the page breaks (#1052)",
              arguments: ["compact", "line", "minimal", "modern", "professional"])
        func avenir(design: String) async throws {
            try await IOSPDFRendererTests.checks().pageBreaks(design: design, fonts: .avenir, body: .longFirstRole)
        }

        /// A head's own line height may be lower than Avenir's letters: the name, the title and the contacts open the
        /// first page, which has no page before it, and a section's title and a job's title are kept whole, so only
        /// their first line can open a page, with the room the design leaves above it.
        @Test("a design in Avenir prints no line twice when its name, titles and contacts wrap (#1052)",
              arguments: ["compact", "line", "minimal", "modern", "professional"])
        func wrappedHeads(design: String) async throws {
            try await IOSPDFRendererTests.checks().wrappedHeadsPrintOnce(design: design, fonts: .avenir)
        }

        /// A title with the most spacing below it the contract allows is never alone at a page's foot, and an entry the
        /// design does not keep whole, or lays out as a grid or a flex column, breaks only between two lines (#638).
        @Test("an imported design at the contract's limits keeps its pages as a bundled one does (#467, #638)",
              arguments: PageBreakDocument.LimitDesign.allCases, PageBreakDocument.Body.allCases)
        func imported(design: PageBreakDocument.LimitDesign, body: PageBreakDocument.Body) async throws {
            try await IOSPDFRendererTests.checks().pageBreaks(imported: design, body: body)
        }
    }

    @MainActor
    @Suite("#469 · a CV in two columns")
    struct SideColumn {
        @Test("each column prints whole and in order, and no job's head is left alone at a page's foot, wherever the pages break")
        func wholeColumns() async throws { try await IOSPDFRendererTests.checks().sideColumns() }

        @Test("under a header taller than a page nothing stands beside, and the PDF holds every text")
        func tallHeader() async throws { try await IOSPDFRendererTests.checks().sideColumnUnderATallHeader() }

        @Test("contacts that wrap beside others in the header are whole")
        func headerForms() async throws { try await IOSPDFRendererTests.checks().sideColumnHeaderForms() }

        @Test("a design with every other form of markup, its contacts beside the name, prints both columns whole, signs included (#1052)")
        func everyOtherForm() async throws { try await IOSPDFRendererTests.checks().sideColumnWithEveryOtherForm() }

        @Test("each line is seen to its ends or the PDF is refused, whatever the borders, paddings and widths")
        func edges() async throws { try await IOSPDFRendererTests.checks().sideColumnsShowTheirLines() }

        @Test("the accents of a column's first line are printed, and a low line that opens the page is not taken for a cut one")
        func firstLines() async throws { try await IOSPDFRendererTests.checks().sideColumnsShowTheirFirstLine() }

        @Test("a box wider than its column paints nothing over the other column, and a text cut there is reported")
        func paint() async throws { try await IOSPDFRendererTests.checks().sideColumnsKeepTheirPaint() }
    }

    @MainActor
    @Suite("#558 · where the text of the bundled designs lands")
    struct Layout {
        /// Compares each design's layout with the stored reference of this device and system version; with `RECORD_LAYOUTS`
        /// set it writes the layout there instead and fails, so a recording run never passes (the commands are in
        /// `LayoutReferenceStore`).
        @Test("every line of each bundled design lands where the layout reference of this device and system version has it",
              arguments: ["compact", "line", "minimal", "modern", "professional"], LayoutDocument.allCases)
        func bundled(design: String, document: LayoutDocument) async throws {
            let checks = try await IOSPDFRendererTests.checks()
            if let folder = LayoutRecording.folder {
                try await checks.recordLayout(design: design, document: document, into: folder)
            } else {
                let stored = LayoutReferenceStore(resources: try #require(Bundle.module.resourceURL))
                try await checks.checkLayout(design: design, document: document, against: stored)
            }
        }
    }

    @MainActor
    @Suite("#78 · the step budget")
    struct StepBudget {
        @Test("real documents use at most 10% of the budget")
        func budget() async throws { try await IOSPDFRendererTests.checks().stepBudget() }
    }
}
#endif
