// MARK: - The whole CV of a trade

/// The whole CV of one trade for one market, in the form of schema version 2 (ADR 0036, amendment of 2026-11-29; #813).
///
/// Every line is a typical line of the trade or a line that needs something the person stated. Nothing in it is a fact
/// about a person: the filler puts the person's answers into its slots, and leaves out what no answer supports.
public struct TradeCV: Sendable, Equatable {
    /// The only version of the form this package reads. Version 1 is not read: only the pilot's two CVs were written in
    /// it, and they were rewritten in version 2.
    public static let schemaVersion = 2

    public let trade: String
    public let market: Market
    /// The language of the wordings, as a language tag (`it`, `de`, `en`).
    public let language: String
    /// The names of the trade in the market: the one a list of trades shows, and the others a search finds it by.
    public let names: TradeNames
    /// The name of the person's job at each employer type of the vocabulary where the market names that job otherwise
    /// than the trade, such as a babysitter for a nido educator who works for a family (#858); empty for a trade whose
    /// job has the trade's name wherever it is done. It names the job, never the CV: the title stays the trade's.
    public let roleNames: [String: RoleName]
    public let vocabulary: Vocabulary
    /// One entry for each band of seniority.
    public let summary: [SummaryBand]
    /// The lines that need something the person stated, and the typical lines of the role.
    public let roles: [Line]
    /// The skills of the trade, each a short name shown as a chip: a line with one neutral wording.
    public let skills: [Line]
    /// Entries of the market's official lists, never a norm written in a line.
    public let norms: [NormRef]
    public let provenance: Provenance

