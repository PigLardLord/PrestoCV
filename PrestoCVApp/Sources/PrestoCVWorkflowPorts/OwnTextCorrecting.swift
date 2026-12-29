import PrestoCVDomain

/// Finds what to propose on the texts a person wrote (ADR 0047, #993): a corrected spelling and grammar, one text at a
/// time, on this device, and the end that a sentence seems to lack. Nothing here changes the CV.
public protocol OwnTextCorrecting: Sendable {
    /// Whether `text` seems cut off. The rule is code's, so it holds on every device; never in a language it does not
    /// know. `language` is the CV's; nil when it says none.
    func isCutOff(_ text: String, in language: DocumentLanguage?) -> Bool

    /// The language the texts of a CV in `language` are corrected in, the same one for a CV that says none and for the
    /// same CV once it says it; nil when there are no corrections in it.
    func correctionLanguage(for language: DocumentLanguage?) -> DocumentLanguage?

    /// The correction of `text`, one line of the person's. Only the text and its language are given to the model.
    /// - Parameter isEndMeant: The person was told that the text seems cut off, and left it as it is.
    func correction(
        of text: String, in language: DocumentLanguage?, isEndMeant: Bool
    ) async throws(CancellationError) -> CorrectionAnswer

    /// The words that differ between `written` and a `proposal` made before, to show an old decision again.
    func correction(from written: String, to proposal: String) async -> TextCorrection
}

/// What came of asking for one correction. None of these is an error for the person: with no proposal the page has
/// nothing on that text.
public enum CorrectionAnswer: Hashable, Sendable {
    case proposal(TextCorrection)
    /// Nothing to correct, or a language with no corrections.
    case nothing
    /// The model refused, failed or took too long, or its text did not pass the check.
    case failed
    /// This device has no model, or not yet: asking for the next text would give the same.
    case unavailable
}

/// A corrected text beside the one the person wrote.
public struct TextCorrection: Hashable, Sendable {
    public let text: String
    /// What changed, in the order of the text.
    public let changes: [WordChange]

    public init(text: String, changes: [WordChange]) {
        self.text = text
        self.changes = changes
    }
}

/// One place where a corrected text differs from the person's.
public struct WordChange: Hashable, Sendable {
    /// What VoiceOver says of it: two spellings can sound alike.
    public enum Kind: Hashable, Sendable {
        case accentAdded
        case capital
        case fullStopAdded
        case commaAdded
        /// Any other change of a word or of a few together.
        case becomes(written: String, proposed: String)
        case added(String)
        case removed(String)
    }

    /// At least one; more when one word changed in ways each with its own name, as "citta" to "Città.".
    public let kinds: [Kind]
    /// Where to mark the corrected text: the changed words, or the two beside a word taken away.
    public let marks: [Range<String.Index>]

    public init(kinds: [Kind], marks: [Range<String.Index>]) {
        self.kinds = kinds
        self.marks = marks
    }
}
