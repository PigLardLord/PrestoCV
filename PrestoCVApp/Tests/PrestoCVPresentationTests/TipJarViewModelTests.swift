import Foundation
import PrestoCVCoreTestSupport
import PrestoCVWorkflowPorts
import Synchronization
import Testing

@testable import PrestoCVPresentation

@MainActor
@Suite("TipJarViewModel")
struct TipJarViewModelTests {

    private let all = [
        TipOffer(size: .small, price: "€1.99"), TipOffer(size: .medium, price: "€4.99"),
        TipOffer(size: .large, price: "€9.99"),
    ]

    private let rows = [
        TipRow(size: .small, price: "€1.99"), TipRow(size: .medium, price: "€4.99"), TipRow(size: .large, price: "€9.99"),
    ]

    private static let limit = Duration.seconds(15)

    private func makeModel(_ selling: any TipSelling, clock: ManualClock) -> TipJarViewModel {
        TipJarViewModel(selling: selling, clock: clock, limit: Self.limit)
    }

    @Test("the model shows loading until it has read the offers")
    func loadingFirst() {
        let model = makeModel(StubTips(canPay: true, result: .success(all)), clock: ManualClock())

        #expect(model.state == .loading)
    }

    @Test("the offers read are shown as given")
    func offersShown() async {
        let model = makeModel(StubTips(canPay: true, result: .success(all)), clock: ManualClock())

        await model.load()

        #expect(model.state == .offers(rows))
    }

    @Test("a device that may not pay shows the reason and asks the store nothing")
    func notAllowed() async {
        let selling = StubTips(canPay: false, result: .success(all))
        let model = makeModel(selling, clock: ManualClock())

        await model.load()

        #expect(model.state == .unavailable(.notAllowed))
        #expect(selling.asked.withLock { $0 } == 0)
    }

    @Test("an empty answer, an unreachable store and any other fault each show their reason")
    func reasons() async {
        for (result, reason) in [
            (Result<[TipOffer], TipFailure>.success([]), TipUnavailability.noOffers),
            (.failure(.unreachable), .unreachable),
            (.failure(.failed), .failed),
        ] {
            let model = makeModel(StubTips(canPay: true, result: result), clock: ManualClock())

            await model.load()

            #expect(model.state == .unavailable(reason))
        }
    }

    @Test("retry reads the offers again and shows what the store gives now")
    func retryAfterFailure() async {
        let selling = StubTips(canPay: true, result: .failure(.unreachable))
        let model = makeModel(selling, clock: ManualClock())
        await model.load()

        selling.result.withLock { $0 = .success(all) }
        await model.retry()

        #expect(model.state == .offers(rows))
        #expect(selling.asked.withLock { $0 } == 2)
    }

    @Test("an older request that ends after a newer one does not replace the newer result")
    func olderRequestEndsLast() async {
        let selling = GatedTips()
        let model = makeModel(selling, clock: ManualClock())
        var arrivals = selling.arrivals.makeAsyncIterator()

        let older = Task { await model.load() }
        await arrivals.next()
        let newer = Task { await model.retry() }
        await arrivals.next()

        selling.finish(request: 1, with: .success(all))
        await newer.value
        selling.finish(request: 0, with: .failure(.failed))
        await older.value

        #expect(model.state == .offers(rows))
    }

    @Test("an older request that ends while a retry waits leaves the screen loading")
    func olderRequestEndsDuringRetry() async {
        let selling = GatedTips()
        let model = makeModel(selling, clock: ManualClock())
        var arrivals = selling.arrivals.makeAsyncIterator()

        let older = Task { await model.load() }
        await arrivals.next()
        let newer = Task { await model.retry() }
        await arrivals.next()

        selling.finish(request: 0, with: .failure(.failed))
        await older.value
        #expect(model.state == .loading)

        selling.finish(request: 1, with: .success(all))
        await newer.value
        #expect(model.state == .offers(rows))
    }

    // MARK: - A store that does not answer (#740)

    @Test("a store that never answers ends the loading at the limit with the unreachable state, and Try again asks it again")
    func neverAnswersThenRetry() async {
        let selling = HangingTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)

