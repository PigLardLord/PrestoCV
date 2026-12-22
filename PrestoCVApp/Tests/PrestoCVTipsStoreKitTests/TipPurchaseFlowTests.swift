#if canImport(StoreKit) && os(macOS)
import AppKit
import DiagnosticLogging
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import StoreKit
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

/// A window that a closing does not free, so that it stays listed, as a window that something else retains.
@MainActor
private func retainedWindow() -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled, .closable],
        backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    return window
}

/// A purchase that calls no store: the product lookup waits at the gate, the window's facts are those of a hidden app, and
/// each start is counted.
@MainActor
private func gatedFlow(_ gate: LookupGate, counting starts: Starts) -> TipPurchaseFlow<String, NSWindow, String> {
    // What a hidden app shows of a window that is retained and still listed, closed or not
    let hiddenAppFacts = MacWindowFacts(isVisible: false, isMiniaturized: false, appIsHidden: true, isListed: true)
    return TipPurchaseFlow(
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
}

/// A purchase that calls no store, in a window that stays open: the product lookup answers at once.
@MainActor
private func openFlow(
    counting starts: Starts, lookup: @escaping @MainActor () async throws -> String?
) -> TipPurchaseFlow<String, NSWindow, String> {
    TipPurchaseFlow(
        lookup: { _ in try await lookup() },
        isOpen: { _ in true },
        startIn: { _, _ in
            starts.inWindow += 1
            return "started in the window"
        },
        start: { _ in
            starts.storePicks += 1
            return "started where the store picks"
        },
        read: { _ in .cancelled })
}

@MainActor
@Suite("The purchase of a tip when its Mac window closes")
struct TipPurchaseFlowTests {
    /// The tip jar's limit: the real clock never reaches it in these tests.
    private static let anyLimit = Duration.seconds(15)

    @Test("a tap whose window closes while the product loads, after its view is gone, starts no purchase and shows nothing, with the window retained and listed and the app hidden")
    func tapClosedWhileTheViewIsGone() async {
        let tapped = retainedWindow()
        let gate = LookupGate()
        let starts = Starts()
        let logger = KeptLogger()
        // The tip jar buys through the adapter's own watch and purchase, over a flow that calls no store
        let model = TipJarViewModel(
            selling: StoreKitTips(logger: logger, flow: gatedFlow(gate, counting: starts)), clock: ContinuousClock(), limit: Self.anyLimit
        )
        var anchor: ViewAnchor? = ViewAnchor(reading: tapped)

        guard let purchase = model.buy(.small, in: { anchor!.window }) else {
            Issue.record("the tap started no purchase")
            return
        }
        for await _ in gate.reached { break }
        anchor = nil
        tapped.close()
        await gate.release()
        await purchase.value

        #expect(anchor == nil)
        #expect(starts.inWindow == 0)
        #expect(starts.storePicks == 0)
        #expect(model.attempt == .idle)
        #expect(logger.entries.map(\.fields) == [[.token("outcome", "windowClosed")]])
        withExtendedLifetime(tapped) {}
    }

    @Test("a window closed while the product loads starts no purchase, though the view is gone, the window retained and listed, and the app hidden")
    func closedWhileTheViewIsGone() async {
        let tapped = retainedWindow()
        let gate = LookupGate()
        let starts = Starts()
        let flow = gatedFlow(gate, counting: starts)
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

    @Test("a tap in a window that stays open starts the purchase in that window")
    func openWindowStartsThere() async {
        let tapped = retainedWindow()
        let starts = Starts()

        let answer = await openFlow(counting: starts) { "tip" }
            .answer(buying: .small, in: TipWindowWatch.started(on: TipWindow(weak: tapped)))

        #expect(starts.inWindow == 1)
        #expect(starts.storePicks == 0)
        if case .cancelled = answer {} else { Issue.record("expected what the store answered, got \(answer)") }
        withExtendedLifetime(tapped) {}
    }

    @Test("a tap whose window is not known starts the purchase where the store picks")
    func unknownWindowLeavesTheChoiceToTheStore() async {
        let starts = Starts()

        let answer = await openFlow(counting: starts) { "tip" }.answer(buying: .small, in: .unknown)

        #expect(starts.inWindow == 0)
        #expect(starts.storePicks == 1)
        if case .cancelled = answer {} else { Issue.record("expected what the store answered, got \(answer)") }
    }

    @Test("a tip the store does not sell is refused, and starts no purchase")
    func missingProductIsRefused() async {
        let starts = Starts()

        let answer = await openFlow(counting: starts) { nil }.answer(buying: .small, in: .unknown)

        #expect(starts.inWindow + starts.storePicks == 0)
        if case .refused(.failed) = answer {} else { Issue.record("expected a refusal, got \(answer)") }
    }

    @Test("a lookup that the person cancels is a cancelled purchase, and starts nothing")
    func cancelledLookupIsCancelled() async {
        let starts = Starts()

        let answer = await openFlow(counting: starts) { throw StoreKitError.userCancelled }
            .answer(buying: .small, in: .unknown)

        #expect(starts.inWindow + starts.storePicks == 0)
        if case .cancelled = answer {} else { Issue.record("expected the cancelled answer, got \(answer)") }
    }

    @Test("the store's flow reads a cancelled and a waiting purchase, and a window never shown as closed")
    func storeFlowReadsTheAnswers() async {
        _ = NSApplication.shared
        let flow = StoreKitTips.storeFlow
        let hidden = retainedWindow()

        #expect(!flow.isOpen(hidden))
        let cancelled = await flow.read(.userCancelled)
        if case .cancelled = cancelled {} else { Issue.record("expected the cancelled answer, got \(cancelled)") }
        let waiting = await flow.read(.pending)
        if case .pending = waiting {} else { Issue.record("expected the waiting answer, got \(waiting)") }
    }
}
#endif
