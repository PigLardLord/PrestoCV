import Foundation
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// The coach's interview on the core's own session, with what a test sets: whether it is offered, the session kept, and
/// the failures of each step. It remembers what it kept and which CVs it was told of.
final class CoachFake: CoachInterviewing {
    static let thisYear = 2026
    static let languages = ["de", "en", "es", "fr", "it", "pt"]
    static let start = Date(timeIntervalSince1970: 1_797_000_000)

    let offered: Bool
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
    /// What each new session started from, in order.
    let starts = Mutex<[CoachStart]>([])
    /// The language of each new session's CV, in order.
    let cvLanguages = Mutex<[String]>([])
    /// The search each new chat starts from.
    let trades: TradesFake
    /// Holds the answer of `isOffered()`.
    let offerGate = Gate()
    /// Holds the answer of `isLeftHalfway()`, once it is known.
    let halfwayGate = Gate()
    /// Each refresh of the lines asked for, in order.
    let refreshes = Mutex<[LinesRefresh]>([])
    /// How many of them ended with their task cancelled.
    let cutShort = Mutex(0)
    /// Whether a refresh says that the lines changed.
    let linesChange = Mutex(true)
    /// Holds each refresh of the lines.
    let refreshGate = Gate()

    struct LinesRefresh: Equatable {
        let language: String
        let market: Market?
    }

    /// Holds each `keep(_:)` before it writes.
    let keepGate = Gate()

    init(isOffered: Bool = true, trades: TradesFake = TradesFake([])) {
        offered = isOffered
        self.trades = trades
    }

    func isOffered() async -> Bool {
        await offerGate.pass()
        return offered
    }

    func begin() async throws(CoachSessionFailure) -> PendingCoachSession? {
        if let error = beginError.withLock({ $0 }) { throw error }
        return kept.withLock { $0 }
    }

    func begin(from start: CoachStart, language: DocumentLanguage) -> PendingCoachSession {
        cvLanguages.withLock { $0.append(language.tag) }
        starts.withLock { $0.append(start) }
        return Self.session(over: Self.script(from: start), language: language)
    }

    func changing(
        _ pending: PendingCoachSession, to start: CoachStart, language: DocumentLanguage
    ) -> PendingCoachSession {
        PendingCoachSession(
            language: language, market: pending.market, seed: pending.seed, form: nil,
            session: pending.session.changed(to: Self.script(from: start), thisYear: Self.thisYear),
            started: pending.started, changed: pending.changed)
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
        var next = pending
        try next.session.handle(event, thisYear: Self.thisYear)
        return next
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

    func cvStored(_ id: CVID) async { stored.withLock { $0.append(id) } }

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
        if let error = discardError.withLock({ $0 }) { throw error }
        kept.withLock { $0 = nil }
    }

    func refreshLines(for language: DocumentLanguage, market: Market?) async -> Bool {
        refreshes.withLock { $0.append(LinesRefresh(language: language.tag, market: market)) }
        await refreshGate.pass()
        if Task.isCancelled { cutShort.withLock { $0 += 1 } }
        return linesChange.withLock { $0 }
    }

    static func session(over script: Script?, language: DocumentLanguage = .english) -> PendingCoachSession {
        PendingCoachSession(
            language: language, market: .italy, seed: CVID(UUID()), form: nil,
            session: CoachSession(script: script ?? .withoutForm(searchedFor: "", languages: languages)),
            started: start, changed: start)
    }

    /// A chat whose option words are the key in angle brackets.
    @MainActor
    func chat(ready: @escaping @MainActor () async -> Void = {}) -> CoachChatViewModel {
        CoachChatViewModel(
            coach: self, language: .preferred(["en"]), makeTrades: { _ in self.trades }, words: { "<\($0)>" },
            cvWords: { "\($1.tag)<\($0)>" }, ready: ready)
    }

    @MainActor
    func reminder() -> CoachReminderViewModel { CoachReminderViewModel(coach: self) }
}

/// The search of the trades on the core's own index, with a gate that holds each search. It remembers what it was
/// asked.
final class TradesFake: TradeFinding {
    private let index: TradeSearch
    let gate = Gate()
    let asked = Mutex<[String?]>([])
    /// How many times it was told to read the bank again.
    let readings = Mutex(0)

    init(_ entries: [TradeEntry]) { index = TradeSearch(entries) }

    func find(_ words: String?) async -> TradesFound {
        asked.withLock { $0.append(words) }
        await gate.pass()
        if index.count == 0 { return .nothingToSearch }
        return words.map { .matches(index.results(for: $0)) } ?? .common(index.common)
    }

    func readAgain() async { readings.withLock { $0 += 1 } }
}

extension CoachChatViewModel {
    /// Loads the chat up to its first open question: a new one starts with no trade of the list.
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

    /// Writes an answer and sends it, as Return does.
    func write(_ words: String) {
        text = words
        sendText()
    }
}
