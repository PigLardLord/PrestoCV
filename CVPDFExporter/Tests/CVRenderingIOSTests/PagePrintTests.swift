#if os(iOS)   // iOS only (R11)
import Testing
import Foundation
import UIKit
import WebKit
import PDFKit
import Synchronization
@testable import CVRenderingIOS
import CVRendering
import CVRenderingWebKitSupport
import CVRenderingNativeTestSupport

/// Where a print renderer is on the print's thread.
enum PrintStep: Equatable, Sendable { case count, page(Int) }

/// A gate the print's thread waits at. A wait ends by itself after half a minute, so that a print on the main thread
/// fails its test and does not hang it.
final class ThreadGate: Sendable {
    private let isOpen = Mutex(false)
    func open() { isOpen.withLock { $0 = true } }
    func wait() {
        let deadline = ContinuousClock.now + .seconds(30)
        while !isOpen.withLock({ $0 }), ContinuousClock.now < deadline { usleep(1_000) }
    }
}

/// Two blank pages of A4 with no web view behind them. It tells `reached` every step it is in, on the thread it is in,
/// and `ended` when the print has let it go.
final class TwoPages: UIPrintPageRenderer {
    private let reached: @Sendable (PrintStep) -> Void
    private let ended: @Sendable () -> Void
    init(reached: @escaping @Sendable (PrintStep) -> Void, ended: @escaping @Sendable () -> Void) {
        self.reached = reached; self.ended = ended
    }
    convenience init(reached: @escaping @Sendable (PrintStep) -> Void) { self.init(reached: reached, ended: {}) }
    deinit { ended() }
    override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 595, height: 842) }
    override var printableRect: CGRect { paperRect }
    override var numberOfPages: Int { reached(.count); return 2 }
    override func drawPage(at pageIndex: Int, in printableRect: CGRect) { reached(.page(pageIndex)) }
}

/// Finds the places its test gives it, whatever the PDF holds.
struct StubFinder: PrintedLinkFinding {
    var opens = true
    var found: @Sendable () -> [PrintedLink] = { [] }
    func places(of links: DocumentLinks, in data: Data) -> [PrintedLink] { found() }
    func opens(_ places: [PrintedLink], in data: Data) -> Bool { opens }
}

@MainActor
@Suite("#942 · a print that cannot hold the main actor", .timeLimit(.minutes(3)))
struct PagePrintTests {
    /// What a print keeps, seen from outside.
    final class Source {}

    /// The links of blank pages, where a stub finds what its test says.
    let none = DocumentLinks(shown: [], text: "")
    let noHurry = MainActorTimeLimit(.seconds(3_600), clock: ContinuousClock())

    @Test("counts and draws the pages on a thread of its own, up to the page limit", arguments: [(5, 2), (1, 1)])
    func prints(maxPages: Int, kept: Int) async throws {
        let onMain = Mutex<[Bool]>([])
        let renderer = TwoPages { _ in onMain.withLock { $0.append(Thread.isMainThread) } }
        let printed = try await PagePrint(renderer, maxPages: maxPages, keeping: [], links: none, finder: StubFinder()).run(timeout: noHurry)
        #expect(printed.pageCount == kept && printed.requiredPages == 2)
        #expect(PDFDocument(data: printed.data)?.pageCount == kept)
        #expect(onMain.withLock { $0 } == Array(repeating: false, count: 1 + kept))
    }

    /// A link in the corner of a page, where a PDF counts up from the foot.
    nonisolated static let link = PrintedLink(pageIndex: 1, box: PDFBox(x: 50, y: 700, width: 120, height: 12), destination: "https://a.example/me")

