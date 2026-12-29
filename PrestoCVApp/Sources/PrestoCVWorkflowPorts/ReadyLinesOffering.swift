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

/// The phrase bank as the current list names it (ADR 0048, section 4).
public protocol PhraseBankReading: Sendable {
    /// The usable file of each part of a market, one a part at most; none for a market the bank does not have. A file
    /// that cannot be read is the bank's to report, and is not among them.
    func files(of market: Market) async -> [NamedBankFile]
}

// MARK: - The lines offered

/// The ready lines of the bank for one CV and the person who writes it (#720). Nothing is stored: the lines are read
/// from the current bank at each call.
public protocol ReadyLinesOffering: Sendable {
    /// - Parameters:
    ///   - cv: The CV, whose id picks the wordings, so two people do not read the same list.
    ///   - job: The job the duties are for; nil offers no duty.
    ///   - qualifications: What the person answered on the legal qualifications, true for one they hold, over what the
    ///     coach knows already.
    func offer(for cv: CVID, job: EntryID?, qualifications: [String: Bool]) async -> ReadyLinesOffer
}

/// What the bank offers a person.
public enum ReadyLinesOffer: Sendable, Equatable {
    /// The bank has no lines for the person's trade in their market.
    case none
    /// The law asks a qualification for the person's trade, and they have not said yet whether they hold it: it is
    /// asked before any line is offered.
    case asks(qualification: String, trade: String)
    case lines(OfferedLines)
}

/// The lines offered, as proposals no CV holds yet.
public struct OfferedLines: Sendable, Equatable {
    /// The name of the trade the lines are of: the person's, or its close trade when they lack its qualification.
    public let trade: String
    /// The legal qualification of the person's trade that they do not hold; nil when they may do it.
    public let missing: String?
    /// The other qualifications of the trade the person has not answered on yet: a yes can offer more lines.
    public let unanswered: [String]
    /// The curated lines, then the open ones, each once.
    public let lines: [LineProposal]
    /// Where each of `lines` comes from.
    public let sources: [LineID: ReadyLineSource]
    /// How many duties are left out because there is no job to put them in.
    public let dutiesWithoutAJob: Int
    /// The lines of the person's trade that are not offered because they lack a qualification.
    public let reserved: Set<LineID>

    public init(trade: String, missing: String?, unanswered: [String], lines: [LineProposal],
                sources: [LineID: ReadyLineSource], dutiesWithoutAJob: Int, reserved: Set<LineID>) {
        self.trade = trade
        self.missing = missing
        self.unanswered = unanswered
        self.lines = lines
        self.sources = sources
        self.dutiesWithoutAJob = dutiesWithoutAJob
        self.reserved = reserved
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
