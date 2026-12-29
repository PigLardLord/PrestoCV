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
    /// The person's own texts left out because they seem cut off. They leave the CV when the proposal is used, and only
    /// its undo brings them back: the screen shows them before that, beside `text`.
    public var leftOut: [String] { profile.leftOut }

    let profile: ComposedProfile
    /// `EditorViewModel.reloads` when it was composed.
    let reloads: Int
}

/// What the person decided on a proposal, while it can be undone.
public enum ProfileDecision: Hashable, Sendable {
    /// The proposal is the CV's profile.
    case used
    /// The CV's profile stays as it is.
    case kept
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