    @Test("the links found in the printed pages open from where they were found, and the thread reads them")
    func links() async throws {
        let steps = Mutex<[PrintStep]>([]), onMain = Mutex<[Bool]>([])
        let print = PagePrint(TwoPages { step in steps.withLock { $0.append(step) } }, maxPages: 2, keeping: [], links: none, finder: StubFinder {
            onMain.withLock { $0.append(Thread.isMainThread) }
            return [Self.link]
        })
        let read = try #require(PDFDocument(data: try await print.run(timeout: noHurry).data))
        #expect(read.pageCount == 2 && read.page(at: 0)?.annotations.isEmpty == true)
        let annotation = try #require(read.page(at: 1)?.annotations.first)
        #expect(annotation.url?.absoluteString == Self.link.destination && read.page(at: 1)?.annotations.count == 1)
        let box = annotation.bounds
        #expect(abs(box.minX - 50) < 0.1 && abs(box.minY - 700) < 0.1 && abs(box.width - 120) < 0.1 && abs(box.height - 12) < 0.1, "\(box)")
        #expect(onMain.withLock { $0 } == [false, false])
        #expect(steps.withLock { $0 } == [.count, .page(0), .page(1), .page(0), .page(1)])
    }

    @Test("pages without a link are drawn once")
    func noLinks() async throws {
        let steps = Mutex<[PrintStep]>([])
        let print = PagePrint(TwoPages { step in steps.withLock { $0.append(step) } }, maxPages: 2, keeping: [], links: none, finder: StubFinder())
        _ = try await print.run(timeout: noHurry)
        #expect(steps.withLock { $0 } == [.count, .page(0), .page(1)])
    }

    @Test("links that are no longer where they were found are left out, and the pages stay")
    func movedLinks() async throws {
        let looks = Mutex(0)
        let print = PagePrint(TwoPages { _ in }, maxPages: 2, keeping: [], links: none, finder: StubFinder {
            looks.withLock { $0 += 1; return $0 } == 1 ? [Self.link] : []
        })
        let read = try #require(PDFDocument(data: try await print.run(timeout: noHurry).data))
        #expect(read.pageCount == 2 && read.page(at: 1)?.annotations.isEmpty == true)
    }

    @Test("links that do not open where they were found are left out")
    func linksThatOpenElsewhere() async throws {
        let finder = StubFinder(opens: false) { [Self.link] }
        let print = PagePrint(TwoPages { _ in }, maxPages: 2, keeping: [], links: none, finder: finder)
        let read = try #require(PDFDocument(data: try await print.run(timeout: noHurry).data))
        #expect(read.pageCount == 2 && read.page(at: 1)?.annotations.isEmpty == true)
    }

    /// The steps of a print with a link: 1 counts the pages, 2 and 3 draw them, 4 looks for the link, 5 and 6 draw again,
    /// 7 looks again.
    @Test("pages that are drawn are the PDF at the limit, however long their links take, and the source stays until the thread ends",
          arguments: 4...7)
    func linksThatTakeTooLong(stuckAt step: Int) async throws {
        let gate = ThreadGate(), limit = HeldClock(), steps = Mutex(0)
        var source: Source? = Source()
        weak let kept = source
        let reached: @Sendable () -> Void = {
            guard steps.withLock({ $0 += 1; return $0 }) == step else { return }
            limit.release()
            gate.wait()
        }
        let print = PagePrint(TwoPages { _ in reached() }, maxPages: 2, keeping: [try #require(source)], links: none, finder: StubFinder {
            reached()
            return [Self.link]
        })
        source = nil
        let printed = try await print.run(timeout: MainActorTimeLimit(.seconds(1), clock: limit))
        let read = try #require(PDFDocument(data: printed.data))
        #expect(printed.pageCount == 2 && printed.requiredPages == 2 && read.pageCount == 2)
        #expect(read.page(at: 1)?.annotations.isEmpty == true)
        #expect(kept != nil, "the thread still prints from it")
        gate.open()
        #expect(await eventually { kept == nil })
        #expect(steps.withLock { $0 } == step, "an abandoned print goes no further")
    }

