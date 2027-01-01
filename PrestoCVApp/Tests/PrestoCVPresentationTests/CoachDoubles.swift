import Foundation
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// The coach's interview on the core's own session, with what a test sets: the session kept, and the failures of
/// each step. It remembers what it kept and which CVs it was told of.
final class CoachFake: CoachInterviewing {
    static let thisYear = 2026
    static let languages = ["de", "en", "es", "fr", "it", "pt"]
    static let start = Date(timeIntervalSince1970: 1_797_000_000)

    /// What `begin()` gives.
    let kept = Mutex<PendingCoachSession?>(nil)
    let beginError = Mutex<CoachSessionFailure?>(nil)
    let keepError = Mutex<CoachSessionFailure?>(nil)
    let makesNoCV = Mutex(false)
    let discardError = Mutex<CoachSessionFailure?>(nil)
    /// How many times it was asked whether a session is left halfway, which reads the file.
    let halfwayReads = Mutex(0)
    /// Every session kept, in order.
    let saved = Mutex<[PendingCoachSession]>([])
    let stored = Mutex<[CVID]>([])
    /// The words of a quality in English, as the last `cvStored` was given them.
    let qualityWhenStored = Mutex<String?>(nil)
    /// What each new session started from, in order.
    let starts = Mutex<[CoachStart]>([])
    /// The language of each new session's CV, in order.
    let cvLanguages = Mutex<[String]>([])
    /// The search each new chat starts from.
    let trades: TradesFake
    /// Holds the answer of `isLeftHalfway()`, once it is known.
    let halfwayGate = Gate()
    /// Holds `discard()` before it deletes.
    let discardGate = Gate()
    /// Each refresh of the lines asked for, in order.
    let refreshes = Mutex<[LinesRefresh]>([])
    /// How many of them ended with their task cancelled.
    let cutShort = Mutex(0)
    /// Whether the bank has updates to ask for.
    let hasUpdates = Mutex(true)
    /// Holds each refresh of the lines.
    let refreshGate = Gate()

    struct LinesRefresh: Equatable {
        let language: String
        let market: Market?
    }

    /// The clock of the pause after which the field's text is kept.
    let clock = ManualClock()
    /// Holds each `keep(_:)` before it writes.
    let keepGate = Gate()

    init(trades: TradesFake = TradesFake([])) {
        self.trades = trades
    }

    func begin(
        words: @Sendable (Choice, DocumentLanguage) -> String?
    ) async throws(CoachSessionFailure) -> PendingCoachSession? {
        if let error = beginError.withLock({ $0 }) { throw error }
        // As the store gives it back: with no change open
        return kept.withLock { $0 }.map { kept in
            var resumed = kept
            resumed.session = CoachSession(
                script: kept.session.script, answers: kept.session.answers, skipped: kept.session.skipped,
                thisYear: Self.thisYear)
            return resumed
        }
    }

