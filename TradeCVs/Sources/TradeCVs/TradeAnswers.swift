import Foundation

// MARK: - What the person stated

/// The grammatical gender a person chose for the wordings about them.
public enum Gender: String, Sendable, Equatable, CaseIterable, Decodable {
    case masculine
    case feminine
}

/// What one person stated: the only source of what the filler prints beyond the trade's typical lines.
public struct TradeAnswers: Sendable, Equatable {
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
        gender: Gender?, band: Band?, slots: [String: String], flags: Set<String>, roles: Set<String>,
        employerTypes: Set<String>, goals: [String], qualities: [String]
    ) {
        self.gender = gender
        self.band = band
        self.slots = slots
        self.flags = flags
        self.roles = roles
        self.employerTypes = employerTypes
        self.goals = goals
        self.qualities = qualities
    }

    /// Reads answers as JSON: every key may be left out, an unknown key fails.
    public static func decoded(from json: Data) throws(FormError) -> TradeAnswers {
        try strictlyDecoded(TradeAnswers.self, from: json)
    }
}

extension TradeAnswers: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case gender, band, slots, flags, roles, employerTypes, goals, qualities
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        self.init(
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
