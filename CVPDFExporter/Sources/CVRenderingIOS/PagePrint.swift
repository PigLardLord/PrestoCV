#if os(iOS)   // iOS-only adapter (R11): the whole file is platform-guarded
import Foundation
import UIKit
import Synchronization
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
    private let isAbandoned = Flag()
    /// What the renderer prints from, kept until the thread has ended and let go on the main actor, where a web view
    /// must end.
    private var source: [AnyObject]
    private var waiter: CheckedContinuation<Result<Printed, any Error>, Never>?

    /// The print takes `renderer` over: nothing else may use it from here on.
    init(_ renderer: UIPrintPageRenderer, maxPages: Int, keeping source: [AnyObject]) {
        work = PrintWork(renderer: renderer, maxPages: maxPages, isAbandoned: isAbandoned)
        self.source = source
    }

    /// Prints, once. A print that reaches `timeout`, or whose task is cancelled, is abandoned: iOS offers no way to stop
    /// it, so its thread ends at the next page, or when WebKit answers.
    func run(timeout: MainActorTimeLimit) async throws -> Printed {
        var timer: Task<Void, Never>?
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Result<Printed, any Error>, Never>) in
                waiter = continuation
                timer = Task {
                    do { try await timeout.run() } catch { return }
                    resume(.failure(IOSPDFRenderer.Failure.printTimedOut))
                }
                work.start { self.threadEnded($0) }
            }
        } onCancel: {
            isAbandoned.raise()   // here and not only on the main actor, which may be busy while pages are drawn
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
        isAbandoned.raise()
        waiter?.resume(returning: result)
        waiter = nil
    }
}

/// Raised once, on any thread.
private final class Flag: Sendable {
    private let value = Mutex(false)
    var isRaised: Bool { value.withLock { $0 } }
    func raise() { value.withLock { $0 = true } }
}

/// The part of a print that runs on its own thread. A thread and not a task: it may wait for WebKit for a long time, and
/// the threads tasks share must not be held.
private final class PrintWork: NSObject {
    private var renderer: UIPrintPageRenderer?
    private let maxPages: Int
    private let isAbandoned: Flag
    private var ended: (@MainActor (Result<PagePrint.Printed, any Error>) -> Void)?

    init(renderer: UIPrintPageRenderer, maxPages: Int, isAbandoned: Flag) {
        self.renderer = renderer; self.maxPages = maxPages; self.isAbandoned = isAbandoned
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
        let data = UIGraphicsPDFRenderer(bounds: renderer.paperRect).pdfData { context in
            for index in 0..<kept where !isAbandoned.isRaised {
                context.beginPage()
                renderer.drawPage(at: index, in: renderer.paperRect)
            }
        }
        return PagePrint.Printed(data: data, pageCount: kept, requiredPages: required)
    }
}
#endif
