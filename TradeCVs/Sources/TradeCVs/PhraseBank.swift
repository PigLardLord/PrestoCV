// MARK: - A file of the phrase bank

/// The ready lines of one market and part (ADR 0047, ADR 0048): the trades with the lines each one offers. The person
/// chooses the lines and a tick is their statement, so a line has one condition at most, a legal qualification.
public struct PhraseBankFile: Sendable, Equatable {
    /// The only schema of the file this package reads.
    public static let schema = 1
    /// The builds a file may ask for: the whole numbers that JSON carries exactly.
    public static let minimumBuilds = 1...9_007_199_254_740_991

    public let market: Market
    public let part: Part
    /// The lowest app build that may use the file.
    public let minimumBuild: Int
    public let trades: [BankTrade]
    /// How a CV of the market writes a legal qualification the person holds, by its token. One with no name here is
    /// asked about all the same, and nothing is printed for it.
    public let qualificationNames: [String: String]

    /// The two layers of the bank.
    public enum Part: String, Sendable, Equatable, CaseIterable {
        /// Lines written for the bank, which the app offers first.
        case curated
        /// Lines of the public occupation databases.
        case open
    }

    init(
        market: Market, part: Part, minimumBuild: Int, trades: [BankTrade], qualificationNames: [String: String]
    ) {
        self.market = market
        self.part = part
        self.minimumBuild = minimumBuild
        self.trades = trades
        self.qualificationNames = qualificationNames
    }
}

/// A trade a person finds by its names, with the lines it offers.
public struct BankTrade: Sendable, Equatable {
    public let id: String
    public let names: TradeNames
    /// The ESCO occupations the trade is, as their addresses: a curated trade and an open one with an occupation in
    /// common are one trade for the person who searches.
    public let occupations: [String]
    /// The legal qualification without which nobody may do the trade in the market; nil for a trade open to all.
    public let needs: String?
    /// The trade of the same file offered to a person who does not hold `needs`.
    public let closeTrade: String?
    /// The legal qualifications the coach may ask for. None is ever a line: a yes is the person's own answer.
    public let qualifications: [String]
    /// The lines in the order they are shown, the most common first.
    let lines: [BankLine]

    /// The ids of its lines, in their order.
    public var lineIDs: [String] { lines.map(\.id) }

    /// The tokens of the gaps of its lines, whatever they need.
    public var gaps: Set<String> { lines.reduce(into: []) { $0.formUnion($1.gaps) } }

    /// Whether who holds the qualifications `held` may do the trade.
    func isOpen(to held: Set<String>) -> Bool { needs.map(held.contains) ?? true }

    /// The lines to offer a person who holds the qualifications `held`, given the gaps `gaps` the app knows how to ask
    /// for. A line with any other gap is left out alone, and a qualification the app does not know is never in `held`,
    /// so what needs it stays hidden.
    public func lines(holding held: Set<String>, knowing gaps: Set<String>) -> [BankLine] {
        guard isOpen(to: held) else { return [] }
        return lines.filter { line in
            line.isOpen(to: held) && line.gaps.isSubset(of: gaps)
        }
    }
}

/// A ready line of the bank.
public struct BankLine: Sendable, Equatable {
    /// The place of a line in the CV.
    public enum Section: String, Sendable, Equatable, CaseIterable {
        case profile, duty, skill
    }

    public let id: String
    public let section: Section
    /// One to three wordings that assume no gender; `{gap}` marks a value of the person, and `{gap|one|other}` a number
    /// followed by its noun.
    public let texts: [String]
    /// The wordings for a person who picked the trade's name for a man or for a woman; empty for most lines.
    public let gendered: [GenderedName]
    /// The legal qualification without which the line is not offered.
    public let needs: String?
    /// Whether a machine translated the line from its source.
    public let machine: Bool
    public let origin: BankOrigin
    /// The entry the line comes from, as `origin` writes it.
    public let source: String

    /// Whether who holds the qualifications `held` may be offered the line.
    func isOpen(to held: Set<String>) -> Bool { needs.map(held.contains) ?? true }

    /// The tokens of the gaps of every wording.
    var gaps: Set<String> {
        Set((texts + gendered.flatMap { [$0.masculine, $0.feminine] }).flatMap(SlotText.slots(of:)))
    }
}

/// Where a line of the bank comes from, read from how its source is written. Each origin has its own credit.
public enum BankOrigin: Sendable, Equatable {
    /// The address of an occupation or a skill of ESCO.
    case esco
    /// An O*NET occupation code.
    case onet
    /// A code of the French ROME.
    case rome
    /// A unit group of Canada's National Occupational Classification.
    case noc
    /// The name of a job profile of the British National Careers Service, after `ncs:`, so that a mistyped source of
    /// another origin is never read as one.
    case nationalCareers
    /// Written for the bank: the source is `prestocv`.
    case prestoCV

    /// The origin that writes its entries as `source`, or nil when none does. No source has two origins, and each
    /// is one short line of ASCII.
    init?(source: String) {
        if source == "prestocv" {
            self = .prestoCV
        } else if Self.isOccupation(source) || BankText.isUUID(source, after: "http://data.europa.eu/esco/skill/") {
            self = .esco
        } else if BankText.matches(source, "00-0000.00") {
            self = .onet
        } else if BankText.matches(source, "A0000") {
            self = .rome
        } else if BankText.matches(source, "00000") {
            self = .noc
        } else if source.hasPrefix("ncs:"), BankText.isIdentifier(String(source.dropFirst(4))) {
            self = .nationalCareers
        } else {
            return nil
        }
    }

    /// Whether `address` is the address of an occupation of ESCO.
    static func isOccupation(_ address: String) -> Bool {
        BankText.isUUID(address, after: "http://data.europa.eu/esco/occupation/")
    }
}
