import PrestoCVDomain
import TradeCVs

// MARK: - The bank

/// A file of the phrase bank with its name, the SHA-256 of its bytes: each line a person touches keeps it (ADR 0048).
public struct NamedBankFile: Sendable, Equatable {
    public let file: PhraseBankFile
    public let hash: FormHash

    public init(file: PhraseBankFile, hash: FormHash) {
        self.file = file
        self.hash = hash
    }
}

/// The phrase bank as the current list names it (ADR 0048, section 4), for the lines of a CV. Its adapters are those of
/// `PhraseBanks`, so the page of the ready lines and the coach's search read the same files.
public protocol PhraseBankReading: Sendable {
    /// The usable file of each part of a market, one a part at most; none for a market the bank does not have. A file
    /// that cannot be read is the bank's to report, and is not among them.
    func namedFiles(of market: Market) async -> [NamedBankFile]
}

// MARK: - The lines offered

/// The ready lines of the bank for one CV and the person who writes it (#720). The lines are read from the current bank
/// at each call and never stored; the person's trade and answers are those kept beside the CV (`CoachRecord`).
public protocol ReadyLinesOffering: Sendable {
    /// - Parameters:
    ///   - cv: The CV, whose id picks the wordings, so two people do not read the same list.
    ///   - language: The language of the CV; nil for a CV that keeps none, which is taken as in the bank's.
    ///   - qualifications: The answers on the legal qualifications not kept beside the CV yet, true for one the
    ///     person holds and nil for an answer they took back: they count over what is kept there.
    func offer(
        for cv: CVID, in language: DocumentLanguage?, qualifications: [String: Bool?]
    ) async -> ReadyLinesOffer
    /// Keeps an answer beside the CV, in what is kept there now: the other answers stay, whoever gave them, since the
    /// coach and every window share them. A no is always kept, and is asked before the CV changes for it. Any other
    /// answer is asked once the CV is stored, and is kept only over the one it took the place of: a later one, given in
    /// another window, stays. So wherever the app is interrupted, what is kept is the stricter answer. An answer that
    /// cannot be kept throws, and the store logs why.
    func keep(_ answer: ChangedAnswer, for cv: CVID) async throws(CoachRecordFailure)
}

/// An answer the person changed on the page.
public struct ChangedAnswer: Sendable, Equatable {
    /// The qualification's token.
    public let qualification: String
    /// Whether they hold it; nil for an answer they took back.
    public let holds: Bool?
    /// The answer kept before it, nil when there was none.
    public let before: Bool?

    public init(qualification: String, holds: Bool?, before: Bool?) {
        self.qualification = qualification
        self.holds = holds
        self.before = before
    }
}

/// What the bank offers a person.
public enum ReadyLinesOffer: Sendable, Equatable {
    /// There are no lines for this CV: it was not made with the coach, its person's trade is not in the bank, or the
    /// lines are not offered in this build.
    case none
    /// The law asks a qualification for the person's trade, and they have not said yet whether they hold it: it is
    /// asked before any line is offered.
    case asks(qualification: String, trade: String)
    case lines(OfferedLines)
}

/// What the person answered on a legal qualification of their trade.
public struct QualificationAnswer: Sendable, Equatable {
    /// The qualification's token.
    public let qualification: String
    public let holds: Bool
    /// Whether the law asks it for the trade itself, and not only for some of its lines.
    public let isRequired: Bool
    /// The bank's name for it, which the coach writes among the skills of who holds it; nil when the bank has none.
    public let name: String?

    public init(qualification: String, holds: Bool, isRequired: Bool, name: String?) {
        self.qualification = qualification
        self.name = name
        self.holds = holds
        self.isRequired = isRequired
    }
}

/// What the bank offers a person: the skills to tick, as proposals no CV holds yet, and the phrases to read and copy
/// (ADR 0053).
public struct OfferedLines: Sendable, Equatable {
    /// The name of the trade the lines are of: the person's, or its close trade when they lack its qualification.
    public let trade: String
    /// Whether that is a close trade, because the person lacks the qualification of their own.
    public let isCloseTrade: Bool
    /// Whether the CV is in another language than the lines of its trade: none is offered then, and the answers and the
    /// lines `reserved` are told all the same, for the lines the CV has.
    public let isInAnotherLanguage: Bool
    /// What the person answered on the qualifications of their trade, here or in the coach: the one the law asks for
    /// the trade first.
    public let answered: [QualificationAnswer]
    /// The other qualifications of the trade the person has not answered on yet: a yes can offer more lines.
    public let unanswered: [String]
    /// The skills to tick: the curated ones, then the open ones, each once.
    public let skills: [LineProposal]
    /// Where each of `skills` comes from.
    public let sources: [LineID: ReadyLineSource]
    /// The phrases to read and copy, the most common first; none for a trade the bank has no curated phrase for.
    public let examples: [PhraseExample]
    /// The lines of the person's trade that are not offered, by the qualification they lack for them: the phrases too,
    /// which a CV may hold from when they were ticked.
    public let reserved: [String: Set<LineID>]

    public init(trade: String, isCloseTrade: Bool, isInAnotherLanguage: Bool, answered: [QualificationAnswer],
                unanswered: [String], skills: [LineProposal], sources: [LineID: ReadyLineSource],
                examples: [PhraseExample], reserved: [String: Set<LineID>]) {
        self.trade = trade
        self.isCloseTrade = isCloseTrade
        self.isInAnotherLanguage = isInAnotherLanguage
        self.answered = answered
        self.unanswered = unanswered
        self.skills = skills
        self.sources = sources
        self.examples = examples
        self.reserved = reserved
    }
}

/// A phrase of the profile or of a job's duties that shows the person how others of their trade write (ADR 0053): they
/// copy it and change it, and nothing ties a CV to it. It was written for the bank and needs nothing the app does not
/// know: no value of the person's is missing, and no qualification they did not say they hold.
public struct PhraseExample: Hashable, Sendable {
    public enum Place: Hashable, Sendable {
        case profile, duties
    }

    public let id: LineID
    /// The phrase, as it is copied.
    public let text: String
    public let place: Place

    public init(id: LineID, text: String, place: Place) {
        self.id = id
        self.text = text
        self.place = place
    }
}

/// Where a line of the bank comes from, for the words under it. Its address is never shown.
public struct ReadyLineSource: Hashable, Sendable {
    /// Whose words the line is, each with its own credit.
    public enum Origin: Hashable, Sendable {
        case esco, onet, rome, noc, nationalCareers, prestoCV
    }

    public let origin: Origin
    /// Whether the line was written for the bank, or comes from a public database as it is.
    public let isCurated: Bool
    public let isMachineTranslated: Bool

    public init(origin: Origin, isCurated: Bool, isMachineTranslated: Bool) {
        self.origin = origin
        self.isCurated = isCurated
        self.isMachineTranslated = isMachineTranslated
    }
}
