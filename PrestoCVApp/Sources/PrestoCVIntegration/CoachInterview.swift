import Foundation
import PrestoCVApplication
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The interview behind the coach's chat (#719): it starts or resumes the session, keeps it, and makes its CV. It asks
/// the questions with no trade's form ("Il mio mestiere non c'è"): the person writes their trade and the CV in their own
/// words (ADR 0047).
public struct CoachInterview: CoachInterviewing {
    private let sessions: any CoachSessionStore
    private let repository: any CVRepository
    private let ids: any IDGenerator
    private let clock: any TimeSource
    private let market: Market
    private let offered: @Sendable () async -> Bool

    /// - Parameters:
    ///   - market: The market a new session is kept under. Without a form, no question depends on it.
    ///   - offered: Whether this build offers the coach. It may wait for the store's answer.
    public init(
        sessions: any CoachSessionStore, repository: any CVRepository, ids: any IDGenerator, clock: any TimeSource,
        market: Market, offered: @escaping @Sendable () async -> Bool
    ) {
        self.sessions = sessions
        self.repository = repository
        self.ids = ids
        self.clock = clock
        self.market = market
        self.offered = offered
    }

    @concurrent public func isOffered() async -> Bool { await offered() }

    @concurrent public func begin() async throws(CoachSessionFailure) -> PendingCoachSession {
        guard let kept = try await sessions.load(thisYear: thisYear) else { return startAgain() }
        guard await isDone(kept) else { return kept }
        await drop()
        return startAgain()
    }

    public func startAgain() -> PendingCoachSession {
        let now = clock.now()
        return PendingCoachSession(
            market: market, seed: ids.next(), form: nil, session: CoachSession(script: .withoutForm(searchedFor: "")),
            started: now, changed: now)
    }

    public func applying(
        _ event: CoachSession.Event, to pending: PendingCoachSession
    ) throws(SessionRefusal) -> PendingCoachSession {
        var next = pending
        try next.session.handle(event, thisYear: thisYear)
        next.changed = clock.now()
        return next
    }

    @concurrent public func keep(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {
        try await sessions.save(pending)
    }

    @concurrent public func cv(
        from result: CoachResult, of pending: PendingCoachSession
    ) async throws(CoachDraftFailure) -> CV {
        do {
            return try CoachResultMapper().cv(from: result, form: pending.form, seed: pending.seed)
        } catch {
            throw CoachDraftFailure()
        }
    }

    @concurrent public func cvStored(_ id: CVID) async {
        guard await isStored(id) else { return }
        do {
            guard try await sessions.load(thisYear: thisYear)?.seed == id else { return }
        } catch {
            return   // what cannot be read is left as it is; the next chat says so
        }
        await drop()
    }

    @concurrent public func isLeftHalfway() async throws(CoachSessionFailure) -> Bool {
        guard let kept = try await sessions.load(thisYear: thisYear) else { return false }
        return await !isDone(kept)
    }

    @concurrent public func discard() async throws(CoachSessionFailure) { try await sessions.remove() }

    /// Whether the session kept has nothing left to give: its CV is in the store, or every question was settled and the
    /// answers give a CV nothing.
    @concurrent private func isDone(_ kept: PendingCoachSession) async -> Bool {
        if await isStored(kept.seed) { return true }
        guard case .finished(let result) = kept.session.state else { return false }
        do {
            return try await cv(from: result, of: kept).saveCheck() == .notEnoughContent
        } catch {
            return false
        }
    }

    @concurrent private func isStored(_ id: CVID) async -> Bool {
        do {
            _ = try await repository.load(id)
            return true
        } catch {
            return false
        }
    }

    /// Removes the session kept. One that stays is found done again the next time, so nothing is told.
    @concurrent private func drop() async {
        do { try await sessions.remove() } catch { return }
    }

    /// The year of the CV's dates, in the calendar they are written in.
    private var thisYear: Int { Calendar(identifier: .gregorian).component(.year, from: clock.now()) }
}

extension Market {
    /// The market of a person who reads the app in `language` (a tag such as "it" or "pt-BR") in `region` (a country code
    /// such as "IT"). Outside the seven markets it is one that speaks the language, or the British one.
    public static func closest(language: String, region: String?) -> Market {
        let spoken = language.prefix { $0 != "-" }
        return Market(rawValue: "\(spoken)-\(region ?? "")")
            ?? allCases.first { $0.rawValue.prefix { $0 != "-" } == spoken } ?? .unitedKingdom
    }
}
