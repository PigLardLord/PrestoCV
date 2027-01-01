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
    private let bank = BankRefreshSpy()
    private let interview: CoachInterview

    init() {
        interview = CoachInterview(
            sessions: sessions, records: records, repository: repository, ids: SequentialIDGenerator(),
            clock: FixedTimeSource(Date(timeIntervalSince1970: 1_797_000_000)), languages: CoachForms.languages,
            region: "IT", bank: bank)
    }

    private static let italian = DocumentLanguage("it") ?? .english

    /// A new session of an Italian CV with no trade.
    private func startAgain() -> PendingCoachSession {
        interview.begin(from: .noTrade(searchedFor: ""), language: Self.italian, questions: Self.italian)
    }

    /// A session with every question settled, answering the name alone when there is one.
    private func finished(name: String?) throws -> PendingCoachSession {
        var pending = startAgain()
        if let name { pending = try interview.applying(.answer(.text(name)), to: pending) }
        while case .asking = pending.session.state { pending = try interview.applying(.skip, to: pending) }
        return pending
    }

    /// Every option in the words the chat showed.
    private static let noWords: @Sendable (Choice, DocumentLanguage) -> String? = { _, _ in nil }

    private func cv(of pending: PendingCoachSession) async throws -> CV {
        guard case .finished(let result) = pending.session.state else {
            throw CoachDraftFailure()
        }
        return try await interview.cv(from: result, of: pending, words: { _ in nil })
    }

    @Test("with none kept there is none to go on with, and each new session has an id of its own")
    func starts() async throws {
        #expect(try await interview.begin(words: Self.noWords) == nil)
        let first = startAgain()
        #expect(first.session.history.isEmpty)
        #expect(first.form == nil)
        #expect(first.market == .italy)
        #expect(startAgain().seed != first.seed)
    }

    @Test("a trade picked, and words that found none, each start a session of their own over their questions")
    func startsFrom() throws {
        let nurse = TradeEntry(
            trade: "nurse", names: TradeNames(shown: "Infermiere/a", aliases: []), needs: ["nursing-degree"])
        let picked = interview.begin(from: .trade(nurse), language: Self.italian, questions: Self.italian)
        #expect(picked.session.script.trade == nurse)
        #expect(picked.form == nil && picked.market == .italy)

        let own = interview.begin(
            from: .noTrade(searchedFor: "Pizzaiolo"), language: Self.italian, questions: Self.italian)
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
            .answer(.text("Marta Galli")), to: interview.begin(
                from: .trade(nurse), language: Self.italian, questions: Self.italian))
        pending = try interview.applying(.answer(.choice(.roleName(.shown))), to: pending)

        let changed = interview.changing(pending, to: .trade(cook), language: Self.italian, questions: Self.italian)

        #expect(changed.session.script.trade == cook)
        #expect(changed.session.history.map(\.question.id) == [.name])
        #expect(changed.seed == pending.seed && changed.started == pending.started && changed.market == .italy)

        let english = interview.changing(pending, to: .trade(cook), language: .english, questions: Self.italian)
        #expect(english.language == .english && english.market == .unitedKingdom)
    }

    @Test("a session left halfway goes on where it was")
    func resumes() async throws {
        let half = try interview.applying(.answer(.text("Marta Galli")), to: startAgain())
        try await interview.keep(half)
        #expect(try await interview.begin(words: Self.noWords) == half)
    }

    @Test("a year after this one is refused, as the clock tells the year")
    func year() throws {
        var pending = startAgain()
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

        await interview.cvStored(cv.id, words: Self.noWords)
        #expect(try await interview.begin(words: Self.noWords) == pending, "The CV is not stored yet")

        let other = try await repository.create(CV(id: CVID(UUID()), title: "Another"))
        await interview.cvStored(other.id, words: Self.noWords)
        #expect(sessions.kept.withLock { $0 } == pending)

        _ = try await repository.create(cv)
        await interview.cvStored(cv.id, words: Self.noWords)
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    @Test("a session whose CV is already stored is not resumed: a new one starts")
    func alreadyStored() async throws {
        let pending = try finished(name: "Marta Galli")
        try await interview.keep(pending)
        _ = try await repository.create(try await cv(of: pending))
        #expect(try await interview.begin(words: Self.noWords) == nil)
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    /// A finished session over a trade of the bank: a woman with 6 years, no needed qualification, the close trade's
    /// one.
    private func nurse() throws -> PendingCoachSession {
        let trade = TradeEntry(
            trade: "nurse",
            names: TradeNames(
                shown: "Infermiere/a", gendered: GenderedName(masculine: "Infermiere", feminine: "Infermiera"), aliases: []),
            needs: ["opi-registration"], qualifications: ["bls-d"],
            close: CloseTrade(names: nil, qualifications: ["driving-licence"]))
        let blank = startAgain()
        var pending = PendingCoachSession(
            language: blank.language, questions: blank.questions, leftIn: [:], market: .italy,
            seed: blank.seed, form: nil,
            session: CoachSession(script: Script(trade: trade, languages: CoachForms.languages)),
            started: blank.started,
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
            qualifications: ["opi-registration": false, "driving-licence": true],
            profile: ProfileRecord(qualities: [], aboutThem: nil, choice: .none))
    }

    @Test("a stored CV of a bank's trade has its record, with a skipped qualification left out, then the session goes")
    func recordOfTheCV() async throws {
        let pending = try nurse()
        try await interview.keep(pending)
        let cv = try await cv(of: pending)
        await interview.cvStored(cv.id, words: Self.noWords)
        #expect(records.kept.withLock { $0.isEmpty }, "the CV is not in the store")

        _ = try await repository.create(cv)
        records.sessionWhenSaved.withLock { $0 = { [sessions] in sessions.kept.withLock { $0 != nil } } }
        await interview.cvStored(cv.id, words: Self.noWords)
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
        #expect(try await interview.begin(words: Self.noWords) == nil)
        #expect(records.kept.withLock { $0 } == [pending.seed: expected])
    }

    @Test("a record that cannot be written stops nothing: the session of the stored CV goes all the same")
    func recordNotWritten() async throws {
        let pending = try nurse()
        try await interview.keep(pending)
        _ = try await repository.create(try await cv(of: pending))
        records.fails.withLock { $0 = true }
        await interview.cvStored(pending.seed, words: Self.noWords)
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
        await interview.cvStored(cv.id, words: Self.noWords)
        #expect(records.kept.withLock { $0.isEmpty })
        #expect(sessions.kept.withLock { $0 } == nil)
    }

    @Test("a CV with no trade of the bank has a record that names none, with what the person said of themselves",
          arguments: [("it", Market.italy), ("tlh", nil)] as [(String, Market?)])
    func noTradeInTheRecord(language: String, market: Market?) async throws {
        var pending = interview.begin(from: .noTrade(searchedFor: ""),
                                      language: try #require(DocumentLanguage(language)), questions: .english)
        while case .asking(let question, _, _) = pending.session.state {
            let event: CoachSession.Event = switch question.id {
            case .name: .answer(.text("Marta Galli"))
            case .years: .answer(.text("4"))
            case .qualities: .answer(.picks([
                .option(.quality("precision"), label: "Precision"), .ownWords("Pazienza")]))
            case .goals: .answer(.text("Lavoro bene con tutti."))
            default: .skip
            }
            pending = try interview.applying(event, to: pending)
        }
        try await interview.keep(pending)
        _ = try await repository.create(try await cv(of: pending))
        let words: @Sendable (Choice, DocumentLanguage) -> String? = { choice, asked in
            choice == .quality("precision") && asked.tag == language ? "Precisione" : nil
        }
        #expect(try await interview.begin(words: words) == nil)
        #expect(sessions.kept.withLock { $0 } == nil)
        #expect(records.kept.withLock { $0 } == [pending.seed: CoachRecord(
            cv: pending.seed, market: market, trade: nil, gender: nil, years: 4, qualifications: [:],
            profile: ProfileRecord(
                qualities: [.init(label: "Precisione", token: "precision"), .init(label: "Pazienza", token: nil)],
                aboutThem: "Lavoro bene con tutti.", choice: .none))])
    }

    // MARK: The contacts

    /// A session as an earlier version kept it: every contact as it was typed, and the other questions skipped.
    private func keptBefore(_ contacts: [QuestionID: String], name: String? = nil) throws -> PendingCoachSession {
        var pending = startAgain()
        while case .asking(let question, _, _) = pending.session.state {
            let words = question.id == .name ? name : contacts[question.id]
            try pending.session.handle(words.map { .answer(.text($0)) } ?? .skip, thisYear: 2026)
        }
        return pending
    }

    @Test("the coach takes a contact when the CV does, and says which one it refuses", arguments: [
        (QuestionID.email, "marta.galli@example.com"), (.email, " marta@example.com\n"), (.email, "marta@example"),
        (.email, "marta galli"), (.email, "marta@example.com, galli@example.com"),
        (.phone, "+39 340 7654321"), (.phone, "(06) 12-34"), (.phone, "12"), (.phone, "340 7654321 after six"),
        (.phone, "340 7654321, 06 123456"),
    ])
    func contactRule(question: QuestionID, words: String) async throws {
        let personal = try await cv(of: try keptBefore([question: words])).personal
        let isInTheCV = question == .email ? personal.email != nil : personal.phone != nil
        var pending = startAgain()
        while case .asking(let asked, _, _) = pending.session.state, asked.id != question {
            pending = try interview.applying(.skip, to: pending)
        }
        do throws(SessionRefusal) {
            pending = try interview.applying(.answer(.text(words)), to: pending)
            #expect(isInTheCV)
        } catch {
            #expect(!isInTheCV && error == .invalid(question == .email ? .notAnEmail : .notAPhone))
        }
    }

    @Test("a contact being changed is refused as at its question, and the answer before it stays", arguments: [
        (QuestionID.email, "marta@example.com", "marta@example", SessionRefusal.invalid(.notAnEmail)),
        (.phone, "+39 340 7654321", "340 7654321 after six", .invalid(.notAPhone)),
    ])
    func contactChanged(question: QuestionID, right: String, wrong: String, refusal: SessionRefusal) throws {
        let changing = try interview.applying(.edit(question), to: try keptBefore([question: right]))
        #expect(throws: refusal) { try interview.applying(.answer(.text(wrong)), to: changing) }
        #expect(changing.session.answer(for: question) == .text(right))
    }

    @Test("a chat kept with contacts the CV refuses asks them again with their words, and nothing else")
    func refusedContactsKept() async throws {
        try await interview.keep(try keptBefore(
            [.email: "marta@example", .phone: "340 7654321 after six"], name: "Marta"))
        #expect(try await interview.isLeftHalfway())

        let resumed = try #require(try await interview.begin(words: Self.noWords))

        #expect(Set(resumed.session.path.map(\.id)).subtracting(resumed.session.history.map(\.question.id))
            == [.email, .phone])
        #expect(resumed.session.answer(for: .name) == .text("Marta"))
        #expect(resumed.unsent.mapValues(\.field?.text) == [.email: "marta@example", .phone: "340 7654321 after six"])
    }

    @Test("words typed after a contact the CV refuses, and not sent, are the ones in its field")
    func refusedContactBeingChanged() async throws {
        var kept = try keptBefore([.email: "marta@example"], name: "Marta")
        kept.unsent[.email] = Unsent(field: UnsentText(text: "marta@example.c", leftIn: nil))
        try await interview.keep(kept)
        #expect(try await interview.begin(words: Self.noWords)?.unsent == kept.unsent)
    }

    @Test("a chat kept with contacts the CV takes goes on as it was")
    func goodContactsKept() async throws {
        let kept = try keptBefore([.email: "marta@example.com", .phone: "+39 340 7654321"], name: "Marta")
        try await interview.keep(kept)
        #expect(try await interview.begin(words: Self.noWords) == kept)
    }

    @Test("a chat whose only answer is a contact the CV refuses is left halfway: the person wrote something")
    func refusedContactAlone() async throws {
        try await interview.keep(try keptBefore([.email: "marta@example"]))
        #expect(try await interview.isLeftHalfway())
        #expect(try await interview.begin(words: Self.noWords) != nil)
    }

    @Test("a chat whose CV is in the store leaves its record, also with a contact the CV refused")
    func refusedContactOfAStoredCV() async throws {
        let kept = try keptBefore([.email: "marta@example"], name: "Marta")
        try await interview.keep(kept)
        _ = try await repository.create(try await cv(of: kept))
        #expect(try await interview.begin(words: Self.noWords) == nil)
        #expect(await records.record(of: kept.seed) != nil)
    }

    @Test("a session with every question skipped gives a CV nothing, so a new one starts")
    func nothingSaid() async throws {
        try await interview.keep(try finished(name: nil))
        #expect(try await interview.begin(words: Self.noWords) == nil)
    }

    @Test("only a session with something left to give is left halfway, and asking removes none")
    func leftHalfway() async throws {
        #expect(try await !interview.isLeftHalfway(), "None is kept")

        let half = try interview.applying(.answer(.text("Marta Galli")), to: startAgain())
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

    @Test("a session with only a text not sent is left halfway, and its CV does not hold the text (#1042)")
    func unsentText() async throws {
        var half = startAgain()
        half.unsent = [.name: Unsent(field: UnsentText(text: "Marta Gal", leftIn: nil))]
        try await interview.keep(half)
        #expect(try await interview.isLeftHalfway())
        #expect(try await interview.begin(words: Self.noWords)?.unsent == half.unsent)

        var done = try finished(name: "Anna Rossi")
        done.unsent = [.goals: Unsent(field: UnsentText(text: "Cerco un lavoro", leftIn: nil))]
        #expect(!String(reflecting: try await cv(of: done)).contains("Cerco un lavoro"))
    }

    @Test("the session the person throws away is removed, and one that stays is said so")
    func discards() async throws {
        let half = try interview.applying(.answer(.text("Marta Galli")), to: startAgain())
        try await interview.keep(half)
        sessions.removeError.withLock { $0 = .writeFailed }
        await #expect(throws: CoachSessionFailure.writeFailed) { try await interview.discard() }
        #expect(sessions.kept.withLock { $0 } == half)

        sessions.removeError.withLock { $0 = nil }
        try await interview.discard()
        #expect(sessions.kept.withLock { $0 } == nil)
        #expect(try await interview.begin(words: Self.noWords) == nil)
    }

    @Test("a session that cannot be read is said so, and left as it is")
    func unreadable() async {
        sessions.error.withLock { $0 = .unreadable }
        await #expect(throws: CoachSessionFailure.unreadable) { try await interview.begin(words: Self.noWords) }
        await #expect(throws: CoachSessionFailure.unreadable) { try await interview.isLeftHalfway() }
        await interview.cvStored(CVID(UUID()), words: Self.noWords)
    }

    @Test("the market of a CV is the person's country when it speaks the language, or one that does, or none",
          arguments: [
        ("it", "IT", Market.italy), ("en", "IE", .ireland), ("pt-BR", "PT", .portugal), ("de", "AT", .germany),
        ("it", nil, .italy), ("en", "US", .unitedKingdom), ("en", "IT", .unitedKingdom),
        ("pt-PT", "IT", .portugal), ("pl", "PL", nil), ("tlh", "IT", nil),
    ] as [(String, String?, Market?)])
    func market(language: String, region: String?, market: Market?) {
        #expect(Market.closest(language: language, region: region) == market)
    }

    // MARK: The language of the CV (#968)

    @Test("a CV in a language no market speaks has no trade to search, and the coach goes on all the same")
    func languageWithNoMarket() async throws {
        let klingon = try #require(DocumentLanguage("tlh"))
        var pending = interview.begin(from: .noTrade(searchedFor: ""), language: klingon, questions: Self.italian)
        #expect(pending.market == nil)
        pending = try interview.applying(.answer(.text("Marta Galli")), to: pending)
        while case .asking = pending.session.state { pending = try interview.applying(.skip, to: pending) }

        let made = try await cv(of: pending)

        #expect(made.language == klingon)
        #expect(made.personal.fullName == "Marta Galli")
    }

    @Test("an English CV made on an Italian phone holds no Italian word but those the person wrote")
    func englishOnAnItalianPhone() async throws {
        let developer = TradeEntry(
            trade: "ios-developer",
            names: TradeNames(shown: "iOS developer", aliases: ["Sviluppatore iOS"]))
        var pending = interview.begin(from: .trade(developer), language: .english, questions: Self.italian)
        #expect(pending.market == .unitedKingdom)
        var offered: [Choice] = []
        while case .asking(let question, _, _) = pending.session.state {
            let answer: Answer? = switch question.id {
            case .roleForm: .choice(.roleName(.shown))
            case .languages: .picks([.option(.language("fr"), label: "Francese"), .ownWords("Napoletano")])
            case .languageLevel: .choice(.level(.b2))
            case .qualities: .picks([.option(.quality("precision"), label: "Precisione"), .ownWords("Pazienza")])
            default: nil
            }
            if question.id == .languages, case .multiPick(let options, _, _) = question.kind { offered = options }
            pending = try interview.applying(answer.map { .answer($0) } ?? .skip, to: pending)
        }
        guard case .finished(let result) = pending.session.state else { Issue.record("not finished"); return }

        let made = try await interview.cv(from: result, of: pending) { choice in
            switch choice {
            case .language("fr"): "French"
            case .quality("precision"): "Attention to detail"
            default: nil
            }
        }

        #expect(made.language == .english)
        #expect(offered.first == .language("en"))
        #expect(made.personal.professionalTitle == "iOS developer")
        #expect(made.sections.languages.map(\.language) == ["French", "Napoletano"])
        #expect(made.sections.skills.map(\.name) == ["Attention to detail", "Pazienza"])
        #expect(try #require(made.draft).notPlaced.isEmpty, "the words shown on the phone are not kept beside the CV")
    }
}
