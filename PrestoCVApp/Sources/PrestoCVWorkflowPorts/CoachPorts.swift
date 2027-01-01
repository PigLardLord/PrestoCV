import Foundation
import PrestoCVDomain
import TradeCVs
import TradeCoach

// MARK: - The trades' forms

/// A trade's form, and the name of its file (ADR 0046) that each line the coach proposes from it keeps.
public struct TradeForm: Sendable, Equatable {
    public let cv: TradeCV
    public let hash: FormHash

    public init(cv: TradeCV, hash: FormHash) {
        self.cv = cv
        self.hash = hash
    }
}

public enum TradeFormFailure: Error, Equatable, Sendable {
    /// The market has no form of the trade, such as one an app update stopped bundling.
    case missing
    /// The form is there and cannot be read.
    case unreadable
}

/// The forms of the trades the coach knows: those that ship with the app, read from its own bundle and never from the
/// network (#874). Reading waits for the file system, so it runs off the main actor (R19). Its adapter is made by the
/// composition over `BundledTradeForms` (`TradeCVsBundled`).
public protocol TradeForms: Sendable {
    /// The trades of a market whose form reads, for the search.
    func trades(in market: Market) async -> [TradeEntry]
    /// The form of one trade of a market.
    func form(of trade: String, in market: Market) async throws(TradeFormFailure) -> TradeForm
}

// MARK: - The trades the person searches

/// The files of the phrase bank this build may use (ADR 0047, ADR 0048), for the search of the trades (#718). Reading
/// waits for the file system, so it runs off the main actor (R19). Its adapter is made by the composition.
public protocol PhraseBanks: Sendable {
    /// The files of a market, the curated and the open one, each when it is there and reads; none when it has none. Nil
    /// when it has some and none reads, so that a failure is never taken for a market with no trade.
    func files(of market: Market) async -> [PhraseBankFile]?
}

/// Brings the files of the phrase bank up to what our site publishes (ADR 0048, section 5). It is given whole markets,
/// never a trade, and only by a start of the coach. Its adapter, made by the composition when the app has the keys that
/// the site's messages are signed with, logs what goes wrong and never throws.
public protocol PhraseBankRefreshing: Sendable {
    /// Checks the site when it is due, and takes what the device lacks of these markets. It ends early when its task is
    /// cancelled. It does not say whether what `PhraseBanks` gives has changed: a refresh cut short, or another chat's,
    /// may have changed it before this one, so whoever holds what it read reads it again.
    func refresh(_ markets: [Market]) async
}

/// What the search of the trades found.
public enum TradesFound: Sendable, Equatable {
    /// The market has no trade to search.
    case nothingToSearch
    /// The market's files are there and could not be read: which trades it has is not known.
    case unreadable
    /// With nothing typed: the common trades, those with curated lines.
    case common([TradeEntry])
    /// The trades one of whose names holds what the person typed; empty when none does.
    case matches([TradeMatch])
}

/// The search a new chat starts from (#718). Its adapter is `FindTrade`, in `PrestoCVIntegration`.
public protocol TradeFinding: Sendable {
    /// The trades for the words typed, or the common ones when `words` is nil. The first call waits for the bank.
    func find(_ words: String?) async -> TradesFound

    /// The trade with this id, for a CV that changes its language (#968); nil when the bank has none.
    func trade(_ id: String) async -> TradeEntry?

    /// Reads the bank again, since a refresh may have changed it. The searches go on over what was read before, and the
    /// first one asked for after the reading finds the new trades.
    func readAgain() async
}

/// What a new chat starts from.
public enum CoachStart: Sendable, Equatable {
    /// A trade the person picked.
    case trade(TradeEntry)
    /// No trade of the list: the question on the person's work starts from what they had typed, if anything.
    case noTrade(searchedFor: String)
}

// MARK: - The session closed halfway

/// What the person wrote in a question and did not send: no answer, so no CV holds it. It is there again when they come
/// back to the same question.
public struct Unsent: Sendable, Equatable {
    public let field: UnsentText?
    /// The words added to the choices of a multiple pick, in order.
    public let added: [UnsentText]

    public init(field: UnsentText?, added: [UnsentText] = []) {
        self.field = field
        self.added = added
    }
}

/// A text the person wrote and did not send.
public struct UnsentText: Sendable, Equatable {
    public let text: String
    /// The language it was written in, when that is not the CV's since the CV changed its own; nil otherwise.
    public let leftIn: DocumentLanguage?

    public init(text: String, leftIn: DocumentLanguage?) {
        self.text = text
        self.leftIn = leftIn
    }
}

