internal import PrestoCVDomain

/// The profile proposed beside the one the CV has, for the screen that shows the two (#993).
public struct ProfileProposal: Hashable, Sendable {
    /// A sentence of the proposal and where it comes from.
    public struct Sentence: Hashable, Sendable {
        public let text: String
        public let source: Source
    }

    public enum Source: Hashable, Sendable {
        /// A ready line the person ticked.
        case tickedLine
        /// The qualities they chose or wrote.
        case qualities
        /// Their answer to a question of the coach.
        case answer(Question)
        /// Another text the CV's profile has.
        case text
    }

    /// The question an answer was given to, for the view to word it.
    public enum Question: Hashable, Sendable {
        case years, aboutThem
    }

    public var text: String { profile.text }
    /// The CV's profile now; nil when it has none, and then there is no text of the person's to keep.
    public var current: String? { profile.replaced.isEmpty ? nil : profile.replaced }
    public var sentences: [Sentence] {
        profile.sentences.map { Sentence(text: $0.text, source: Source($0.source)) }
    }
    /// The person's own texts left out because they seem cut off. They leave the CV when the proposal is used, until it
    /// is taken back: the screen says how many they are, under `current`, which has them.
    public var leftOut: [String] { profile.leftOut }

    let profile: ComposedProfile
    /// `EditorViewModel.reloads` when it was composed.
    let reloads: Int
}

/// What the person decided on a proposal.
public struct ProfileDecision: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// The proposal is the CV's profile.
        case used
        /// Used after an edit of theirs.
        case edited
        /// The CV's profile stays as it is.
        case kept
        /// The same, for a CV with none.
        case leftEmpty
    }

    public enum Action: Hashable, Sendable {
        /// It can be taken back (`ProfileProposalViewModel.undo()`).
        case undo
        /// Made in an earlier visit: it can be opened again (`ProfileProposalViewModel.review()`).
        case review
    }

    public let kind: Kind
    /// The CV's profile now.
    public let text: String
    public let action: Action
}

/// A used profile opened again (`ProfileProposalViewModel.review()`), to stay with it or to go back.
public struct ProfileReview: Hashable, Sendable {
    /// The CV's profile now.
    public let text: String
    /// The text it took the place of; nil when the CV had none.
    public let before: String?
    /// Whether the text is of the person's words.
    public let isEdited: Bool
}

/// The field open on a proposal.
public struct ProfileEditing: Hashable, Sendable {
    let proposal: ProfileProposal
    /// What the person types.
    public var words: String
    public var canBeUsed: Bool { !words.isBlank }
    /// The CV's profile it takes the place of; nil when the CV has none.
    public var current: String? { proposal.current }
}

/// Where the focus of VoiceOver goes after an action.
public enum ProfileFocus: Hashable, Sendable {
    case proposal
    /// The page's title: nothing is left to decide.
    case title
}

private extension ProfileProposal.Source {
    init(_ source: ProfileSentence.Source) {
        self = switch source {
        case .line: .tickedLine
        case .years: .answer(.years)
        case .qualities: .qualities
        case .answer: .answer(.aboutThem)
        case .text: .text
        }
    }
}
