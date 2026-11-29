#if canImport(StoreKit) && os(macOS)
import AppKit
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVTipsStoreKit

/// Holds the product lookup until a test lets it go, and says when it is held.
private actor LookupGate {
    private var held: CheckedContinuation<Void, Never>?
    private let entered: AsyncStream<Void>.Continuation
    let reached: AsyncStream<Void>

    init() {
        (reached, entered) = AsyncStream.makeStream()
    }

    func hold() async {
        await withCheckedContinuation { continuation in
            held = continuation
            entered.yield()
        }
    }

    func release() {
        held?.resume()
        held = nil
    }
}

/// Which starts of a purchase the flow made.
@MainActor
private final class Starts {
    var inWindow = 0
    var storePicks = 0
}

/// What the view that read the window holds, until it goes.
@MainActor
private final class ViewAnchor {
    let window: TipWindow

    init(reading tapped: NSWindow) {
        window = TipWindow(weak: tapped)
    }
}

@MainActor
@Suite("The purchase of a tip when its Mac window closes")
struct TipPurchaseFlowTests {
    @Test("a window closed while the product loads starts no purchase, though the view is gone, the window retained and listed, and the app hidden")
    func closedWhileTheViewIsGone() async {
        let tapped = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled, .closable],
            backing: .buffered, defer: true)
        tapped.isReleasedWhenClosed = false
        let gate = LookupGate()
        let starts = Starts()
        // What a hidden app shows of a window that is retained and still listed, closed or not
        let hiddenAppFacts = MacWindowFacts(isVisible: false, isMiniaturized: false, appIsHidden: true, isListed: true)
        let flow = TipPurchaseFlow<String, NSWindow, String>(
            lookup: { _ in
                await gate.hold()
                return "tip"
            },
            isOpen: { _ in hiddenAppFacts.isOpen },
            startIn: { _, _ in
                starts.inWindow += 1
                return "started in the window"
            },
            start: { _ in
                starts.storePicks += 1
                return "started where the store picks"
            },
            read: { _ in .cancelled })
        var anchor: ViewAnchor? = ViewAnchor(reading: tapped)
        let handed = TipWindowWatch.started(on: anchor!.window)

        let purchase = Task { await flow.answer(buying: .small, in: handed) }
        for await _ in gate.reached { break }
        anchor = nil
        tapped.close()
        await gate.release()
        let answer = await purchase.value

        #expect(anchor == nil)
        #expect(starts.inWindow == 0)
        #expect(starts.storePicks == 0)
        if case .windowClosed = answer {} else { Issue.record("expected the window-closed answer, got \(answer)") }
        withExtendedLifetime(tapped) {}
    }
}
#endif