/// A coach session the person has not finished: kept when they close the questions, resumed when they come back
/// (#874). Its session runs over `form`'s script, or, when `form` is nil, over the script of a trade of the phrase bank
/// (`session.script.trade`) or of "Il mio mestiere non c'è".
public struct PendingCoachSession: Sendable, Equatable {
    /// The language of the CV the session makes, which the person chose before the questions (#968).
    public let language: DocumentLanguage
    /// The language the chat asks its questions in: that of the CV or the app's own (#968).
    public let questions: DocumentLanguage
    /// The texts of the answers written in another language than the CV's, since that changed after them, each with its
    /// language, by question: the CV holds them as they are until the person writes others in their place.
    public let leftIn: [QuestionID: [String: DocumentLanguage]]
    /// The market whose ready lines the CV is offered; nil when no market speaks its language.
    public let market: Market?
    /// The id of the CV the session makes, given when the session starts. The trade's lines pick their wording by it
    /// (ADR 0036), so a resumed session proposes the same lines.
    public let seed: CVID
    public let form: TradeForm?
    public var session: CoachSession
    /// When the session started and last changed; the store keeps whole seconds (R12).
    public let started: Date
    public var changed: Date
    /// The texts written and not sent, by question, in a session kept: the chat gives them each time it has it kept.
    /// One of a question already answered or skipped is a change the person had not sent. They are never answers, and a
    /// step of the session carries none.
    public var unsent: [QuestionID: Unsent]

    public init(
        language: DocumentLanguage, questions: DocumentLanguage, leftIn: [QuestionID: [String: DocumentLanguage]],
        market: Market?, seed: CVID, form: TradeForm?, session: CoachSession, started: Date, changed: Date,
        unsent: [QuestionID: Unsent] = [:]
    ) {
        self.language = language
        self.questions = questions
        self.leftIn = leftIn
        self.market = market
        self.seed = seed
        self.form = form
        self.session = session
        self.started = started
        self.changed = changed
        self.unsent = unsent
    }

    /// The answers with a text in another language than the CV's, each with the language of the first one in it.
    public var answersLeft: [QuestionID: DocumentLanguage] {
        var left: [QuestionID: DocumentLanguage] = [:]
        for (id, words) in session.wordsOfALanguage {
            left[id] = words.lazy.compactMap { leftIn[id]?[$0] }.first
        }
        return left
    }

    /// Moved to another script, or to a CV or questions in another language. Each text of an answer stays in the
    /// language it was written in; one of the new CV's language has nothing left to write again.
    public func moved(
        to script: Script, language: DocumentLanguage, questions: DocumentLanguage, market: Market?, thisYear: Int,
        at now: Date
    ) -> PendingCoachSession {
        let session = session.changed(to: script, thisYear: thisYear)
        var left: [QuestionID: [String: DocumentLanguage]] = [:]
        for (id, texts) in session.wordsOfALanguage {
            for text in texts {
                let written = leftIn[id]?[text] ?? self.language
                if written.primary != language.primary { left[id, default: [:]][text] = written }
            }
        }
        return PendingCoachSession(
            language: language, questions: questions, leftIn: left, market: market, seed: seed, form: nil,
            session: session, started: started, changed: now)
    }

    /// Asked in another language, with nothing else changed.
    public func asked(in questions: DocumentLanguage, at now: Date) -> PendingCoachSession {
        PendingCoachSession(
            language: language, questions: questions, leftIn: leftIn, market: market, seed: seed, form: form,
            session: session, started: started, changed: now)
    }

    /// With texts not sent yet for a question known to be in another language than the CV's: half written before that
    /// changed, they are answers left in it if they are sent as they were.
    public func knowing(_ written: [String: DocumentLanguage], for id: QuestionID) -> PendingCoachSession {
        var left = leftIn
        left[id, default: [:]].merge(written) { known, _ in known }
        return PendingCoachSession(
            language: language, questions: questions, leftIn: left, market: market, seed: seed, form: form,
            session: session, started: started, changed: changed)
    }

