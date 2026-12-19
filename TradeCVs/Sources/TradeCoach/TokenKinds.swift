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

    /// The tokens of the bundled trades. The pilot trades (#507) declare four flags and no slot of their own.
    public static let standard = TokenKinds(
        flags: [
            "driving-licence": .legalQualification,
            "haccp": .legalQualification,
            "plc": .practice,
            "work-at-height": .practice,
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
