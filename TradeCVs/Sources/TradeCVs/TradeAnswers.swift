import Foundation

// MARK: - What the person stated

/// The grammatical gender a person chose for the wordings about them.
public enum Gender: String, Sendable, Equatable, CaseIterable {
    case masculine
    case feminine
}

/// What one person stated: the only source of what the filler prints beyond the trade's typical lines.
public struct TradeAnswers: Sendable, Equatable {
    /// The trade the person picked, spelled as `TradeCV.trade`: the only thing that says whose CV this is.
    public let trade: String
    /// No gender given: only neutral wordings are printed.
    public let gender: Gender?
    /// No band given: the summary stays empty.
    public let band: Band?
    /// The value of each slot the person answered, by the slot's name.
    public let slots: [String: String]
    public let flags: Set<String>
    public let roles: Set<String>
    public let employerTypes: Set<String>
    /// The person's own goals and qualities, printed as given: the form has none.
    public let goals: [String]
    public let qualities: [String]

    public init(
        trade: String, gender: Gender?, band: Band?, slots: [String: String], flags: Set<String>, roles: Set<String>,
        employerTypes: Set<String>, goals: [String], qualities: [String]
    ) {
        self.trade = trade
        self.gender = gender
        self.band = band
        self.slots = slots
        self.flags = flags
        self.roles = roles
        self.employerTypes = employerTypes
        self.goals = goals
        self.qualities = qualities
    }

    /// What the person answered that the trade's form does not declare: a slot, a flag, a role or an employer type
    /// that is none of the vocabulary's, each named by its kind and sorted. A diagnostic only: it says which answers
    /// the CV's lines cannot use, never whose CV this is (`trade` does), and it changes nothing that `fill` prints.
    public func outside(_ vocabulary: Vocabulary) -> [String] {
        let slots = self.slots.keys.filter { !vocabulary.slots.contains($0) }.map { "slot " + $0 }
        let flags = self.flags.filter { !vocabulary.flags.contains($0) }.map { "flag " + $0 }
        let roles = self.roles.filter { !vocabulary.roles.contains($0) }.map { "role " + $0 }
        let employers = employerTypes.filter { !vocabulary.employerTypes.contains($0) }.map { "employer " + $0 }
        return (slots + flags + roles + employers).sorted()
    }

    /// Reads answers as JSON: the trade is required, every other key may be left out, an unknown key fails.
    public static func decoded(from json: Data) throws(FormError) -> TradeAnswers {
        try strictlyDecoded(TradeAnswers.self, from: json)
    }
}

extension TradeAnswers: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case trade, gender, band, slots, flags, roles, employerTypes, goals, qualities
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let trade = try container.decode(String.self, forKey: .trade)
        guard !trade.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .trade, in: container, debugDescription: "the trade is blank")
        }
        self.init(
            trade: trade,
            gender: try container.decodeIfPresent(Gender.self, forKey: .gender),
            band: try container.decodeIfPresent(Band.self, forKey: .band),
            slots: try container.decodeIfPresent([String: String].self, forKey: .slots) ?? [:],
            flags: try container.decodeIfPresent(Set<String>.self, forKey: .flags) ?? [],
            roles: try container.decodeIfPresent(Set<String>.self, forKey: .roles) ?? [],
            employerTypes: try container.decodeIfPresent(Set<String>.self, forKey: .employerTypes) ?? [],
            goals: try container.decodeIfPresent([String].self, forKey: .goals) ?? [],
            qualities: try container.decodeIfPresent([String].self, forKey: .qualities) ?? []
        )
    }
}