    /// With what the person did applied. A text sent again as it was is still in the language it was written in; any
    /// other is in the CV's. A contact the CV would leave out is refused, as an answer the question does not take.
    public func applying(
        _ event: CoachSession.Event, thisYear: Int, at now: Date
    ) throws(SessionRefusal) -> PendingCoachSession {
        var next = session
        try next.handle(event, thisYear: thisYear)
        var left = leftIn
        switch (event, session.state) {
        case (.answer, .asking(let question, _, _)), (.answer, .editing(let question)),
             (.skip, .asking(let question, _, _)), (.skip, .editing(let question)):
            if let problem = CoachContact.problem(of: next.answer(for: question.id), to: question.id) {
                throw .invalid(problem)
            }
            let texts = next.wordsOfALanguage[question.id] ?? []
            let kept = leftIn[question.id]?.filter { texts.contains($0.key) } ?? [:]
            left[question.id] = kept.isEmpty ? nil : kept
        default: break
        }
        return PendingCoachSession(
            language: language, questions: questions, leftIn: left, market: market, seed: seed, form: form,
            session: next, started: started, changed: now)
    }
}

/// Why the session kept could not be read, written or removed (R12). The file is never named: the person's answers are
/// in it.
public enum CoachSessionFailure: Error, Equatable, Sendable {
    /// The file was written by a newer app, in schema `version`: it is left as it is.
    case upgradeRequired(version: Int)
    /// The file cannot be read (a failure of the file system, or a link): it is left as it is.
    case unreadable
    /// The file is over the store's size cap: it is not read.
    case tooLarge
    /// The file does not decode: it was moved to the store's quarantine, unless the move failed too.
    case corrupt(quarantined: Bool)
    /// The session would not read back as it is: nothing was written, and the file kept what it held.
    case wouldNotReadBack
    /// The file could not be written or removed.
    case writeFailed
}

/// The coach's session closed halfway, kept in one file between launches (R12). Its adapter is `CoachSessionFiles`, in
/// `PrestoCVCoachFiles`, which "Erase everything" also empties. Every call waits for the file system, off the main
/// actor (R19).
public protocol CoachSessionStore: Sendable {
    /// The session kept, resumed over the form its trade has now
    /// (`CoachSession.init(script:answers:skipped:thisYear:)`), or nil when none is kept. A trade whose form is no
    /// longer bundled resumes as no trade, with the answers its questions still take; an answer to a question the
    /// session no longer asks is ignored. A trade whose form is there and does not read is `unreadable`: the session
    /// stays as it was kept.
    func load(thisYear: Int) async throws(CoachSessionFailure) -> PendingCoachSession?
    /// Keeps the session in place of the one kept before.
    func save(_ pending: PendingCoachSession) async throws(CoachSessionFailure)
    /// Removes the session kept, once it became a CV or the person dropped it. Removing none is no failure.
    func remove() async throws(CoachSessionFailure)
}

// MARK: - What the page of the ready lines reads again

/// What a CV made with the coach keeps beside it, so that the page of the ready lines and the one of the proposed
/// profile know it after a relaunch (#720, #993): the trade of the phrase bank with the answers that say which of its
/// lines the person is offered, and what they said of themselves. The CV's own file holds none of this.
public struct CoachRecord: Sendable, Equatable {
    public var cv: CVID
    /// The market of the coach's questions; nil when no market speaks the CV's language.
    public let market: Market?
    /// The id of the trade in the market's files; nil for a trade the person wrote in their own words, which has no
    /// ready lines. A record with a trade has its market.
    public let trade: String?
    /// The gender of the name picked for the role, nil when the person did not say it.
    public let gender: Gender?
    /// The years in the trade, nil when skipped.
    public let years: Int?
    /// The qualifications answered: true when held. One that was skipped, or never asked, is not there.
    public var qualifications: [String: Bool]
    /// What the proposed profile is composed from, and what was decided on it; nil in a record written before it was
    /// kept.
    public var profile: ProfileRecord?

    public init(
        cv: CVID, market: Market?, trade: String?, gender: Gender?, years: Int?, qualifications: [String: Bool],
        profile: ProfileRecord? = nil
    ) {
        self.cv = cv
        self.market = market
        self.trade = trade
        self.gender = gender
        self.years = years
        self.qualifications = qualifications
        self.profile = profile
    }
}

/// What a CV made with the coach keeps for its proposed profile (#993).
public struct ProfileRecord: Sendable, Equatable {
    /// The qualities chosen or written, in the words of the CV.
    public let qualities: [ProfileAnswers.Quality]
    /// How the person described themselves, as they wrote it; nil when skipped.
    public let aboutThem: String?
    /// What they decided on the proposals.
    public var choice: ProfileChoice

    public init(qualities: [ProfileAnswers.Quality], aboutThem: String?, choice: ProfileChoice) {
        self.qualities = qualities
        self.aboutThem = aboutThem
        self.choice = choice
    }
}