        let loading = Task { await model.load() }
        await waitUntil { clock.sleeping == 1 && selling.asked.withLock { $0 } == 1 }
        #expect(model.state == .loading)
        clock.advance(by: .seconds(14))
        await Task.yield()
        #expect(model.state == .loading, "before the limit the screen still waits")
        clock.advance(by: .seconds(1))
        await loading.value

        #expect(model.state == .unavailable(.unreachable))

        selling.answer.withLock { $0 = .success(all) }
        await model.retry()

        #expect(model.state == .offers(rows))
        #expect(selling.asked.withLock { $0 } == 2)
    }

    @Test("a store that answers just before the limit shows its offers")
    func answersJustInTime() async {
        let selling = GatedTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)
        var arrivals = selling.arrivals.makeAsyncIterator()

        let loading = Task { await model.load() }
        await arrivals.next()
        await waitUntil { clock.sleeping == 1 }
        clock.advance(by: .seconds(14))
        selling.finish(request: 0, with: .success(all))
        await loading.value

        #expect(model.state == .offers(rows))
        #expect(clock.sleeping == 0, "the limit's wait ended with the read")
    }

    @Test("an answer that comes after the limit is ignored: the screen does not go back to the offers")
    func lateAnswerIgnored() async {
        let selling = GatedTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)
        var arrivals = selling.arrivals.makeAsyncIterator()

        let loading = Task { await model.load() }
        await arrivals.next()
        await waitUntil { clock.sleeping == 1 }
        clock.advance(by: Self.limit)
        await loading.value
        selling.finish(request: 0, with: .success(all))
        for _ in 0..<20 { await Task.yield() }

        #expect(model.state == .unavailable(.unreachable))
    }

    @Test("the pending call is cancelled when the limit passes")
    func pendingCallCancelled() async {
        let selling = HangingTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)

        let loading = Task { await model.load() }
        await waitUntil { clock.sleeping == 1 && selling.asked.withLock { $0 } == 1 }
        clock.advance(by: Self.limit)
        await loading.value
        await waitUntil { selling.cancelled.withLock { $0 } == 1 }

        #expect(selling.cancelled.withLock { $0 } == 1)
    }

    @Test("an answer before the limit leaves no wait on the clock, and a failure before it shows its own reason")
    func failureBeforeTheLimit() async {
        let clock = ManualClock()
        let model = makeModel(StubTips(canPay: true, result: .failure(.failed)), clock: clock)

        await model.load()

        #expect(model.state == .unavailable(.failed))
        #expect(clock.sleeping == 0)
    }

    @Test("a read cancelled while the store hangs writes no state")
    func cancelledReadWritesNothing() async {
        let selling = HangingTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)

        let loading = Task { await model.load() }
        await waitUntil { clock.sleeping == 1 && selling.asked.withLock { $0 } == 1 }
        loading.cancel()
        await loading.value

        #expect(model.state == .loading)
    }

    @Test("when the answer and the limit come at the same moment, the answer wins")
    func answerWinsATie() async {
        let selling = GatedTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)
        var arrivals = selling.arrivals.makeAsyncIterator()
        let loading = Task { await model.load() }
        await arrivals.next()
        await waitUntil { clock.sleeping == 1 }

        // Nothing here suspends, so the read cannot take either result before both are in: the answer is given first
        selling.finish(request: 0, with: .success(all))
        blockBriefly()
        clock.advance(by: Self.limit)
        blockBriefly()
        await loading.value

        #expect(model.state == .offers(rows))
    }

    @Test("a limit that passes for an older read, after Try again, does not touch the newer read")
    func olderLimitAfterRetry() async {
        let selling = GatedTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)
        var arrivals = selling.arrivals.makeAsyncIterator()
        let older = Task { await model.load() }
        await arrivals.next()
        await waitUntil { clock.sleeping == 1 }
        clock.advance(by: .seconds(10))
        let newer = Task { await model.retry() }
        await arrivals.next()
        await waitUntil { clock.sleeping == 2 }

        clock.advance(by: .seconds(5))
        await older.value

        #expect(model.state == .loading, "the older limit passed; the newer read still waits")
        selling.finish(request: 1, with: .success(all))
        await newer.value
        #expect(model.state == .offers(rows))
        selling.finish(request: 0, with: .failure(.failed))
    }

    @Test("a limit that passes while a purchase runs leaves the purchase and the offers as they are")
    func limitDuringPurchase() async {
        let selling = GatedTips()
        let clock = ManualClock()
        let model = makeModel(selling, clock: clock)
        var arrivals = selling.arrivals.makeAsyncIterator()
        let first = Task { await model.load() }
        await arrivals.next()
        selling.finish(request: 0, with: .success(all))
        await first.value
        let reading = Task { await model.load() }
        await arrivals.next()
        await waitUntil { clock.sleeping == 1 }
        let buying = model.buy(.small, in: { .unknown })
        await arrivals.next()

        clock.advance(by: Self.limit)
        await reading.value

        #expect(model.attempt == .buying(.small))
        #expect(model.state == .offers(rows))
        selling.finishPurchase(with: .success(.completed))
        await buying?.value
        #expect(model.attempt == .thanked)
        #expect(model.state == .offers(rows))
        selling.finish(request: 1, with: .success(all))
    }

    // MARK: - Buying a tip

    @Test("a purchase is asked for in the window where the person tapped")
    func purchaseInTheTappingWindow() async {
        let selling = StubTips(canPay: true, result: .success(all))
        let model = makeModel(selling, clock: ManualClock())
        await model.load()

        let left = WindowMark(name: "left")
        let right = WindowMark(name: "right")

        await model.buy(.small, in: { TipWindow(weak: left) })?.value
        await model.buy(.large, in: { TipWindow(weak: right) })?.value

        let names = withExtendedLifetime((left, right)) {
            selling.windows.withLock { $0 }.map { ($0.current() as? WindowMark)?.name }
        }
        #expect(names == ["left", "right"])
    }

    @Test("a completed purchase thanks the person, buys the size chosen and keeps the offers")
    func completedPurchaseThanks() async {
        let selling = StubTips(canPay: true, result: .success(all), purchased: .success(.completed))
        let model = makeModel(selling, clock: ManualClock())
        await model.load()

        await model.buy(.medium, in: { .unknown })?.value

        #expect(model.attempt == .thanked)
        #expect(selling.bought.withLock { $0 } == [.medium])
        #expect(model.state == .offers(rows))
    }

    @Test("a purchase waiting for approval says so and keeps the offers")
    func pendingPurchase() async {
        let model = makeModel(StubTips(canPay: true, result: .success(all), purchased: .success(.pending)), clock: ManualClock())
        await model.load()

        await model.buy(.small, in: { .unknown })?.value

        #expect(model.attempt == .pending)
        #expect(model.state == .offers(rows))
    }

    @Test("a purchase the person cancels leaves the screen as it was")
    func cancelledPurchase() async {
        let model = makeModel(StubTips(canPay: true, result: .success(all), purchased: .success(.cancelled)), clock: ManualClock())
        await model.load()

        await model.buy(.large, in: { .unknown })?.value

        #expect(model.attempt == .idle)
        #expect(model.state == .offers(rows))
    }

    @Test("a purchase that fails says it did not go through, and an unreachable store says so, both keeping the offers")
    func failedPurchase() async {
        for (failure, attempt) in [(TipFailure.failed, TipAttempt.failed), (.unreachable, .unreachable)] {
            let model = makeModel(StubTips(canPay: true, result: .success(all), purchased: .failure(failure)), clock: ManualClock())
            await model.load()

            await model.buy(.small, in: { .unknown })?.value

            #expect(model.attempt == attempt)
            #expect(model.state == .offers(rows))
        }
    }

    @Test("a device the store says may not pay shows the reason in place of the offers")
    func purchaseNotAllowed() async {
        let model = makeModel(StubTips(canPay: true, result: .success(all), purchased: .failure(.notAllowed)), clock: ManualClock())
        await model.load()

        await model.buy(.small, in: { .unknown })?.value

        #expect(model.state == .unavailable(.notAllowed))
        #expect(model.attempt == .idle)
    }

    @Test("while a purchase runs, its row shows it and a second tap buys nothing")
    func secondTapWhileBuying() async {
        let selling = GatedTips()
        let model = makeModel(selling, clock: ManualClock())
        var arrivals = selling.arrivals.makeAsyncIterator()
        let loading = Task { await model.load() }
        await arrivals.next()
        selling.finish(request: 0, with: .success(all))
        await loading.value

        let first = model.buy(.small, in: { .unknown })
        await arrivals.next()
        #expect(model.attempt == .buying(.small))
        let second = model.buy(.large, in: { .unknown })
        await second?.value
        #expect(second == nil)
        #expect(selling.bought.withLock { $0 } == [.small])
        #expect(model.attempt == .buying(.small))

        selling.finishPurchase(with: .success(.completed))
        await first?.value
        #expect(model.attempt == .thanked)
    }

    @Test("a second tap while a purchase runs reads no window and starts no watch, and the running purchase sees its window close")
    func secondTapKeepsTheWatch() async {
        let selling = GatedTips()
        let model = makeModel(selling, clock: ManualClock())
        var arrivals = selling.arrivals.makeAsyncIterator()
        let loading = Task { await model.load() }
        await arrivals.next()
        selling.finish(request: 0, with: .success(all))
        await loading.value
        let tapped = WindowMark(name: "tapped")
        var reads = 0

        let first = model.buy(.small, in: {
            reads += 1
            return TipWindow(weak: tapped)
        })
        await arrivals.next()
        let second = model.buy(.large, in: {
            reads += 1
            return TipWindow(weak: tapped)
        })
        selling.windowCloses()
        selling.finishPurchase(with: .success(.cancelled))
        await first?.value

        #expect(second == nil, "a tap while a purchase runs starts nothing")
        #expect(reads == 1, "the refused tap reads no window")
        #expect(selling.watches.withLock { $0 } == 1, "the refused tap starts no watch")
        // The test keeps neither the watch nor the window handed over: only the purchase does, as no view does in the app.
        // The purchase goes on after its wait, as the adapter does once the product has loaded.
        #expect(selling.windowClosed.withLock { $0 } == [true], "the running purchase sees that its window closed")
        withExtendedLifetime(tapped) {}
    }

    @Test("an offers read that ends after a purchase found the device may not pay does not bring the offers back")
    func olderReadAfterPurchase() async {
        let selling = GatedTips()
        let model = makeModel(selling, clock: ManualClock())
        var arrivals = selling.arrivals.makeAsyncIterator()
        let loading = Task { await model.load() }
        await arrivals.next()
        selling.finish(request: 0, with: .success(all))
        await loading.value

        let reading = Task { await model.load() }
        await arrivals.next()
        let buying = model.buy(.small, in: { .unknown })
        await arrivals.next()
        selling.finishPurchase(with: .failure(.notAllowed))
        await buying?.value
        selling.finish(request: 1, with: .success(all))
        await reading.value

        #expect(model.state == .unavailable(.notAllowed))
    }

    @Test("an offers read started before a purchase that ends after it, empty or failed, leaves the offers and the purchase's notice")
    func olderReadEndsAfterEachOutcome() async {
        let outcomes: [(Result<TipPurchase, TipFailure>, TipAttempt)] = [
            (.success(.completed), .thanked), (.success(.pending), .pending), (.success(.cancelled), .idle),
            (.failure(.failed), .failed), (.failure(.unreachable), .unreachable),
        ]
        let lateReads: [Result<[TipOffer], TipFailure>] = [.success([]), .failure(.failed), .failure(.unreachable)]
        for (purchased, shown) in outcomes {
            for late in lateReads {
                let selling = GatedTips()
                let model = makeModel(selling, clock: ManualClock())
                var arrivals = selling.arrivals.makeAsyncIterator()
                let loading = Task { await model.load() }
                await arrivals.next()
                selling.finish(request: 0, with: .success(all))
                await loading.value

                let reading = Task { await model.load() }
                await arrivals.next()
                let buying = model.buy(.small, in: { .unknown })
                await arrivals.next()
                selling.finishPurchase(with: purchased)
                await buying?.value
                selling.finish(request: 1, with: late)
                await reading.value

                #expect(model.state == .offers(rows), "purchase \(purchased), late read \(late)")
                #expect(model.attempt == shown, "purchase \(purchased), late read \(late)")
            }
        }
    }

    @Test("the thank-you and the other notices of a purchase are gone when the screen opens again")
    func noticesLeaveWithTheScreen() async {
        let answers: [Result<TipPurchase, TipFailure>] = [
            .success(.completed), .success(.pending), .failure(.failed), .failure(.unreachable),
        ]
        for purchased in answers {
            let model = makeModel(StubTips(canPay: true, result: .success(all), purchased: purchased), clock: ManualClock())
            await model.load()
            await model.buy(.small, in: { .unknown })?.value

            await model.load()

            #expect(model.attempt == .idle)
            #expect(model.state == .offers(rows))
        }
    }

    @Test("a purchase still running when the screen reads the offers again keeps its row busy")
    func readWhileBuying() async {
        let selling = GatedTips()
        let model = makeModel(selling, clock: ManualClock())
        var arrivals = selling.arrivals.makeAsyncIterator()
        let loading = Task { await model.load() }
        await arrivals.next()
        selling.finish(request: 0, with: .success(all))
        await loading.value
        let buying = model.buy(.medium, in: { .unknown })
        await arrivals.next()

        let reading = Task { await model.load() }
        await arrivals.next()
        selling.finish(request: 1, with: .success(all))
        await reading.value

        #expect(model.attempt == .buying(.medium))
        selling.finishPurchase(with: .success(.cancelled))
        await buying?.value
    }
}

