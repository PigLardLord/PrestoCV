internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The corrected text of a card, with the words that changed: the port's types, by the names a view reads.
public typealias TextCorrection = PrestoCVWorkflowPorts.TextCorrection
public typealias WordChange = PrestoCVWorkflowPorts.WordChange

/// One card of the corrections' page: a text of the person's with what waits for them, or what they decided.
public struct CorrectionItem: Identifiable, Hashable, Sendable {
    /// The same card while the person decides, undoes and opens it again.
    public struct ID: Hashable, Sendable {
        let place: ValuePlace
        let line: Int
        /// A text completed or left as it is can then have a correction, on a card of its own after the first.
        let step: Int
        /// The step of a card whose text the CV no longer has: another text can be at its place.
        static let textGone = -1
    }

    /// Where the text is in the CV.
    public enum Place: Hashable, Sendable {
        case summary
        /// An entry of the experiences, the education or the certifications, by its company, school or issuer, or
        /// else by its own name.
        case entry(EditorSection, RowName)
    }

    public enum Standing: Hashable, Sendable {
        /// It seems cut off: the person completes it or leaves it as it is.
        case cutOff
        /// The correction beside it: the person uses it, changes it first, or keeps their text.
        case proposed(TextCorrection)
        case decided(CorrectionDecision)
    }

    public let id: ID
    public let place: Place
    /// The text as the person wrote it, before any decision.
    public let written: String
    public let standing: Standing
    /// Whether it waits for the person. A decision opened again does not: it holds until they decide otherwise.
    public let isToDecide: Bool
    /// The text and its decision when this card was made: an action holds only while the CV still has them.
    let text: OwnText

    /// Whether the CV had no such text when the page was opened: only the words typed for it are left.
    public var isTextGone: Bool { id.step == ID.textGone }
}

/// What the person decided on a text.
public struct CorrectionDecision: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case used
        /// Used after an edit of theirs.
        case edited
        case kept
        /// A text that seemed cut off, left as it is.
        case leftAsItIs
        /// A text that seemed cut off, completed.
        case completed
    }

    public let kind: Kind
    /// The text it left in the CV.
    public let text: String
    /// What the card offers with it.
    public let action: Action

    public enum Action: Hashable, Sendable {
        /// Made in this visit: it can be taken back (`CorrectionsViewModel.undo`).
        case undo
        /// Made in an earlier one: the card can be opened again (`CorrectionsViewModel.review`).
        case review
        /// Decided on again since, on the card after it.
        case none
    }
}

/// How many texts wait for the person.
public struct CorrectionCounts: Hashable, Sendable {
    public let corrections: Int
    /// The sentences that seem cut off, which are no corrections.
    public let cutOffs: Int

    public init(corrections: Int, cutOffs: Int) {
        self.corrections = corrections
        self.cutOffs = cutOffs
    }

    /// The number of the page, which counts both.
    public var toDecide: Int { corrections + cutOffs }
}

/// What the page says under its title.
public enum CorrectionsStatus: Hashable, Sendable {
    /// Nothing to decide yet, and texts still to look at.
    case checking
    case toDecide(Int)
    /// Everything was decided.
    case allDecided
    /// Nothing to correct, or no corrections on this device; the person need not know which.
    case nothing
}

/// Where the focus of VoiceOver goes after an action.
public enum CorrectionFocus: Hashable, Sendable {
    case item(CorrectionItem.ID)
    /// The page's title: nothing is left to decide.
    case title
}

/// Why an action changed nothing.
public enum CorrectionProblem: Hashable, Sendable {
    /// The person changed the text meanwhile: the card is of the text before.
    case textChanged
    /// The words are blank.
    case emptyText
    /// The CV has no room for it (`CVLimits`).
    case noRoom

    init(_ error: TextAnswerError) {
        switch error {
        case .textChanged: self = .textChanged
        case .emptyText: self = .emptyText
        case .noRoom: self = .noRoom
        }
    }
}

/// The field open on a card.
public struct CorrectionEditing: Hashable, Sendable {
    public let item: CorrectionItem
    /// What the person types.
    public var words: String
    /// What the field was opened with.
    private let opened: String
    /// Whether the person changed what the field was opened with.
    var isTyped: Bool { words != opened }
    /// Whether the field completes a text cut off; else it changes the correction.
    public var isCompleting: Bool { item.standing == .cutOff }
    /// Whether the text it was opened for is gone: its words can be copied, never used.
    public var isTextGone: Bool { item.isTextGone }
    /// Whether there is something to use: words, and other than the text that lacks its end, for a text still there.
    public var canBeUsed: Bool {
        !isTextGone && !words.isBlank && !(isCompleting && words.trimmed == item.text.text)
    }

    init(item: CorrectionItem, words: String) {
        self.item = item
        self.words = words
        opened = words
    }

    /// The same field on `item`.
    func moved(to item: CorrectionItem) -> CorrectionEditing {
        var moved = CorrectionEditing(item: item, words: opened)
        moved.words = words
        return moved
    }
}