/// Why a record was not written or removed; the store logs what happened.
public struct CoachRecordFailure: Error, Equatable, Sendable {
    public init() {}
}

/// The coach's records, one for each CV that has one, on this device only. Its adapter is `CoachSessionFiles`, which
/// "Erase everything" empties. Who shows them asks the person again when there is none.
public protocol CoachRecordStore: Sendable {
    /// The record of a CV; nil when there is none, and when it does not read: a newer app wrote it, or it is damaged.
    func record(of cv: CVID) async -> CoachRecord?
    /// Keeps the record in place of the one before.
    func save(_ record: CoachRecord) async throws(CoachRecordFailure)
    /// Changes the record of a CV as it is now, with nothing between the read and the write, so that two windows never
    /// write over each other. A CV with no record stays without; one whose record does not read is a failure.
    func change(recordOf cv: CVID, _ change: @Sendable (inout CoachRecord) -> Void) async throws(CoachRecordFailure)
    /// Removes the record of a CV. Removing none is no failure.
    func removeRecord(of cv: CVID) async throws(CoachRecordFailure)
    /// The CVs that have a record, whether it reads or not; none when the records cannot be listed.
    func recorded() async -> [CVID]
}

// MARK: - The interview the chat runs

/// Why a finished session made no CV: the CV refused what the coach wrote beside its content. The session stays kept.
public struct CoachDraftFailure: Error, Equatable, Sendable {
    public init() {}
}

/// What the coach's chat asks of the app (#719): the session to go on with, each step of it, and the CV of a
/// finished one. Its adapter is `CoachInterview`, in `PrestoCVIntegration`.
public protocol CoachInterviewing: Sendable {
    /// The session the person left halfway; nil when none is kept or the one kept already became a CV, whose record is
    /// then written if it was not. A contact kept in it that the CV refuses is asked again, with its words not sent.
    /// `words` are those of `cv(from:of:words:)`, in the language it gives.
    func begin(
        words: @Sendable (Choice, DocumentLanguage) -> String?
    ) async throws(CoachSessionFailure) -> PendingCoachSession?
    /// A new session over the questions of `start`, asked in the language `questions`, for a CV in `language`, whatever
    /// is kept.
    func begin(
        from start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession
    /// `pending` over the questions of another `start`, or for a CV in another `language`, with the answers that still
    /// apply: the person changes the trade or the language they picked. It stays the same session, so its CV keeps its
    /// id.
    func changing(
        _ pending: PendingCoachSession, to start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession
    /// `pending` with its questions asked in another language (#968).
    func asking(_ pending: PendingCoachSession, in questions: DocumentLanguage) -> PendingCoachSession
    /// `pending` with what the person did applied, and the time it changed.
    func applying(
        _ event: CoachSession.Event, to pending: PendingCoachSession
    ) throws(SessionRefusal) -> PendingCoachSession
    /// Keeps the session, so that closing the chat loses no answer.
    func keep(_ pending: PendingCoachSession) async throws(CoachSessionFailure)
    /// The CV of a finished session, in the session's language and not stored yet. `words` gives the words of an option
    /// in that language; one it gives none for is written as the chat showed it. The session stays kept until
    /// `cvStored(_:words:)`.
    func cv(
        from result: CoachResult, of pending: PendingCoachSession, words: @Sendable (Choice) -> String?
    ) async throws(CoachDraftFailure) -> CV
    /// The CV made of the session `id` was given to may be in the store: when it is, its record is written
    /// (`CoachRecord`), and then its session is kept no longer. `words` are those of `begin(words:)`.
    func cvStored(_ id: CVID, words: @Sendable (Choice, DocumentLanguage) -> String?) async
    /// Whether a session is kept that `begin(words:)` would go on with. It changes nothing: a session that has nothing
    /// left to give is removed by the next `begin(words:)`.
    func isLeftHalfway() async throws(CoachSessionFailure) -> Bool
    /// Removes the session kept, with every answer in it, on the person's word.
    func discard() async throws(CoachSessionFailure)
    /// Brings the ready lines up to date at a start of the coach (ADR 0048, section 5): those of the market of the CV
    /// being written, and of the markets of the CVs already made with the coach. `market` is that of a session gone on
    /// with; nil when the CV has none yet, and its language tells it. No trade is named. It never fails, and ends early
    /// when its task is cancelled. True when the bank was asked to, so that what was read of it is read again; false
    /// when it was not: in an app whose bank has no updates, with no market to ask for, or cancelled before.
    func refreshLines(for language: DocumentLanguage, market: Market?) async -> Bool
}
