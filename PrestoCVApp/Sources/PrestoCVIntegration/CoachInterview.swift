import Foundation
import PrestoCVApplication
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The interview behind the coach's chat (#719): it starts or resumes the session, keeps it, and makes its CV. It asks
/// the questions of the trade the person picked in the phrase bank, or those with no trade ("Il mio mestiere non c'è"),
/// where they write their trade in their own words (ADR 0047).
public struct CoachInterview: CoachInterviewing {
    private let sessions: any CoachSessionStore
    private let repository: any CVRepository
    private let ids: any IDGenerator
    private let clock: any TimeSource
    private let market: Market
    private let offered: @Sendable () async -> Bool

    /// - Parameters:
    ///   - market: The market a new session is kept under. Its language is offered first among the languages
    ///     of a person who picked a trade.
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

    /// A new session with no trade: what `begin()` gives when it goes on with none.
    public func startAgain() -> PendingCoachSession { begin(from: .noTrade(searchedFor: "")) }

    public func begin(from start: CoachStart) -> PendingCoachSession {
        let script = switch start {
        case .trade(let trade): Script(trade: trade, language: market.languageTag)
        case .noTrade(let words): Script.withoutForm(searchedFor: words)
        }
        let now = clock.now()
        return PendingCoachSession(
            market: market, seed: ids.next(), form: nil, session: CoachSession(script: script),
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