    public init(
        trade: String, market: Market, language: String, names: TradeNames, roleNames: [String: RoleName] = [:],
        vocabulary: Vocabulary, summary: [SummaryBand], roles: [Line], skills: [Line], norms: [NormRef],
        provenance: Provenance
    ) {
        self.trade = trade
        self.market = market
        self.language = language
        self.names = names
        self.roleNames = roleNames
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
    public var languageTag: String {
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

/// The names of a trade in its market.
public struct TradeNames: Sendable, Equatable {
    /// The name a list of trades shows, which does not assume a gender, such as "Cuoco/a".
    public let shown: String
    /// The trade's name for a man and for a woman, such as "Cuoco" and "Cuoca", which heads the CV of a person who gave
    /// a gender; nil where the language gives the trade one name for both.
    public let gendered: GenderedName?
    /// The trade's other names, which a search finds it by.
    public let aliases: [String]

    public init(shown: String, gendered: GenderedName? = nil, aliases: [String]) {
        self.shown = shown
        self.gendered = gendered
        self.aliases = aliases
    }

    /// The name a person's CV is headed by: the trade's name in their gender, or the shown name when they gave none or
    /// the trade's name has no gender (#507: a recruiter searches the trade's name, and a CV that never named it was
    /// never found).
    public func title(for gender: Gender?) -> String {
        GenderedName.name(of: gendered, shown: shown, for: gender)
    }
}

/// The name of a person's job at one kind of workplace, written as the trade's names are: the name a list shows, which
/// does not assume a gender, and, where the language gives the job a gender, the name for a man and for a woman (#858).
public struct RoleName: Sendable, Equatable {
    public let shown: String
    /// The job's name for a man and for a woman; nil where the language gives the job one name for both.
    public let gendered: GenderedName?

    public init(shown: String, gendered: GenderedName? = nil) {
        self.shown = shown
        self.gendered = gendered
    }

    /// The job's name in the person's gender, or the shown name when they gave none or the job's name has no gender.
    public func name(for gender: Gender?) -> String {
        GenderedName.name(of: gendered, shown: shown, for: gender)
    }
}

/// The name of a trade, or of a job, for a man and for a woman.
public struct GenderedName: Sendable, Equatable {
    public let masculine: String
    public let feminine: String

    public init(masculine: String, feminine: String) {
        self.masculine = masculine
        self.feminine = feminine
    }

    /// The name in `gender`, or `shown` when the person gave no gender or the name has none.
    static func name(of gendered: GenderedName?, shown: String, for gender: Gender?) -> String {
        switch (gender, gendered) {
        case (.masculine, let names?): names.masculine
        case (.feminine, let names?): names.feminine
        case (nil, _), (_, nil): shown
        }
    }
}

/// The tokens a trade declares. A line may use only these: its slots in its wordings, the rest in its `requires`, and
/// the trade's acronyms anywhere in a wording.
public struct Vocabulary: Sendable, Equatable {
    public let slots: [String]
    public let flags: [String]
    public let roles: [String]
    public let employerTypes: [String]
    /// The acronyms of the trade's techniques and norms, such as `PLC` or `HACCP`, each two to six capital letters:
    /// declared in the material and read by the owner with the CV, so that no brand passes for one.
    public let acronyms: [String]

    public init(slots: [String], flags: [String], roles: [String], employerTypes: [String], acronyms: [String]) {
        self.slots = slots
        self.flags = flags
        self.roles = roles
        self.employerTypes = employerTypes
        self.acronyms = acronyms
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

/// A line of the CV: its wordings, what an answer must state for it to be printed, whether it is the core of the trade,
/// and where it comes from.
public struct Line: Sendable, Equatable {
    public let id: String
    /// The wordings of the line: three or more for a summary sentence or a role, one neutral short name for a skill.
    /// The filler prints one of them, picked from the seed and the line's id.
    public let forms: [Forms]
    /// Every requirement must be met by the answers, or the line is left out.
    public let requires: [Requirement]
    /// A line of the core of the trade: when a section has more lines than it may print, the core is kept before the
    /// other typical lines.
    public let core: Bool
    public let origin: Origin
    /// The entry of the origin (an ESCO or O*NET address, a ROME code) or a note on who wrote the line.
    public let source: String

    public init(id: String, forms: [Forms], requires: [Requirement], core: Bool, origin: Origin, source: String) {
        self.id = id
        self.forms = forms
        self.requires = requires
        self.core = core
        self.origin = origin
        self.source = source
    }
}

/// One wording of a line: a neutral one, or a masculine and a feminine one. `{slot}` marks where an answer goes, and
/// `{slot|one|other}` a number answer followed by its noun, `one` after the number one and `other` after any other.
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

    /// Whether the wording is a masculine and feminine pair.
    var isGendered: Bool {
        if case .gendered = self { true } else { false }
    }
}

/// What an answer must state for a line to be printed: `flag:x`, `role:x`, `had:type`, `only:type` or `band:b`, negated
/// by a leading `!`.
public struct Requirement: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable, CaseIterable {
        /// A flag the person set, such as holding a driving licence.
        case flag
        /// A role the person held.
        case role
        /// A type of employer the person had.
        case had
        /// The person's one workplace: met when the employer types they gave are exactly this one (#864). `!only:type`
        /// is met by everyone else, a person with no workplace included, so that it leaves out of the general duties
        /// only a person whose single workplace narrows the work, such as a tyre shop for a mechanic.
        case only
        /// The person's band of seniority: `band:junior`, `band:experienced` or `band:senior`. A person with no band
        /// meets no band requirement, negated or not, so that `!band:junior` never reaches a person whose years are
        /// unknown.
        case band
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

/// An entry of a market's official list of norms, named by the list, the entry's id, its title and its short name, and
/// printed only to a person who meets its requirements.
public struct NormRef: Sendable, Equatable, Encodable {
    public let list: String
    public let id: String
    public let title: String
    /// The short citation the list gives, such as "D.Lgs. 81/2008", shown as a chip.
    public let name: String
    /// As a line's: a norm about a training or a licence is printed only to the person who stated it.
    public let requires: [Requirement]

    public init(list: String, id: String, title: String, name: String, requires: [Requirement]) {
        self.list = list
        self.id = id
        self.title = title
        self.name = name
        self.requires = requires
    }
}

/// A requirement is written as the form writes it, such as `!band:junior`.
extension Requirement: Encodable {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(written)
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
