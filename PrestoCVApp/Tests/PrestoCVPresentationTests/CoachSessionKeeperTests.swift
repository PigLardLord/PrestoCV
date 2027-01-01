import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCoach

@MainActor
@Suite("The keeping of the coach's session")
struct CoachSessionKeeperTests {
    /// Waits until a write is held at the gate.
    private static func oneHeld(at gate: Gate) async {
        while await gate.waiting == 0, !Task.isCancelled { await Task.yield() }
    }

    /// Each write is let go on at the gate, the newest first: writes that did not wait for one another would end in
    /// another order than they were asked for.
    @Test("each write waits for the one before: the last session asked for is the one kept", .timeLimit(.minutes(1)))
    func inOrder() async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        let asked = (0..<20).map { Self.typed("\($0)") }
        await coach.keepGate.close()
        asked.forEach(keeper.update)
        for _ in asked {
            await Self.oneHeld(at: coach.keepGate)
            await coach.keepGate.releaseNewest()
        }
        await coach.keepGate.open()
        await keeper.settled()
        #expect(coach.saved.withLock { $0.map(\.seed) } == asked.map(\.seed))
    }

    @Test("a CV that may be stored is told after the sessions asked for before, with the words of its options")
    func cvStored() async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        let session = Self.typed("Marta")
        let keptBefore = Mutex(0)
        keeper.update(to: session)
        keeper.cvStored(session.seed) { choice, language in
            keptBefore.withLock { $0 = coach.saved.withLock { $0.count } }
            return "\(language.tag) \(choice == .quality("precision"))"
        }
        await keeper.settled()
        #expect(coach.stored.withLock { $0 } == [session.seed])
        #expect(keptBefore.withLock { $0 } == 1)
        #expect(coach.qualityWhenStored.withLock { $0 } == "en true")
    }

    @Test("a session with nothing to go on from is not kept, and one is removed only when this chat had kept it")
    func nothingToKeep() async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        let before = CoachFake.session(over: nil)
        coach.kept.withLock { $0 = before }
        keeper.update(to: CoachFake.session(over: nil))
        await keeper.settled()
        #expect(coach.kept.withLock { $0?.seed } == before.seed, "One it does not know, as an unreadable one")
        keeper.update(to: Self.typed("Marta"))
        keeper.update(to: CoachFake.session(over: nil))
        await keeper.settled()
        #expect(coach.kept.withLock { $0 } == nil)
    }

    @Test("a session that cannot be kept is said, until one is kept")
    func notKept() async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        #expect(!keeper.isNotKept)
        coach.keepError.withLock { $0 = .writeFailed }
        keeper.update(to: Self.typed("Marta"))
        await keeper.settled()
        #expect(keeper.isNotKept)
        coach.keepError.withLock { $0 = nil }
        keeper.update(to: Self.typed("Marta"))
        await keeper.settled()
        #expect(!keeper.isNotKept)
    }

    // MARK: The texts not sent (#1042)

    private static func typed(_ text: String?) -> PendingCoachSession {
        var session = CoachFake.session(over: nil)
        if let text { session.unsent = [.name: Unsent(field: UnsentText(text: text, leftIn: nil))] }
        return session
    }

    @Test("a text whose write failed is written the next time it is asked for, and only once")
    func triedAgain() async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        let session = Self.typed("Marta")
        coach.keepError.withLock { $0 = .writeFailed }
        keeper.keepTexts(of: session)
        await keeper.settled()
        #expect(keeper.isNotKept)
        coach.keepError.withLock { $0 = nil }
        for _ in 0..<2 {
            keeper.keepTexts(of: session)
            await keeper.settled()
        }
        #expect(coach.saved.withLock { $0.map(\.unsent) } == [session.unsent])
        #expect(!keeper.isNotKept)
    }

    @Test("a text asked for again while it is being written is written again only when that write fails",
          .timeLimit(.minutes(1)), arguments: [true, false])
    func askedWhileWriting(fails: Bool) async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        let session = Self.typed("Marta")
        await coach.keepGate.close()
        if fails { coach.keepError.withLock { $0 = .writeFailed } }
        keeper.keepTexts(of: session)
        keeper.keepTexts(of: session)
        await Self.oneHeld(at: coach.keepGate)
        await coach.keepGate.releaseNewest()
        if fails {
            await waitUntil("the failure") { keeper.isNotKept }
            coach.keepError.withLock { $0 = nil }
        }
        await coach.keepGate.open()
        await keeper.settled()
        #expect(coach.saved.withLock { $0.map(\.unsent) } == [session.unsent])
    }

    @Test("a session that could not be removed is removed the next time")
    func removedAgain() async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        keeper.keepTexts(of: Self.typed("Marta"))
        coach.discardError.withLock { $0 = .writeFailed }
        keeper.keepTexts(of: Self.typed(nil))
        await keeper.settled()
        #expect(coach.kept.withLock { $0 } != nil)
        coach.discardError.withLock { $0 = nil }
        keeper.keepTexts(of: Self.typed(nil))
        await keeper.settled()
        #expect(coach.kept.withLock { $0 } == nil)
    }

    @Test("with nothing left to keep, a write that failed is no longer said")
    func nothingLeft() async {
        let coach = CoachFake()
        let keeper = CoachSessionKeeper(coach: coach, clock: coach.clock, pause: .seconds(1))
        coach.keepError.withLock { $0 = .writeFailed }
        keeper.keepTexts(of: Self.typed("Marta"))
        await keeper.settled()
        keeper.update(to: Self.typed(nil))
        await keeper.settled()
        #expect(!keeper.isNotKept)
    }
}
