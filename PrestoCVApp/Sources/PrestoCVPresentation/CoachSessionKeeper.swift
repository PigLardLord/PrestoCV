import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts
internal import TradeCVs
internal import TradeCoach

/// Keeps the coach's session while the chat goes on: one write at a time, each after the one asked for before it, so
/// that the last answer is the one kept. The chat never waits for it. An answer is kept at once; what is typed and not
/// sent, a pause after the last key, or at once when the chat closes or the app leaves the front (#1042). What is kept
/// is known only once its write succeeded, and compared when the writes before have ended: a text whose write failed,
/// or a session that could not be removed, is tried again the next time.
@MainActor
@Observable
final class CoachSessionKeeper {
    /// Whether the last session could not be kept: closing the chat would lose the answers given since.
    private(set) var isNotKept = false

    @ObservationIgnored private let coach: any CoachInterviewing
    /// Fixes the end of a pause now, and gives the wait for it.
    @ObservationIgnored private let pauseFromNow: () -> () async throws -> Void
    /// The writes asked for, each after the one before.
    @ObservationIgnored private var writes: Task<Void, Never>?
    /// Waits for the person to stop typing.
    @ObservationIgnored private var typing: Task<Void, Never>?
    /// The texts not sent of the session kept last, or taken up again; nil when none is kept.
    @ObservationIgnored private var unsentKept: [QuestionID: Unsent]?
    @ObservationIgnored private var hasEnded = false

    init(coach: any CoachInterviewing, clock: any Clock<Duration>, pause: Duration) {
        self.coach = coach
        pauseFromNow = Self.pause(pause, on: clock)
    }

    private static func pause<C: Clock<Duration>>(_ pause: Duration, on clock: C) -> () -> () async throws -> Void {
        {
            let deadline = clock.now.advanced(by: pause)
            return { try await clock.sleep(until: deadline, tolerance: nil) }
        }
    }

    /// The chat goes on with a session that is kept already.
    func takenUp(_ session: PendingCoachSession) { unsentKept = session.unsent }

    /// Keeps what the chat holds now, in place of the session before. One with no question settled and no text not sent
    /// has nothing to go on from: none is kept then.
    func update(to session: PendingCoachSession) {
        typing?.cancel()
        write { await self.store(session) }
    }

    /// Keeps `session` when its texts not sent are others than those kept.
    func keepTexts(of session: PendingCoachSession) {
        typing?.cancel()
        write { if session.unsent != self.unsentKept ?? [:] { await self.store(session) } }
    }

    /// The field changed: its text is kept once the person pauses. `session` is what the chat holds then, nil when
    /// there is none to keep.
    func textChanged(_ session: @escaping @MainActor () -> PendingCoachSession?) {
        guard !hasEnded else { return }
        typing?.cancel()
        let waitForThePause = pauseFromNow()
        typing = Task { [weak self] in
            do {
                try await waitForThePause()
            } catch {
                return   // a newer key, a write or the end of the chat
            }
            if let session = session() { self?.keepTexts(of: session) }
        }
    }

    /// The chat closed: no text typed is waited for any more.
    func end() {
        hasEnded = true
        typing?.cancel()
    }

    /// The CV made of the session `id` may be stored: the session is then kept no longer. `words` are those of an
    /// option in a language.
    func cvStored(_ id: CVID, words: @escaping @Sendable (Choice, DocumentLanguage) -> String?) {
        write { [coach] in await coach.cvStored(id, words: words) }
    }

    /// Waits until every write asked for so far has ended, kept or not.
    func settled() async { await writes?.value }

    private func store(_ session: PendingCoachSession) async {
        guard !session.session.history.isEmpty || !session.unsent.isEmpty else { return await keepNone() }
        do {
            try await coach.keep(session)
            unsentKept = session.unsent
            isNotKept = false
        } catch {
            isNotKept = true
        }
    }

    private func keepNone() async {
        isNotKept = false   // there is nothing to lose
        guard unsentKept != nil else { return }
        do {
            try await coach.discard()
            unsentKept = nil
        } catch {
            return   // the store logs it, and the notice of the questions left halfway offers to delete it
        }
    }

    private func write(_ work: @escaping @MainActor () async -> Void) {
        let before = writes
        writes = Task {
            await before?.value
            await work()
        }
    }
}
