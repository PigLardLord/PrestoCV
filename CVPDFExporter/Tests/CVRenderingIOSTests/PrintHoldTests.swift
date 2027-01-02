#if os(iOS)   // iOS only (R11)
import Testing
import Foundation
import UIKit
import WebKit
import Synchronization
import CVRendering
@testable import CVRenderingIOS
@testable import CVRenderingWebKitSupport
import CVRenderingPDFKitInspector
import CVRenderingTestSupport
import CVRenderingNativeTestSupport

/// How a render ends, the success included.
enum PrintExit: CaseIterable, Sendable { case success, noPages, limit, cancellation, processGone }

/// Watches one real print from its own thread. At the first step the print reaches, it does what `exit` asks for.
@MainActor
final class PrintWatch {
    let exit: PrintExit
    weak var pages: WatchedPages?
    /// The web view the pages are printed from, known from the first step on.
    var view: WKWebView?
    var render: Task<RenderedPDF, any Error>?
    /// What the script world held at each step: "function" while the page is held.
    private(set) var marks: [(step: PrintStep, mark: String?)] = []
    let limit = HeldClock()
    /// Opened once the render has ended: a print that is abandoned waits for it, as one that is stuck does.
    nonisolated let renderEnded = ThreadGate()

    init(_ exit: PrintExit) { self.exit = exit }

    /// Called on the print's thread, which waits here while the main actor looks into the page.
    nonisolated func reached(_ step: PrintStep) {
        let isSeen = ThreadGate()
        Task { @MainActor in
            await see(step)
            isSeen.open()
        }
        isSeen.wait()
        if exit == .limit || exit == .cancellation { renderEnded.wait() }
    }

    private func see(_ step: PrintStep) async {
        view = (pages?.printFormatters?.first as? UIViewPrintFormatter)?.view as? WKWebView
        guard let view else { return }
        do { marks.append((step, try await IOSPDFRendererTests.PrintHoldTests.mark(in: view))) }
        catch { marks.append((step, "\(error)")) }
        switch exit {
        case .success, .noPages: break
        case .limit: limit.release()
        case .cancellation: render?.cancel()
        case .processGone:
            let process = (view.value(forKey: "_webProcessIdentifier") as? NSNumber)?.int32Value
            if let process, process > 0 { kill(process, SIGKILL) }
            limit.release()   // WebKit may leave the print waiting, which then ends at its limit
        }
    }
}

/// A clock whose sleeps end once it is released.
final class HeldClock: Clock {
    private let isReleased = Mutex(false)
    var now: ContinuousClock.Instant { .now }
    var minimumResolution: Duration { .zero }
    func release() { isReleased.withLock { $0 = true } }
    func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
        while !isReleased.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(10)) }
    }
}

/// The pages of a real web view on A4, told to a watch as they are counted and drawn.
final class WatchedPages: UIPrintPageRenderer {
    private let paper: CGRect, watch: PrintWatch
    init(paper: CGRect, watch: PrintWatch) { self.paper = paper; self.watch = watch }

    override var paperRect: CGRect { paper }
    override var printableRect: CGRect { paper }
    override var numberOfPages: Int {
        watch.reached(.count)
        return watch.exit == .noPages ? 0 : super.numberOfPages
    }
    override func drawPage(at pageIndex: Int, in printableRect: CGRect) {
        watch.reached(.page(pageIndex))
        super.drawPage(at: pageIndex, in: printableRect)
    }
}

/// Nested in the renderer's serialized suite, so no other test's render runs while these do.
extension IOSPDFRendererTests {
    @MainActor
    @Suite("#942 · the page is held awake while its pages are counted and drawn")
    struct PrintHoldTests {
        static func mark(in view: WKWebView) async throws -> String? {
            let script = "return typeof globalThis.\(PageHold.marker)"
            return try await DocumentReadiness.evaluate(script, in: view, timeout: patient)
        }

        static var patient: MainActorTimeLimit { MainActorTimeLimit(.seconds(30), clock: ContinuousClock()) }

        @Test("the hold is there at every step of a print, and gone with the web view after every kind of end",
              arguments: PrintExit.allCases)
        func held(until exit: PrintExit) async throws {
            let watch = PrintWatch(exit)
            let engine = IOSPrintEngine(rules: try await SecureWebViewConfiguration.compileRules(), linkFinder: PDFKitLinkFinder(),
                                        loadTimeout: Self.patient, readinessTimeout: Self.patient,
                                        printTimeout: MainActorTimeLimit(.seconds(1), clock: watch.limit),
                                        makeRenderer: { paper, _ in
                let pages = WatchedPages(paper: paper, watch: watch)
                watch.pages = pages
                return pages
            })
            let html = try ContractFixture.rendered().html
            let render = Task { try await engine.render(html, .a4) }
            watch.render = render
            let result = await render.result
            #expect(Self.isExpected(result, for: exit), "\(result)")
            #expect(watch.marks.first?.step == .count)
            #expect(watch.marks.allSatisfy { $0.mark == "function" }, "\(watch.marks)")
            if exit == .success { #expect(watch.marks.contains { $0.step == .page(0) }) }

            weak let kept = watch.view
            if exit != .processGone { #expect(try await Self.mark(in: try #require(watch.view)) == "undefined") }
            watch.view = nil
            watch.renderEnded.open()
            #expect(await eventually { kept == nil }, "the web view outlives its render")
        }

        private static func isExpected(_ result: Result<RenderedPDF, any Error>, for exit: PrintExit) -> Bool {
            switch (exit, result) {
            case (.success, .success), (.processGone, .failure): true
            case (.noPages, .failure(let error)): error as? IOSPDFRenderer.Failure == .nothingToPrint
            case (.limit, .failure(let error)): error as? IOSPDFRenderer.Failure == .printTimedOut
            case (.cancellation, .failure(let error)): error is CancellationError
            default: false
            }
        }
    }
}
#endif