/// Tips whose every offers call, and the first purchase, wait until the test finishes them, so the test decides the order
/// they end in. `arrivals` yields once per call that waits, when it is waiting.
final class GatedTips: TipSelling {
    let canPay = true
    let arrivals: AsyncStream<Void>
    private let arrived: AsyncStream<Void>.Continuation
    private let pending = Mutex<[CheckedContinuation<Result<[TipOffer], TipFailure>, Never>]>([])
    private let purchases = Mutex<[CheckedContinuation<Result<TipPurchase, TipFailure>, Never>]>([])
    let bought = Mutex<[TipSize]>([])
    /// For each purchase, whether its window was seen closing when the purchase went on: after the wait for the first, at
    /// once for a later one.
    let windowClosed = Mutex<[Bool]>([])
    /// The number of windows watched: one for each tap that started a purchase.
    let watches = Mutex(0)
    private let heard = Mutex<[WeakWatch]>([])

    init() {
        (arrivals, arrived) = AsyncStream.makeStream()
    }

    /// Watches the tapped window as the adapter does on a Mac: the record of its closing keeps the watch, the watch points
    /// back at the record, and only the watches still alive hear the window close (`windowCloses()`).
    @MainActor
    func watched(_ window: TipWindow) -> TipWindow {
        watches.withLock { $0 += 1 }
        guard let mark = window.current() as? WindowMark else { return window }
        let watch = WindowWatch()
        let record = TipWindowClosure(keeping: watch)
        watch.record = record
        heard.withLock { $0.append(WeakWatch(watch)) }
        return TipWindow(weak: mark, closure: record)
    }

