import Foundation
import PrestoCVApplication
import PrestoCVCoreTestSupport
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// The interview behind the chat (#719): which session it goes on with, and when the one kept has done its work.
@Suite("The coach's interview")
struct CoachInterviewTests {
    /// The session kept, in memory.
    private final class Sessions: CoachSessionStore {
        let kept = Mutex<PendingCoachSession?>(nil)
        let error = Mutex<CoachSessionFailure?>(nil)
        let removeError = Mutex<CoachSessionFailure?>(nil)

        func load(thisYear: Int) async throws(CoachSessionFailure) -> PendingCoachSession? {
            if let error = error.withLock({ $0 }) { throw error }
            return kept.withLock { $0 }
        }
        func save(_ pending: PendingCoachSession) async throws(CoachSessionFailure) { kept.withLock { $0 = pending } }
        func remove() async throws(CoachSessionFailure) {
            if let error = removeError.withLock({ $0 }) { throw error }
            kept.withLock { $0 = nil }
        }
    }

    private let sessions = Sessions()
    private let records = CoachRecordsInMemory()
    private let repository = InMemoryCVRepository()
    private let interview: CoachInterview

    init() {
        interview = CoachInterview(
            sessions: sessions, records: records, repository: repository, ids: SequentialIDGenerator(),
            clock: FixedTimeSource(Date(timeIntervalSince1970: 1_797_000_000)), market: .italy) { true }
    }

    /// A session with every question settled, answering the name alone when there is one.
    private func finished(name: String?) throws -> PendingCoachSession {
        var pending = interview.startAgain()
        if let name { pending = try interview.applying(.answer(.text(name)), to: pending) }
        while case .asking = pending.session.state { pending = try interview.applying(.skip, to: pending) }
        return pending
    }

    private func cv(of pending: PendingCoachSession) async throws -> CV {
        guard case .finished(let result) = pending.session.state else {
            throw CoachDraftFailure()
        }
        return try await interview.cv(from: result, of: pending)
    }

    @Test("with none kept it starts a new session, each with an id of its own")
    func starts() async throws {
        let first = try await interview.begin()
        #expect(first.session.history.isEmpty)
        #expect(first.form == nil)
        #expect(first.market == .italy)
        #expect(interview.startAgain().seed != first.seed)
        #expect(await interview.isOffered())
    }

    @Test("a trade picked, and words that found none, each start a session of their own over their questions")
    func startsFrom() throws {
        let nurse = TradeEntry(
            trade: "nurse", names: TradeNames(shown: "Infermiere/a", aliases: []), needs: ["nursing-degree"])
        let picked = interview.begin(from: .trade(nurse))
        #expect(picked.session.script.trade == nurse)
        #expect(picked.form == nil && picked.market == .italy)

        let own = interview.begin(from: .noTrade(searchedFor: "Pizzaiolo"))
        #expect(own.session.script.trade == nil)
        #expect(own.seed != picked.seed)
        let named = try interview.applying(.answer(.text("Marta Galli")), to: own)
        guard case .asking(let role, _, _) = named.session.state else { Issue.record("no question"); return }
        #expect(named.session.prefill(for: role.id) == .text("Pizzaiolo"))
    }

    @Test("a session moved to another trade stays the same one, with the answers that still apply")
    func changesTheTrade() throws {
        let nurse = TradeEntry(trade: "nurse", names: TradeNames(shown: "Infermiere/a", aliases: []))
        let cook = TradeEntry(trade: "cook", names: TradeNames(shown: "Cuoco/a", aliases: []))
        var pending = try interview.applying(
            .answer(.text("Marta Galli")), to: interview.begin(from: .trade(nurse)))
        pending = try interview.applying(.answer(.choice(.roleName(.shown))), to: pending)

        let changed = interview.changing(pending, to: .trade(cook))

        #expect(changed.session.script.trade == cook)
        #expect(changed.session.history.map(\.question.id) == [.name])
        #expect(changed.seed == pending.seed && changed.started == pending.started && changed.market == .italy)
    }

