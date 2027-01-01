#if os(iOS)   // iOS only (R11)
import Testing
import Foundation
import UIKit
import PDFKit
import Synchronization
@testable import CVRenderingIOS
import CVRenderingWebKitSupport
import CVRenderingNativeTestSupport

/// Where a print renderer is on the print's thread.
enum PrintStep: Equatable, Sendable { case count, page(Int) }

/// A gate the print's thread waits at. A wait ends by itself after a few seconds, so that a print on the main thread
/// fails its test and does not hang it.
final class ThreadGate: Sendable {
    private let isOpen = Mutex(false)
    func open() { isOpen.withLock { $0 = true } }
    func wait() {
        let deadline = ContinuousClock.now + .seconds(5)
        while !isOpen.withLock({ $0 }), ContinuousClock.now < deadline { usleep(1_000) }
    }
}

/// Two blank pages of A4 with no web view behind them. It tells `reached` every step it is in, on the thread it is in.
final class TwoPages: UIPrintPageRenderer {
    private let reached: @Sendable (PrintStep) -> Void
    init(reached: @escaping @Sendable (PrintStep) -> Void) { self.reached = reached }
    override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 595, height: 842) }
    override var printableRect: CGRect { paperRect }
    override var numberOfPages: Int { reached(.count); return 2 }
    override func drawPage(at pageIndex: Int, in printableRect: CGRect) { reached(.page(pageIndex)) }
}

@MainActor
@Suite("#942 · a print that cannot hold the main actor", .timeLimit(.minutes(3)))
struct PagePrintTests {
    /// What a print keeps, seen from outside.
    final class Source {}

    let noHurry = MainActorTimeLimit(.seconds(3_600), clock: ContinuousClock())

    @Test("counts and draws the pages on a thread of its own, up to the page limit", arguments: [(5, 2), (1, 1)])
    func prints(maxPages: Int, kept: Int) async throws {
        let onMain = Mutex<[Bool]>([])
        let renderer = TwoPages { _ in onMain.withLock { $0.append(Thread.isMainThread) } }
        let printed = try await PagePrint(renderer, maxPages: maxPages, keeping: []).run(timeout: noHurry)
        #expect(printed.pageCount == kept && printed.requiredPages == 2)
        #expect(PDFDocument(data: printed.data)?.pageCount == kept)
        #expect(onMain.withLock { $0 } == Array(repeating: false, count: 1 + kept))
    }

    @Test("a page count that never returns ends in a failure at the limit, and its source is let go once it returns")
    func countThatNeverReturns() async throws {
        let gate = ThreadGate(), steps = Mutex<[PrintStep]>([])
        var source: Source? = Source()
        weak let kept = source
        let renderer = TwoPages { step in steps.withLock { $0.append(step) }; gate.wait() }
        let print = PagePrint(renderer, maxPages: 2, keeping: [try #require(source)])
        source = nil
        await #expect(throws: IOSPDFRenderer.Failure.printTimedOut) {
            _ = try await print.run(timeout: MainActorTimeLimit(.seconds(60), clock: InstantClock()))
        }
        #expect(kept != nil, "the thread still prints from it")
        gate.open()
        #expect(await eventually { kept == nil })
        #expect(steps.withLock { $0 } == [.count], "an abandoned print draws no page")
    }

    @Test("a cancellation that arrives while the pages are counted or drawn, the last page included, is never a PDF",
          arguments: [PrintStep.count, .page(0), .page(1)])
    func cancelled(during step: PrintStep) async throws {
        let running = Mutex<Task<PagePrint.Printed, any Error>?>(nil)
        let print = PagePrint(TwoPages { if $0 == step { running.withLock { $0?.cancel() } } }, maxPages: 2, keeping: [])
        let task = Task { try await print.run(timeout: noHurry) }
        running.withLock { $0 = task }
        let result = await task.result
        #expect(throws: CancellationError.self) { _ = try result.get() }
    }
}
#endif