    /// The watched windows close: each watch still alive marks its record, as a closing reaches only the observers that
    /// are still there.
    @MainActor
    func windowCloses() {
        for heard in heard.withLock({ $0 }) { heard.watch?.record?.markClosed() }
    }

    func offers() async throws(TipFailure) -> [TipOffer] {
        let result = await withCheckedContinuation { continuation in
            pending.withLock { $0.append(continuation) }
            arrived.yield()
        }
        return try result.get()
    }

    /// The first purchase waits until the test finishes it; a later one completes at once, so a purchase that should not
    /// have started shows in `bought` without holding the test.
    func purchase(_ size: TipSize, in window: TipWindow) async throws(TipFailure) -> TipPurchase {
        guard bought.withLock({ sizes in
            sizes.append(size)
            return sizes.count == 1
        }) else {
            windowClosed.withLock { $0.append(window.hasClosed) }
            return .completed
        }
        let result = await withCheckedContinuation { continuation in
            purchases.withLock { $0.append(continuation) }
            arrived.yield()
        }
        windowClosed.withLock { $0.append(window.hasClosed) }
        return try result.get()
    }

    /// Ends the offers call that came `request`th (from 0) with `result`.
    func finish(request: Int, with result: Result<[TipOffer], TipFailure>) {
        pending.withLock { $0[request] }.resume(returning: result)
    }

