#if os(iOS)   // iOS-only adapter (R11): the whole file is platform-guarded
import UIKit
import WebKit
import CVRendering
import CVRenderingWebKitSupport

/// The iOS PDF renderer (ADR 0003). The HTML is loaded into a secure web view (R8) and paginated by the print system
/// at the page size, so the design's page-break rules apply. A document longer than the page limit keeps its first
/// pages and reports how many it needed. A link opens from its destination's text, where `linkFinder` finds it (#390).
public struct IOSPDFRenderer: PDFRendering {
    public enum Failure: Error, Equatable, Sendable {
        case invalidPageSetup, nothingToPrint, printTimedOut, unreadableOutput
    }

    private let engine: IOSPrintEngine

    /// `rules` is the list the composition root compiled once (R4); `clock` measures the limits of each step.
    @MainActor
    public init(rules: WKContentRuleList, linkFinder: any PrintedLinkFinding, clock: any Clock<Duration>, loadTimeout: Duration = .seconds(30),
                readinessTimeout: Duration = .seconds(10), printTimeout: Duration = .seconds(60)) {
        engine = IOSPrintEngine(rules: rules, linkFinder: linkFinder, loadTimeout: MainActorTimeLimit(loadTimeout, clock: clock),
                                readinessTimeout: MainActorTimeLimit(readinessTimeout, clock: clock),
                                printTimeout: MainActorTimeLimit(printTimeout, clock: clock),
                                makeRenderer: PagePrintRenderer.init(paper:verticalMargin:))
    }

    /// Cancellation, before or during the work, ends in `CancellationError`.
    public func render(html: String, page: PageSetup) async throws -> RenderedPDF {
        try Task.checkCancellation()
        return try await engine.render(html, page)
    }
}

/// Loads the page on the main actor, where WebKit lives, and has it printed (`PagePrint`).
@MainActor
final class IOSPrintEngine {
    /// Renders between the start of their load and their end. The tests read it to cancel a render that is working.
    private(set) static var rendersInFlight = 0

    let rules: WKContentRuleList
    let linkFinder: any PrintedLinkFinding
    let loadTimeout: MainActorTimeLimit, readinessTimeout: MainActorTimeLimit, printTimeout: MainActorTimeLimit
    /// Makes the print renderer of one render, for a paper and its vertical margin.
    let makeRenderer: @MainActor (_ paper: CGRect, _ verticalMargin: Double) -> UIPrintPageRenderer

    init(rules: WKContentRuleList, linkFinder: any PrintedLinkFinding, loadTimeout: MainActorTimeLimit, readinessTimeout: MainActorTimeLimit,
         printTimeout: MainActorTimeLimit,
         makeRenderer: @escaping @MainActor (_ paper: CGRect, _ verticalMargin: Double) -> UIPrintPageRenderer) {
        self.rules = rules; self.linkFinder = linkFinder
        self.loadTimeout = loadTimeout; self.readinessTimeout = readinessTimeout; self.printTimeout = printTimeout
        self.makeRenderer = makeRenderer
    }

    func render(_ html: String, _ page: PageSetup) async throws -> RenderedPDF {
        guard page.maxPages >= 1, page.widthPoints > 0, page.heightPoints > 2 * page.verticalMarginPoints else {
            throw IOSPDFRenderer.Failure.invalidPageSetup
        }
        Self.rendersInFlight += 1
        defer { Self.rendersInFlight -= 1 }
        let paper = CGRect(x: 0, y: 0, width: page.widthPoints, height: page.heightPoints)
        // The print formatter lays the page out at the web view's width. The view is never shown: printing on iOS
        // needs no window, and the readiness wait needs no animation frame.
        let view = WKWebView(frame: paper, configuration: SecureWebViewConfiguration.make(rules: rules))
        let delegate = SingleLoadNavigationDelegate()
        // The web view holds its navigation delegate weakly: it must refuse every later navigation until the end (R8).
        defer { withExtendedLifetime(delegate) {} }

        do { try await delegate.load(html, in: view, timeout: loadTimeout) }
        catch .cancelled { throw CancellationError() }
        do { try await DocumentReadiness.wait(in: view, timeout: readinessTimeout) }
        catch .cancelled { throw CancellationError() }
        let links = try await linksShown(in: view)
        try Task.checkCancellation()

        let renderer = makeRenderer(paper, page.verticalMarginPoints)
        let formatter = view.viewPrintFormatter()
        formatter.maximumContentWidth = paper.width   // the left and right margins are the design's padding
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        let print = PagePrint(renderer, maxPages: page.maxPages, keeping: [view, delegate],
                              links: links, finder: linkFinder)
        let printed = try await PageHold.keepAwake(view) { try await print.run(timeout: printTimeout) }
        try await Self.check(printed.data, holds: printed.pageCount)
        try Task.checkCancellation()
        return RenderedPDF(data: printed.data, pageCount: printed.pageCount, requiredPages: printed.requiredPages)
    }

    /// The links the page shows. A page whose links cannot be read prints without them: each destination is also text.
    private func linksShown(in view: WKWebView) async throws -> DocumentLinks {
        do { return try await ShownLinks.read(in: view, timeout: readinessTimeout) }
        catch .cancelled { throw CancellationError() }
        catch { return DocumentLinks(shown: [], text: "") }
    }

    /// The PDF must read back with the pages it was drawn with.
    /// Core Graphics parses the whole PDF to count its pages, and needs no main thread for it, so the check runs off
    /// the main actor: WebKit's load before it is what must stay there.
    @concurrent private nonisolated static func check(_ data: Data, holds pages: Int) async throws {
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
              document.numberOfPages == pages else {
            throw IOSPDFRenderer.Failure.unreadableOutput
        }
    }
}

/// A print renderer with a fixed paper and printable area, which `UIPrintPageRenderer` otherwise takes from a printer.
/// Every page keeps the vertical margin free at its top and bottom; the left and right margins are the design's.
private final class PagePrintRenderer: UIPrintPageRenderer {
    private let paper: CGRect, printable: CGRect

    init(paper: CGRect, verticalMargin: Double) {
        self.paper = paper
        printable = paper.insetBy(dx: 0, dy: verticalMargin)
        super.init()
    }

    override var paperRect: CGRect { paper }
    override var printableRect: CGRect { printable }
}
#endif
