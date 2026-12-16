// MARK: - The whole CV of a trade

/// The whole CV of one trade for one market, in the form of schema version 1 (ADR 0036, amendment of 2026-11-29).
///
/// Every line is a typical line of the trade or a line that needs something the person stated. Nothing in it is a fact
/// about a person: the filler puts the person's answers into its slots, and leaves out what no answer supports.
public struct TradeCV: Sendable, Equatable {
    /// The only version of the form this package reads.
    public static let schemaVersion = 1

    public let trade: String
    public let market: Market
    /// The language of the wordings, as a language tag (`it`, `de`, `en`).
    public let language: String
    public let vocabulary: Vocabulary
    /// One entry for each band of seniority.
    public let summary: [SummaryBand]
    /// The lines that need something the person stated, and the typical lines of the role.
    public let roles: [Line]
    public let skills: [Line]
    /// Entries of the market's official lists, never a norm written in a line.
    public let norms: [NormRef]
    public let provenance: Provenance

    public init(
        trade: String, market: Market, language: String, vocabulary: Vocabulary, summary: [SummaryBand], roles: [Line],
        skills: [Line], norms: [NormRef], provenance: Provenance
    ) {
        self.trade = trade
        self.market = market
        self.language = language
        self.vocabulary = vocabulary
        self.summary = summary
        self.roles = roles
        self.skills = skills
        self.norms = norms
        self.provenance = provenance
    }
}

/// The seven markets of version 1.2.
public enum Market: String, Sendable, Equatable, CaseIterable, Encodable {
    case italy = "it-IT"
    case germany = "de-DE"
    case unitedKingdom = "en-GB"
    case ireland = "en-IE"
    case spain = "es-ES"
    case france = "fr-FR"
    case portugal = "pt-PT"
}

extension Market {
    /// The language tag the wordings of a market are written in.
    var languageTag: String {
        switch self {
        case .italy: "it"
        case .germany: "de"
        case .unitedKingdom, .ireland: "en"
        case .spain: "es"
        case .france: "fr"
        case .portugal: "pt"
        }
    }
}

/// A band of seniority. The summary has one entry for each.
public enum Band: String, Sendable, Equatable, CaseIterable {
    case junior
    case experienced
    case senior
}

/// Where a line comes from.
public enum Origin: String, Sendable, Equatable {
    case esco = "ESCO"
    case onet = "O*NET"
    case rome = "ROME"
    case model
    case written
}

/// The tokens a trade declares. A line may use only these: its slots in its wordings, the rest in its `requires`.
public struct Vocabulary: Sendable, Equatable {
    public let slots: [String]
    public let flags: [String]
    public let roles: [String]
    public let employerTypes: [String]

    public init(slots: [String], flags: [String], roles: [String], employerTypes: [String]) {
        self.slots = slots
        self.flags = flags
        self.roles = roles
        self.employerTypes = employerTypes
    }
}

/// The summary of one band of seniority. Each sentence needs three or more wordings, as every line does.
public struct SummaryBand: Sendable, Equatable {
    public let band: Band
    public let sentences: [Line]

    public init(band: Band, sentences: [Line]) {
        self.band = band
        self.sentences = sentences
    }
}

// MARK: - Lines

/// A line of the CV: its wordings, what an answer must state for it to be printed, and where it comes from.
public struct Line: Sendable, Equatable {
    public let id: String
    /// The wordings of the line, three or more for the check. The filler prints one of them, picked from the seed and
    /// the line's id.
    public let forms: [Forms]
    /// Every requirement must be met by the answers, or the line is left out.
    public let requires: [Requirement]
    public let origin: Origin
    /// The entry of the origin (an ESCO or O*NET address, a ROME code) or a note on who wrote the line.
    public let source: String

    public init(id: String, forms: [Forms], requires: [Requirement], origin: Origin, source: String) {
        self.id = id
        self.forms = forms
        self.requires = requires
        self.origin = origin
        self.source = source
    }
}

/// One wording of a line: a neutral one, or a masculine and a feminine one. `{slot}` marks where an answer goes.
public enum Forms: Sendable, Equatable {
    case neutral(String)
    case gendered(masculine: String, feminine: String)

    /// Every text of the wording.
    var texts: [String] {
        switch self {
        case .neutral(let text): [text]
        case .gendered(let masculine, let feminine): [masculine, feminine]
        }
    }
}

/// What an answer must state for a line to be printed: `flag:x`, `role:x` or `had:type`, negated by a leading `!`.
public struct Requirement: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable, CaseIterable {
        /// A flag the person set, such as holding a driving licence.
        case flag
        /// A role the person held.
        case role
        /// A type of employer the person had.
        case had
    }

    public let kind: Kind
    public let token: String
    public let negated: Bool

    public init(_ kind: Kind, _ token: String, negated: Bool) {
        self.kind = kind
        self.token = token
        self.negated = negated
    }

    /// The requirement as the form writes it, such as `!flag:licence`.
    public var written: String { (negated ? "!" : "") + kind.rawValue + ":" + token }
}

// MARK: - Norms and provenance

/// An entry of a market's official list of norms, named by the list, the entry's id and its title.
public struct NormRef: Sendable, Equatable, Encodable {
    public let list: String
    public let id: String
    public let title: String

    public init(list: String, id: String, title: String) {
        self.list = list
        self.id = id
        self.title = title
    }
}

/// How the CV was written: the version of the prompt, the date and a hash of the inputs.
public struct Provenance: Sendable, Equatable {
    public let promptVersion: String
    /// The day the CV was written, as `YYYY-MM-DD`.
    public let date: String
    public let inputsHash: String

    public init(promptVersion: String, date: String, inputsHash: String) {
        self.promptVersion = promptVersion
        self.date = date
        self.inputsHash = inputsHash
    }
}