    func begin(
        from start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession {
        cvLanguages.withLock { $0.append(language.tag) }
        starts.withLock { $0.append(start) }
        return Self.session(over: Self.script(from: start), language: language, questions: questions)
    }

    func changing(
        _ pending: PendingCoachSession, to start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession {
        pending.moved(
            to: Self.script(from: start), language: language, questions: questions, market: pending.market,
            thisYear: Self.thisYear, at: pending.changed)
    }

    func asking(_ pending: PendingCoachSession, in questions: DocumentLanguage) -> PendingCoachSession {
        pending.asked(in: questions, at: pending.changed)
    }

    private static func script(from start: CoachStart) -> Script {
        switch start {
        case .trade(let trade): Script(trade: trade, languages: CoachFake.languages)
        case .noTrade(let words): .withoutForm(searchedFor: words, languages: CoachFake.languages)
        }
    }

    func applying(
        _ event: CoachSession.Event, to pending: PendingCoachSession
    ) throws(SessionRefusal) -> PendingCoachSession {
        try pending.applying(event, thisYear: Self.thisYear, at: pending.changed)
    }

    func keep(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {
        await keepGate.pass()
        if let error = keepError.withLock({ $0 }) { throw error }
        saved.withLock { $0.append(pending) }
        kept.withLock { $0 = pending }
    }

    /// A CV with the person's name and role, and the qualities picked in the words given; the real mapping
    /// has its own tests.
    func cv(
        from result: CoachResult, of pending: PendingCoachSession, words: @Sendable (Choice) -> String?
    ) async throws(CoachDraftFailure) -> CV {
        if makesNoCV.withLock({ $0 }) { throw CoachDraftFailure() }
        var cv = CV(id: pending.seed)
        cv.setPersonalDetails(PersonalDetails(
            fullName: result.facts.name ?? "", professionalTitle: result.facts.role ?? ""))
        var sections = CVSections()
        sections.skills = result.worded(by: words).answers.qualities.map { Skill(name: $0) }
        cv.setSections(sections)
        return cv
    }

    func cvStored(_ id: CVID, words: @Sendable (Choice, DocumentLanguage) -> String?) async {
        stored.withLock { $0.append(id) }
        qualityWhenStored.withLock { $0 = words(.quality("precision"), .english) }
    }

    /// Whether a session is kept; which ones are done has its tests with the real interview.
    func isLeftHalfway() async throws(CoachSessionFailure) -> Bool {
        halfwayReads.withLock { $0 += 1 }
        let error = beginError.withLock { $0 }
        let isKept = kept.withLock { $0 != nil }
        await halfwayGate.pass()
        if let error { throw error }
        return isKept
    }

    func discard() async throws(CoachSessionFailure) {
        await discardGate.pass()
        if let error = discardError.withLock({ $0 }) { throw error }
        kept.withLock { $0 = nil }
    }

    func refreshLines(for language: DocumentLanguage, market: Market?) async -> Bool {
        refreshes.withLock { $0.append(LinesRefresh(language: language.tag, market: market)) }
        await refreshGate.pass()
        if Task.isCancelled { cutShort.withLock { $0 += 1 } }
        return hasUpdates.withLock { $0 }
    }

    static func session(
        over script: Script?, language: DocumentLanguage = .english, questions: DocumentLanguage = .english
    ) -> PendingCoachSession {
        PendingCoachSession(
            language: language, questions: questions, leftIn: [:], market: .italy, seed: CVID(UUID()), form: nil,
            session: CoachSession(script: script ?? .withoutForm(searchedFor: "", languages: languages)),
            started: start, changed: start)
    }

    /// A chat whose option words are the key in angle brackets. It does not ask for the language of the CV: the tests
    /// of that question make their own.
    @MainActor
    func chat(ready: @escaping @MainActor () async -> Void = {}) -> CoachChatViewModel {
        CoachChatViewModel(
            coach: self, language: .preferred(["en"]), languages: [],
            makeTrades: { _ in self.trades }, words: { "\($1.tag)<\($0)>" }, ready: ready,
            clock: clock, pause: .seconds(1))
    }

    @MainActor
    func reminder() -> CoachReminderViewModel { CoachReminderViewModel(coach: self) }
}

/// The search of the trades on the core's own index, with a gate that holds each search. It remembers what it was
/// asked.
final class TradesFake: TradeFinding {
    private let index: Mutex<TradeSearch>
    /// What the next reading of the bank gives; nil when that changes nothing.
    private let next = Mutex<TradeSearch?>(nil)
    let gate = Gate()
    let asked = Mutex<[String?]>([])
    /// How many times it was told to read the bank again.
    let readings = Mutex(0)

    /// Whether the bank cannot be read.
    private let isUnreadable: Bool

    init(_ entries: [TradeEntry], isUnreadable: Bool = false) {
        index = Mutex(TradeSearch(entries))
        self.isUnreadable = isUnreadable
    }

    /// The bank has other trades from its next reading on, as after a refresh.
    func give(_ entries: [TradeEntry]) { next.withLock { $0 = TradeSearch(entries) } }

    func find(_ words: String?) async -> TradesFound {
        asked.withLock { $0.append(words) }
        await gate.pass()
        if isUnreadable { return .unreadable }
        let index = index.withLock { $0 }
        if index.count == 0 { return .nothingToSearch }
        return words.map { .matches(index.results(for: $0)) } ?? .common(index.common)
    }

    func trade(_ id: String) async -> TradeEntry? {
        await gate.pass()
        return index.withLock { $0 }.trade(id)
    }

    func readAgain() async {
        if let given = next.withLock({ $0 }) { index.withLock { $0 = given } }
        readings.withLock { $0 += 1 }
    }
}

extension CoachChatViewModel {
    /// Loads the chat up to its first open question: a new one starts with no trade of the list, whether or not there
    /// are some to search.
    func loadToTheQuestions() async {
        await load()
        trades?.goOnWithoutATrade()
    }

    /// Skips until the question with this catalog key is asked.
    func skip(to key: String) {
        for _ in 0..<200 where question?.key != key && status == .asking { skip() }
    }

    /// Taps the answer to the question with this catalog key.
    func change(_ key: String) throws {
        change(try #require(turns.first { $0.question.key == key }, "No answer to \(key)"))
    }

    /// What the person did with the question of this catalog key.
    func reply(to key: String) -> CoachReply? { turns.first { $0.question.key == key }?.reply }

    /// Sends the name the field starts from, for a trade with one for everybody.
    func sendTheOnlyName() {
        #expect(question?.input == .field(.jobTitle) && !text.isEmpty, "The name of the trade is not in the field")
        sendText()
    }

    /// Writes an answer and sends it, as Return does.
    func write(_ words: String) {
        text = words
        sendText()
    }
}
