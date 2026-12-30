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
    private let languages: [String]
    private let region: String?
    private let bank: (any PhraseBankRefreshing)?
    private let offered: @Sendable () async -> Bool

    /// - Parameters:
    ///   - languages: The tags of the languages the app supports, offered among those the person speaks after the
    ///     language of the CV.
    ///   - region: The country the person's device is set to, which says the market of a CV's language.
    ///   - bank: What brings the ready lines up to date; nil while the app ships no keys for its updates (ADR 0048).
    ///   - offered: Whether this build offers the coach. It may wait for the store's answer.
    public init(
        sessions: any CoachSessionStore, records: any CoachRecordStore, repository: any CVRepository,
        ids: any IDGenerator, clock: any TimeSource, languages: [String], region: String?,
        bank: (any PhraseBankRefreshing)?, offered: @escaping @Sendable () async -> Bool
    ) {
        self.sessions = sessions
        self.records = records
        self.repository = repository
        self.ids = ids
        self.clock = clock
        self.languages = languages
        self.region = region
        self.bank = bank
        self.offered = offered
    }

    @concurrent public func isOffered() async -> Bool { await offered() }

    @concurrent public func begin(
        words: @Sendable (Choice, DocumentLanguage) -> String?
    ) async throws(CoachSessionFailure) -> PendingCoachSession? {
        guard let kept = try await sessions.load(thisYear: thisYear) else { return nil }
        if await isStored(kept.seed) {
            await finish(kept, words: words)
        } else {
            guard await givesNothing(kept) else { return kept }
            await drop()
        }
        return nil
    }

    public func begin(
        from start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession {
        let now = clock.now()
        return PendingCoachSession(
            language: language, questions: questions, leftIn: [:],
            market: .closest(language: language.tag, region: region),
            seed: ids.next(), form: nil,
            session: CoachSession(script: script(from: start, in: language)), started: now, changed: now)
    }

    public func changing(
        _ pending: PendingCoachSession, to start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession {
        pending.moved(
            to: script(from: start, in: language), language: language, questions: questions,
            market: .closest(language: language.tag, region: region), thisYear: thisYear, at: clock.now())
    }

    public func asking(_ pending: PendingCoachSession, in questions: DocumentLanguage) -> PendingCoachSession {
        pending.asked(in: questions, at: clock.now())
    }

    private func script(from start: CoachStart, in language: DocumentLanguage) -> Script {
        let languages = Script.languages(languages, first: language.tag)
        return switch start {
        case .trade(let trade): Script(trade: trade, languages: languages)
        case .noTrade(let words): .withoutForm(searchedFor: words, languages: languages)
        }
    }

    public func applying(
        _ event: CoachSession.Event, to pending: PendingCoachSession
    ) throws(SessionRefusal) -> PendingCoachSession {
        try pending.applying(event, thisYear: thisYear, at: clock.now())
    }

    @concurrent public func keep(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {
        try await sessions.save(pending)
    }

    @concurrent public func cv(
        from result: CoachResult, of pending: PendingCoachSession, words: @Sendable (Choice) -> String?
    ) async throws(CoachDraftFailure) -> CV {
        do {
            var cv = try CoachResultMapper().cv(
                from: result.worded(by: words), form: pending.form, seed: pending.seed)
            cv.setLanguage(pending.language)
            return cv
        } catch {
            throw CoachDraftFailure()
        }
    }

    @concurrent public func cvStored(
        _ id: CVID, words: @Sendable (Choice, DocumentLanguage) -> String?
    ) async {
        guard await isStored(id) else { return }
        let kept: PendingCoachSession?
        do {
            kept = try await sessions.load(thisYear: thisYear)
        } catch {
            return   // what cannot be read is left as it is; the next chat says so
        }
        if let kept, kept.seed == id { await finish(kept, words: words) }
    }

    /// Ends the session of a CV in the store: its record is written first, so closing the app in between loses neither.
    @concurrent private func finish(
        _ kept: PendingCoachSession, words: @Sendable (Choice, DocumentLanguage) -> String?
    ) async {
        if let record = CoachRecord(kept, words: { words($0, kept.language) }) { await write(record) }
        await drop()
    }

    @concurrent public func isLeftHalfway() async throws(CoachSessionFailure) -> Bool {
        guard let kept = try await sessions.load(thisYear: thisYear) else { return false }
        if await isStored(kept.seed) { return false }
        return await !givesNothing(kept)
    }

    @concurrent public func discard() async throws(CoachSessionFailure) { try await sessions.remove() }

    /// The market of the CV being written comes first: a refresh cut short has then begun with it.
    @concurrent public func refreshLines(for language: DocumentLanguage, market: Market?) async -> Bool {
        guard let bank else { return false }
        var markets: [Market] = []
        if let current = market ?? .closest(language: language.tag, region: region) { markets.append(current) }
        for cv in await records.recorded() {
            guard let record = await records.record(of: cv), record.trade != nil, let made = record.market,
                  !markets.contains(made) else { continue }
            markets.append(made)
        }
        guard !markets.isEmpty, !Task.isCancelled else { return false }
        await bank.refresh(markets)
        return true
    }

    /// A record already there is newer than the session. Without one the CV is whole all the same, and its page asks:
    /// the store logged the failure. A CV deleted while its record was written takes the record with it.
    @concurrent private func write(_ record: CoachRecord) async {
        guard await records.record(of: record.cv) == nil else { return }
        do {
            try await records.save(record)
        } catch {
            return
        }
        do throws(RepositoryError) {
            _ = try await repository.load(record.cv)
        } catch .notFound {
            do { try await records.removeRecord(of: record.cv) } catch { return }
        } catch {
            return   // the CV may be there: the launch looks again
        }
    }

    /// Whether every question was settled and the answers give a CV nothing.
    @concurrent private func givesNothing(_ kept: PendingCoachSession) async -> Bool {
        guard case .finished(let result) = kept.session.state else { return false }
        do {
            return try await cv(from: result, of: kept, words: { _ in nil }).saveCheck() == .notEnoughContent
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
    /// The record of the CV a finished session made, nil for a session over a trade's form. `words` gives the words of
    /// an option in the CV's language.
    init?(_ kept: PendingCoachSession, words: (Choice) -> String?) {
        guard kept.form == nil, case .finished(let shown) = kept.session.state else { return nil }
        let result = shown.worded(by: words)
        var qualifications: [String: Bool] = [:]
        for turn in kept.session.history {
            guard case .flag(let token) = turn.question.id, case .answered(let answer) = turn.outcome else { continue }
            qualifications[token] = answer == .yes
        }
        self.init(
            cv: kept.seed, market: kept.market, trade: kept.market.flatMap { _ in kept.session.script.trade?.trade },
            gender: result.answers.gender,
            years: result.answers.slots[GenericSlot.years.rawValue].flatMap { Int($0) }, qualifications: qualifications,
            profile: ProfileRecord(result))
    }
}

extension Market {
    /// The market whose ready lines a CV in `language` (a tag such as "it" or "pt-BR") is offered, for a person in
    /// `region` (a country code such as "IT"): the person's own country when it speaks the language, or else the
    /// country the tag names, or the first that speaks it. Nil when none does: the coach goes on with no ready lines
    /// (#968).
    public static func closest(language: String, region: String?) -> Market? {
        let spoken = language.prefix { $0 != "-" }
        return Market(rawValue: "\(spoken)-\(region ?? "")")
            ?? Market(rawValue: language) ?? allCases.first { $0.languageTag == spoken }
    }
}