    /// Ends the first purchase with `result`.
    func finishPurchase(with result: Result<TipPurchase, TipFailure>) {
        purchases.withLock { $0[0] }.resume(returning: result)
    }
}

/// Tips with fixed answers, which the test may change, a count of the times the offers were asked for and the sizes
/// bought.
final class StubTips: TipSelling {
    let canPay: Bool
    let result: Mutex<Result<[TipOffer], TipFailure>>
    let purchased: Mutex<Result<TipPurchase, TipFailure>>
    let asked = Mutex(0)
    let bought = Mutex<[TipSize]>([])
    /// The windows the purchases were asked for, in order.
    let windows = Mutex<[TipWindow]>([])

    init(
        canPay: Bool, result: Result<[TipOffer], TipFailure>,
        purchased: Result<TipPurchase, TipFailure> = .success(.completed)
    ) {
        self.canPay = canPay
        self.result = Mutex(result)
        self.purchased = Mutex(purchased)
    }

    func offers() async throws(TipFailure) -> [TipOffer] {
        asked.withLock { $0 += 1 }
        return try result.withLock { $0 }.get()
    }

    /// Nothing to watch: the window comes back as it is.
    @MainActor
    func watched(_ window: TipWindow) -> TipWindow { window }

    func purchase(_ size: TipSize, in window: TipWindow) async throws(TipFailure) -> TipPurchase {
        bought.withLock { $0.append(size) }
        windows.withLock { $0.append(window) }
        return try purchased.withLock { $0 }.get()
    }
}

