import TradeCVs

// MARK: - What each token of a trade is (coach analysis 3)

/// What a flag of a trade states. Both are asked as a yes or no; a legal qualification is a fact the person holds and is
/// never proposed (ADR 0036), a practice is work they do.
public enum FlagKind: Sendable, Equatable {
    case legalQualification
    case practice
}

/// How the answer of a slot is written.
public enum SlotKind: Sendable, Equatable {
    case text
    case number
    case year

    /// The kind of the question that asks the slot.
    var questionKind: QuestionKind {
        switch self {
        case .text: .open
        case .number: .number(Script.slotNumbers)
        case .year: .year
        }
    }
}

/// The slots every trade may declare, which the generic questions answer: the name, the years in the trade and the
/// latest employer.
public enum GenericSlot: String, Sendable, CaseIterable {
    case name
    case years
    case employer

    public var kind: SlotKind {
        switch self {
        case .name, .employer: .text
        case .years: .number
        }
    }
}

/// The metadata in code of the tokens a trade's form declares: whether a flag is a legal qualification or a practice,
/// and how a slot of the trade is answered. A form holds bare tokens and no question; a token with no metadata here is
/// not asked, so a new token needs its metadata and its catalog keys before its trade's CV ships.
public struct TokenKinds: Sendable, Equatable {
    public let flags: [String: FlagKind]
    /// The slots of a trade beyond the generic ones (`GenericSlot`).
    public let slots: [String: SlotKind]

    public init(flags: [String: FlagKind], slots: [String: SlotKind]) {
        self.flags = flags
        self.slots = slots
    }

    /// The tokens the coach can ask: the qualifications of the phrase bank's trades (#927), and the one practice of the
    /// pilot trades (#507), `plc`. None declares a slot of its own. A token keeps its meaning for ever (ADR 0048).
    public static let standard = TokenKinds(
        flags: [
            "adr": .legalQualification,
            "bls-d": .legalQualification,
            "ce-licence": .legalQualification,
            "cqc": .legalQualification,
            "crane": .legalQualification,
            "dm37-requirements": .legalQualification,
            "driving-licence": .legalQualification,
            "earthmoving": .legalQualification,
            "f-gas": .legalQualification,
            "f-gas-vehicles": .legalQualification,
            "family-assistant-qualification": .legalQualification,
            "forklift": .legalQualification,
            "haccp": .legalQualification,
            "hybrid-electric": .practice,
            "inspector": .legalQualification,
            "iso-9606-1": .legalQualification,
            "iso-9606-2": .legalQualification,
            "nido-qualification": .legalQualification,
            "nursing-degree": .legalQualification,
            "opi-registration": .legalQualification,
            "oss-qualification": .legalQualification,
            "paediatric-first-aid": .legalQualification,
            "pes-pav": .legalQualification,
            "plc": .practice,
            "safety-course": .legalQualification,
            "scaffolding": .legalQualification,
            "sommelier": .legalQualification,
            "tachograph-card": .legalQualification,
            "technical-manager": .legalQualification,
            "work-at-height": .legalQualification,
        ],
        slots: [:])
}

// MARK: - The band of seniority

/// The band of seniority from the years in the trade: a constant in code (coach analysis 5.2), which agrees with every
/// invented person of `Tools/TradeCVTool/Fixtures/people`.
public enum Seniority {
    /// Junior up to 2 years, experienced from 3 to 9, senior from 10.
    public static func band(forYears years: Int) -> Band {
        switch years {
        case ..<3: .junior
        case 3..<10: .experienced
        default: .senior
        }
    }
}