    @Test("a session left halfway goes on where it was")
    func resumes() async throws {
        let half = try interview.applying(.answer(.text("Marta Galli")), to: interview.startAgain())
        try await interview.keep(half)
        #expect(try await interview.begin() == half)
    }

    @Test("a year after this one is refused, as the clock tells the year")
    func year() throws {
        var pending = interview.startAgain()
        while case .asking(let question, _, _) = pending.session.state, question.kind != .year {
            pending = try interview.applying(.skip, to: pending)
        }
        #expect(throws: SessionRefusal.self) { try interview.applying(.answer(.text("2030")), to: pending) }
        #expect(throws: Never.self) { try interview.applying(.answer(.text("2026")), to: pending) }
    }

    @Test("the session is kept until its CV is in the store, and another CV does not end it")
    func ends() async throws {
        let pending = try finished(name: "Marta Galli")
        try await interview.keep(pending)
        let cv = try await cv(of: pending)
        #expect(cv.id == pending.seed)
        #expect(cv.personal.fullName == "Marta Galli")

        await interview.cvStored(cv.id)
        #expect(try await interview.begin() == pending, "The CV is not stored yet")

        let other = try await repository.create(CV(id: CVID(UUID()), title: "Another"))
        await interview.cvStored(other.id)
        #expect(sessions.kept.withLock { $0 } == pending)

        _ = try await repository.create(cv)
        await interview.cvStored(cv.id)
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    @Test("a session whose CV is already stored is not resumed: a new one starts")
    func alreadyStored() async throws {
        let pending = try finished(name: "Marta Galli")
        try await interview.keep(pending)
        _ = try await repository.create(try await cv(of: pending))
        #expect(try await interview.begin().session.history.isEmpty)
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    /// A finished session over a trade of the bank: a woman with 6 years, no needed qualification, the close trade's one.
    private func nurse() throws -> PendingCoachSession {
        let trade = TradeEntry(
            trade: "nurse",
            names: TradeNames(
                shown: "Infermiere/a", gendered: GenderedName(masculine: "Infermiere", feminine: "Infermiera"), aliases: []),
            needs: ["opi-registration"], qualifications: ["bls-d"],
            close: CloseTrade(names: nil, qualifications: ["driving-licence"]))
        let blank = interview.startAgain()
        var pending = PendingCoachSession(
            market: .italy, seed: blank.seed, form: nil,
            session: CoachSession(script: Script(trade: trade, language: "it")), started: blank.started,
            changed: blank.changed)
        while case .asking(let question, _, _) = pending.session.state {
            let event: CoachSession.Event = switch question.id {
            case .name: .answer(.text("Marta Galli"))
            case .roleForm: .answer(.choice(.roleName(.feminine)))
            case .years: .answer(.text("6"))
            case .flag("opi-registration"): .answer(.no)
            case .flag("driving-licence"): .answer(.yes)
            default: .skip
            }
            pending = try interview.applying(event, to: pending)
        }
        return pending
    }

    private func record(of pending: PendingCoachSession) -> CoachRecord {
        CoachRecord(
            cv: pending.seed, market: .italy, trade: "nurse", gender: .feminine, years: 6,
            qualifications: ["opi-registration": false, "driving-licence": true])
    }

    @Test("a stored CV of a bank's trade has its record, with a skipped qualification left out, then the session goes")
    func recordOfTheCV() async throws {
        let pending = try nurse()
        try await interview.keep(pending)
        let cv = try await cv(of: pending)
        await interview.cvStored(cv.id)
        #expect(records.kept.withLock { $0.isEmpty }, "the CV is not in the store")

        _ = try await repository.create(cv)
        records.sessionWhenSaved.withLock { $0 = { [sessions] in sessions.kept.withLock { $0 != nil } } }
        await interview.cvStored(cv.id)
        #expect(records.kept.withLock { $0 } == [cv.id: record(of: pending)])
        #expect(records.wasKeptWhenSaved.withLock { $0 } == true, "the record is written before the session goes")
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    @Test("closed between the CV and its record, the app writes the record at the next chat, never over a newer one",
          arguments: [false, true])
    func recordAtTheNextChat(hasOne: Bool) async throws {
        let pending = try nurse()
        try await interview.keep(pending)
        _ = try await repository.create(try await cv(of: pending))
        var expected = record(of: pending)
        if hasOne {
            expected.qualifications["opi-registration"] = true
            try await records.save(expected)
        }
        #expect(try await interview.begin().session.history.isEmpty)
        #expect(records.kept.withLock { $0 } == [pending.seed: expected])
    }

    @Test("a record that cannot be written stops nothing: the session of the stored CV goes all the same")
    func recordNotWritten() async throws {
        let pending = try nurse()
        try await interview.keep(pending)
        _ = try await repository.create(try await cv(of: pending))
        records.fails.withLock { $0 = true }
        await interview.cvStored(pending.seed)
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    @Test("a CV deleted while its record is written leaves no record")
    func deletedMeanwhile() async throws {
        let pending = try nurse()
        try await interview.keep(pending)
        let cv = try await repository.create(try await cv(of: pending))
        records.afterSave.withLock { $0 = { [repository] in
            do { try await repository.delete(cv.id, revision: cv.revision) } catch { Issue.record(error) }
        } }
        await interview.cvStored(cv.id)
        #expect(records.kept.withLock { $0.isEmpty })
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    @Test("a CV with no trade of the bank has no record")
    func noTradeNoRecord() async throws {
        let pending = try finished(name: "Marta Galli")
        try await interview.keep(pending)
        _ = try await repository.create(try await cv(of: pending))
        await interview.cvStored(pending.seed)
        #expect(sessions.kept.withLock { $0 } == nil)
        #expect(records.kept.withLock { $0.isEmpty })
    }

    @Test("a session with every question skipped gives a CV nothing, so a new one starts")
    func nothingSaid() async throws {
        try await interview.keep(try finished(name: nil))
        #expect(try await interview.begin().session.history.isEmpty)
    }

    @Test("only a session with something left to give is left halfway, and asking removes none")
    func leftHalfway() async throws {
        #expect(try await !interview.isLeftHalfway(), "None is kept")

        let half = try interview.applying(.answer(.text("Marta Galli")), to: interview.startAgain())
        try await interview.keep(half)
        #expect(try await interview.isLeftHalfway())

        let done = try finished(name: "Marta Galli")
        try await interview.keep(done)
        #expect(try await interview.isLeftHalfway(), "Its CV is not in the store")
        _ = try await repository.create(try await cv(of: done))
        #expect(try await !interview.isLeftHalfway(), "Its CV is in the store")
        #expect(sessions.kept.withLock { $0 } == done)

        try await interview.keep(try finished(name: nil))
        #expect(try await !interview.isLeftHalfway(), "Every question was skipped")
    }

    @Test("the session the person throws away is removed, and one that stays is said so")
    func discards() async throws {
        let half = try interview.applying(.answer(.text("Marta Galli")), to: interview.startAgain())
        try await interview.keep(half)
        sessions.removeError.withLock { $0 = .writeFailed }
        await #expect(throws: CoachSessionFailure.writeFailed) { try await interview.discard() }
        #expect(sessions.kept.withLock { $0 } == half)

        sessions.removeError.withLock { $0 = nil }
        try await interview.discard()
        #expect(sessions.kept.withLock { $0 } == nil)
        #expect(try await interview.begin().session.history.isEmpty)
    }

    @Test("a session that cannot be read is said so, and left as it is")
    func unreadable() async {
        sessions.error.withLock { $0 = .unreadable }
        await #expect(throws: CoachSessionFailure.unreadable) { try await interview.begin() }
        await #expect(throws: CoachSessionFailure.unreadable) { try await interview.isLeftHalfway() }
        await interview.cvStored(CVID(UUID()))
    }

    @Test("a person outside the markets has the one that speaks their language, or the British one", arguments: [
        ("it", "IT", Market.italy), ("en", "IE", .ireland), ("pt-BR", "PT", .portugal), ("de", "AT", .germany),
        ("it", nil, .italy), ("en", "US", .unitedKingdom), ("pl", "PL", .unitedKingdom),
    ] as [(String, String?, Market)])
    func market(language: String, region: String?, market: Market) {
        #expect(Market.closest(language: language, region: region) == market)
    }
}