/// A watch of a window's closing, as the adapter keeps one on a Mac: the record keeps it, and it points back at the record.
@MainActor
final class WindowWatch {
    weak var record: TipWindowClosure?
}

/// What hears a window close keeps of a watch: nothing that keeps it alive, as the notification center keeps nothing of
/// an observer added with a selector.
final class WeakWatch: Sendable {
    weak let watch: WindowWatch?

    init(_ watch: WindowWatch) {
        self.watch = watch
    }
}

/// A stand-in for the scene of a window: the model only passes it on.
final class WindowMark: Sendable {
    let name: String

    init(name: String) {
        self.name = name
    }
}

/// Polls until `condition` holds, yielding between looks: the tasks the model starts need a turn to begin.
@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<100_000 where !condition() { await Task.yield() }
    if !condition() { Issue.record("the condition was never met") }
}

/// Tips whose offers call never answers by itself: it ends only when its task is cancelled, which it counts, or never when
/// asked a first time before `answer` is set.
final class HangingTips: TipSelling {
    let canPay = true
    let asked = Mutex(0)
    let cancelled = Mutex(0)
    /// What the next asks get: nil makes a call wait for ever, until its task is cancelled.
    let answer = Mutex<Result<[TipOffer], TipFailure>?>(nil)

    @MainActor
    func watched(_ window: TipWindow) -> TipWindow { window }

    func offers() async throws(TipFailure) -> [TipOffer] {
        asked.withLock { $0 += 1 }
        if let answer = answer.withLock({ $0 }) { return try answer.get() }
        let waiting = AsyncStream<Void> { _ in }
        for await _ in waiting {}
        cancelled.withLock { $0 += 1 }
        throw .failed
    }

    func purchase(_ size: TipSize, in window: TipWindow) async throws(TipFailure) -> TipPurchase { .cancelled }
}

/// Holds the main actor for a moment, so that tasks on other threads run while no task of the main actor can.
private func blockBriefly() {
    Thread.sleep(forTimeInterval: 0.05)
}
