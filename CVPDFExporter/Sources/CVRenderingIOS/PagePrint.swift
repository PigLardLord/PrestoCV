#if os(iOS)   // iOS-only adapter (R11): the whole file is platform-guarded
import Foundation
import UIKit
import Synchronization
import CVRendering
import CVRenderingWebKitSupport

/// One print: the pages of a print renderer, counted and drawn on a thread of their own.
///
/// Counting and drawing the pages of a web view wait, with no limit, for the process that holds the page. That process
/// may be waiting for the main thread itself, for example for a new network process after WebKit ended the last one; on
/// the main thread the two then waited for each other for good (#942). A web view's formatter needs no main thread
/// (`UIPrintFormatter.requiresMainThread`), so the wait is on this thread: the main actor stays free to answer, and a
/// print that still does not end is abandoned.
@MainActor
final class PagePrint {
    struct Printed: Equatable, Sendable { let data: Data, pageCount: Int, requiredPages: Int }

    private let work: PrintWork
    private let progress = PrintProgress()
    /// What the renderer prints from, kept until the thread has ended and let go on the main actor, where a web view
    /// must end.
    private var source: [AnyObject]
    private var waiter: CheckedContinuation<Result<Printed, any Error>, Never>?

    /// The print takes `renderer` over: nothing else may use it from here on. The PDF opens `links` where
    /// `finder` finds them, on the print's thread.
    init(_ renderer: UIPrintPageRenderer, maxPages: Int, keeping source: [AnyObject], links: DocumentLinks,
         finder: any PrintedLinkFinding) {
        work = PrintWork(renderer: renderer, maxPages: maxPages, progress: progress, links: links, finder: finder)
        self.source = source
    }

    /// Prints, once. A print that reaches `timeout`, or whose task is cancelled, is abandoned: iOS offers no way to stop
    /// it, so its thread ends at the next page, or when WebKit answers. At the limit, pages that are all drawn are the PDF,
    /// without the links the thread is still at.
    func run(timeout: MainActorTimeLimit) async throws -> Printed {
        var timer: Task<Void, Never>?
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Result<Printed, any Error>, Never>) in
                waiter = continuation
                timer = Task {
                    do { try await timeout.run() } catch { return }
                    resume(progress.drawn.map { .success($0) } ?? .failure(IOSPDFRenderer.Failure.printTimedOut))
                }
                work.start { self.threadEnded($0) }
            }
        } onCancel: {
            progress.abandon()   // here and not only on the main actor, which may be busy while pages are drawn
            Task { @MainActor in self.resume(.failure(CancellationError())) }
        }
        timer?.cancel()
        try Task.checkCancellation()   // also when the cancellation came while the last page was drawn
        return try result.get()
    }

    private func threadEnded(_ result: Result<Printed, any Error>) {
        source = []
        resume(result)
    }

    private func resume(_ result: Result<Printed, any Error>) {
        progress.abandon()
        waiter?.resume(returning: result)
        waiter = nil
    }
}

/// What the main actor and the print's thread tell each other.
private final class PrintProgress: Sendable {
    private let state = Mutex((isAbandoned: false, drawn: PagePrint.Printed?.none))
    var isAbandoned: Bool { state.withLock { $0.isAbandoned } }
    /// The PDF once all its pages are drawn, still without links.
    var drawn: PagePrint.Printed? { state.withLock { $0.drawn } }
    func abandon() { state.withLock { $0.isAbandoned = true } }
    func finishedDrawing(_ printed: PagePrint.Printed) { state.withLock { $0.drawn = printed } }
}

/// The part of a print that runs on its own thread. A thread and not a task: it may wait for WebKit for a long time, and
/// the threads tasks share must not be held.
private final class PrintWork: NSObject {
    private var renderer: UIPrintPageRenderer?
    private let maxPages: Int
    private let progress: PrintProgress
    private let links: DocumentLinks, finder: any PrintedLinkFinding
    private var ended: (@MainActor (Result<PagePrint.Printed, any Error>) -> Void)?

    init(renderer: UIPrintPageRenderer, maxPages: Int, progress: PrintProgress, links: DocumentLinks, finder: any PrintedLinkFinding) {
        self.renderer = renderer; self.maxPages = maxPages; self.progress = progress
        self.links = links; self.finder = finder
    }

    /// Starts the thread, which alone uses this object from then on, and tells `ended` on the main actor how it went.
    func start(ended: @escaping @MainActor (Result<PagePrint.Printed, any Error>) -> Void) {
        self.ended = ended
        let thread = Thread(target: self, selector: #selector(countAndDraw), object: nil)
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    @objc private func countAndDraw() {
        let result = autoreleasepool { Result { try pages() } }
        renderer = nil
        guard let ended else { return }
        self.ended = nil
        Task { @MainActor in ended(result) }
    }

    private func pages() throws -> PagePrint.Printed {
        let required = renderer?.numberOfPages ?? 0
        guard let renderer, required > 0 else { throw IOSPDFRenderer.Failure.nothingToPrint }
        let kept = min(required, maxPages)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: kept))
        let printed = PagePrint.Printed(data: draw(kept, of: renderer, opening: []), pageCount: kept, requiredPages: required)
        progress.finishedDrawing(printed)
        return PagePrint.Printed(data: linked(printed.data, kept, of: renderer), pageCount: kept, requiredPages: required)
    }

    /// The same pages with their links, which a web view's pages lose when they are drawn (#390). Where a link lies is known
    /// only once the pages are drawn, so they are drawn once more, and nothing else changes: writing links into a finished
    /// PDF would rewrite it. In the new PDF the links must still stand, and open, where they were found, or the first one stays.
    private func linked(_ data: Data, _ pages: Int, of renderer: UIPrintPageRenderer) -> Data {
        guard !progress.isAbandoned else { return data }
        let places = finder.places(of: links, in: data)
        guard !places.isEmpty else { return data }
        let linked = draw(pages, of: renderer, opening: places)
        guard !progress.isAbandoned, finder.places(of: links, in: linked) == places, finder.opens(places, in: linked) else { return data }
        return linked
    }

    private func draw(_ pages: Int, of renderer: UIPrintPageRenderer, opening places: [PrintedLink]) -> Data {
        let paper = renderer.paperRect
        return UIGraphicsPDFRenderer(bounds: paper).pdfData { context in
            for index in 0..<pages where !progress.isAbandoned {
                context.beginPage()
                renderer.drawPage(at: index, in: paper)
                for place in places where place.pageIndex == index {
                    guard let url = URL(string: place.destination) else { continue }
                    // The box is in the PDF's own space, whose origin is at the foot of the page: `setURL` does not turn it over.
                    context.setURL(url, for: CGRect(x: place.box.x, y: place.box.y, width: place.box.width, height: place.box.height))
                }
            }
        }
    }
}
#endif
