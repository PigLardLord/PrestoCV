import TradeCVs

/// An invented person of a trade: what they answered, under a name that says it is made up.
public struct Person: Sendable, Equatable {
    public let id: String
    /// The trade whose CV the person is shown on.
    public let trade: String
    public let answers: TradeAnswers

    public init(id: String, trade: String, answers: TradeAnswers) {
        self.id = id
        self.trade = trade
        self.answers = answers
    }
}

/// What the second model judged of a line.
public enum VerdictKind: String, Sendable, Equatable, Codable {
    case fits
    case doubtful
    case wrong
}

/// The second model's verdict on one line of one person's CV: the CV is named by its trade and its market, the line by
/// its id and the place of its wording.
public struct Verdict: Sendable, Equatable, Codable {
    public let cv: String
    public let market: Market
    public let person: String
    public let line: String
    public let wording: Int
    public let verdict: VerdictKind
    public let reason: String

    public init(cv: String, market: Market, person: String, line: String, wording: Int, verdict: VerdictKind, reason: String) {
        self.cv = cv
        self.market = market
        self.person = person
        self.line = line
        self.wording = wording
        self.verdict = verdict
        self.reason = reason
    }
}

/// The marks of the owner on one shown line, as `labels.json` holds them. A line not marked yet has a `null` mark.
public struct LabelEntry: Sendable, Equatable, Codable {
    public let cv: String
    public let person: String
    public let line: String
    public let wording: Int
    /// `good` or `bad`, or nil while the owner has not marked the line.
    public let mark: String?
    public let correction: String
    public let note: String

    public init(cv: String, person: String, line: String, wording: Int, mark: String?, correction: String, note: String) {
        self.cv = cv
        self.person = person
        self.line = line
        self.wording = wording
        self.mark = mark
        self.correction = correction
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case cv, person, line, wording, mark, correction, note
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(cv, forKey: .cv)
        try container.encode(person, forKey: .person)
        try container.encode(line, forKey: .line)
        try container.encode(wording, forKey: .wording)
        try container.encode(mark, forKey: .mark)
        try container.encode(correction, forKey: .correction)
        try container.encode(note, forKey: .note)
    }
}