    @Test("a cancellation that arrives while the links are looked for is never a PDF, and draws no page", arguments: [1, 2])
    func cancelledAtTheLinks(look: Int) async throws {
        let running = Mutex<Task<PagePrint.Printed, any Error>?>(nil), steps = Mutex<[PrintStep]>([]), looks = Mutex(0)
        let print = PagePrint(TwoPages { step in steps.withLock { $0.append(step) } }, maxPages: 2, keeping: [], links: none, finder: StubFinder {
            if looks.withLock({ $0 += 1; return $0 }) == look { running.withLock { $0?.cancel() } }
            return [Self.link]
        })
        let task = Task { try await print.run(timeout: noHurry) }
        running.withLock { $0 = task }
        let result = await task.result
        #expect(throws: CancellationError.self) { _ = try result.get() }
        #expect(steps.withLock { $0 }.count == 1 + 2 * look)
    }

    @Test("a page count that never returns ends in a failure at the limit, and its source is let go once it returns")
    func countThatNeverReturns() async throws {
        let gate = ThreadGate(), steps = Mutex<[PrintStep]>([])
        var source: Source? = Source()
        weak let kept = source
        let renderer = TwoPages { step in steps.withLock { $0.append(step) }; gate.wait() }
        let print = PagePrint(renderer, maxPages: 2, keeping: [try #require(source)], links: none, finder: StubFinder())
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
        let print = PagePrint(TwoPages { if $0 == step { running.withLock { $0?.cancel() } } }, maxPages: 2, keeping: [], links: none, finder: StubFinder())
        let task = Task { try await print.run(timeout: noHurry) }
        running.withLock { $0 = task }
        let result = await task.result
        #expect(throws: CancellationError.self) { _ = try result.get() }
    }

    @Test("a cancelled print that is stuck ends while it is still stuck, and draws no page once it goes on")
    func cancelledWhileStuck() async throws {
        let gate = ThreadGate(), steps = Mutex<[PrintStep]>([]), wentOn = Mutex(false)
        var source: Source? = Source()
        weak let kept = source
        let renderer = TwoPages { step in
            steps.withLock { $0.append(step) }
            gate.wait()
            wentOn.withLock { $0 = true }
        }
        let print = PagePrint(renderer, maxPages: 2, keeping: [try #require(source)], links: none, finder: StubFinder())
        source = nil
        let task = Task { try await print.run(timeout: noHurry) }
        #expect(await eventually { steps.withLock { $0 } == [.count] })
        task.cancel()
        let result = await task.result
        #expect(wentOn.withLock { $0 } == false, "the cancellation waited for the print")
        #expect(throws: CancellationError.self) { _ = try result.get() }
        gate.open()
        #expect(await eventually { kept == nil })
        #expect(steps.withLock { $0 } == [.count])
    }

    @Test("no page is drawn after a cancellation, even before the main actor has run", arguments: [
        (PrintStep.count, [PrintStep.count]), (.page(0), [.count, .page(0)]),
    ])
    func cancelledWithABusyMainActor(during step: PrintStep, drawn: [PrintStep]) async throws {
        let steps = Mutex<[PrintStep]>([]), running = Mutex<Task<PagePrint.Printed, any Error>?>(nil)
        let isHeld = ThreadGate(), printEnded = ThreadGate()
        let print = PagePrint(TwoPages(reached: { reached in
            steps.withLock { $0.append(reached) }
            guard reached == step else { return }
            Task { @MainActor in isHeld.open(); printEnded.wait() }
            isHeld.wait()
            running.withLock { $0?.cancel() }
        }, ended: { printEnded.open() }), maxPages: 2, keeping: [], links: none, finder: StubFinder())
        let task = Task { try await print.run(timeout: noHurry) }
        running.withLock { $0 = task }
        let result = await task.result
        #expect(throws: CancellationError.self) { _ = try result.get() }
        #expect(steps.withLock { $0 } == drawn)
    }

    @Test("the print formatter of a web view does not require the main thread")
    func formatterThread() async throws {
        let rules = try await SecureWebViewConfiguration.compileRules()
        let view = WKWebView(frame: .zero, configuration: SecureWebViewConfiguration.make(rules: rules))
        #expect(view.viewPrintFormatter().requiresMainThread == false)
    }
}
#endif
