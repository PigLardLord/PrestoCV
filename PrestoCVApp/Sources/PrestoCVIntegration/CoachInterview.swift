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
    private let records: any CoachRecordStore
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
        sessions: any CoachSessionStore, records: any CoachRecordStore, repository: any CVRepository,
        ids: any IDGenerator, clock: any TimeSource, market: Market, offered: @escaping @Sendable () async -> Bool
    ) {
        self.sessions = sessions
        self.records = records
        self.repository = repository
        self.ids = ids
        self.clock = clock
        self.market = market
        self.offered = offered
    }

    @concurrent public func isOffered() async -> Bool { await offered() }

    @concurrent public func begin() async throws(CoachSessionFailure) -> PendingCoachSession {
        guard let kept = try await sessions.load(thisYear: thisYear) else { return startAgain() }
        if await isStored(kept.seed) {
            await finish(kept)
        } else {
            guard await givesNothing(kept) else { return kept }
            await drop()
        }
        return startAgain()
    }

    /// A new session with no trade: what `begin()` gives when it goes on with none.
    public func startAgain() -> PendingCoachSession { begin(from: .noTrade(searchedFor: "")) }

    public func begin(from start: CoachStart) -> PendingCoachSession {
        let now = clock.now()
        return PendingCoachSession(
            market: market, seed: ids.next(), form: nil,
            session: CoachSession(script: Self.script(from: start, in: market)), started: now, changed: now)
    }

    public func changing(_ pending: PendingCoachSession, to start: CoachStart) -> PendingCoachSession {
        let session = pending.session.changed(to: Self.script(from: start, in: pending.market), thisYear: thisYear)
        return PendingCoachSession(
            market: pending.market, seed: pending.seed, form: nil, session: session, started: pending.started,
            changed: clock.now())
    }

    private static func script(from start: CoachStart, in market: Market) -> Script {
        switch start {
        case .trade(let trade): Script(trade: trade, language: market.languageTag)
        case .noTrade(let words): .withoutForm(searchedFor: words)
        }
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
        let kept: PendingCoachSession?
        do {
            kept = try await sessions.load(thisYear: thisYear)
        } catch {
            return   // what cannot be read is left as it is; the next chat says so
        }
        if let kept, kept.seed == id { await finish(kept) }
    }

    /// Ends the session of a CV in the store: its record is written first, so closing the app in between loses neither.
    @concurrent private func finish(_ kept: PendingCoachSession) async {
        await writeRecord(of: kept)
        await drop()
    }

    @concurrent public func isLeftHalfway() async throws(CoachSessionFailure) -> Bool {
        guard let kept = try await sessions.load(thisYear: thisYear) else { return false }
        if await isStored(kept.seed) { return false }
        return await !givesNothing(kept)
    }

    @concurrent public func discard() async throws(CoachSessionFailure) { try await sessions.remove() }

    /// A record already there is newer than the session. Without one the CV is whole all the same, and its page asks:
    /// the store logged the failure. A CV deleted while its record was written takes the record with it.
    @concurrent private func writeRecord(of kept: PendingCoachSession) async {
        guard let record = CoachRecord(kept), await records.record(of: kept.seed) == nil else { return }
        do {
            try await records.save(record)
        } catch {
            return
        }
        do throws(RepositoryError) {
            _ = try await repository.load(kept.seed)
        } catch .notFound {
            do { try await records.removeRecord(of: kept.seed) } catch { return }
        } catch {
            return   // the CV may be there: the launch looks again
        }
    }

    /// Whether every question was settled and the answers give a CV nothing.
    @concurrent private func givesNothing(_ kept: PendingCoachSession) async -> Bool {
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

extension CoachRecord {
    /// The record of the CV a finished session made, nil for a session with no trade of the phrase bank.
    init?(_ kept: PendingCoachSession) {
        guard kept.form == nil, let trade = kept.session.script.trade,
              case .finished(let result) = kept.session.state else { return nil }
        var qualifications: [String: Bool] = [:]
        for turn in kept.session.history {
            guard case .flag(let token) = turn.question.id, case .answered(let answer) = turn.outcome else { continue }
            qualifications[token] = answer == .yes
        }
        self.init(
            cv: kept.seed, market: kept.market, trade: trade.trade, gender: result.answers.gender,
            years: result.answers.slots[GenericSlot.years.rawValue].flatMap { Int($0) }, qualifications: qualifications)
    }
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
