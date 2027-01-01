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
        let asked = (0..<20).map { _ in CoachFake.session(over: nil) }
        await coach.keepGate.close()
        asked.forEach(keeper.keep)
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
        let session = CoachFake.session(over: nil)
        let keptBefore = Mutex(0)
        keeper.keep(session)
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
        keeper.keep(CoachFake.session(over: nil))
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
        keeper.keep(CoachFake.session(over: nil))
        await keeper.settled()
        #expect(keeper.isNotKept)
        coach.keepError.withLock { $0 = nil }
        keeper.keep(CoachFake.session(over: nil))
        await keeper.settled()
        #expect(!keeper.isNotKept)
    }
}
