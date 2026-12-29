internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// What the person chose to start the first CV: the argument of `FirstRunViewModel.start(_:)`.
public enum StartChoice: Hashable, Sendable {
    case example(ExampleChoice)
    /// The coach's questions: the screen turns them into the chat.
    case coach
    /// The person's own CV: the screen turns it into the import flow.
    case importCV
    /// The person's printed CV: the screen turns it into the import flow with the camera open.
    case scan
    case blank
}

/// What the start screen shows, in order: `FirstRunViewModel.entries`. Blank is always the last entry.
public enum StartEntry: Hashable, Sendable, Identifiable {
    /// The coach's questions, offered first in a build that offers them (#719).
    case coach
    /// The person's own CV, offered when the app has an import flow.
    case importCV
    /// The person's printed CV, scanned with the camera: offered right after the import, where the device's camera scans.
    case scan
    /// One entry that opens the examples, which the person then picks from.
    case examples([ExampleChoice])
    /// Why the examples are missing, shown where their entry would be.
    case examplesIssue(ExamplesIssue)
    case blank

    /// One identity per kind of entry, so the screen can list them.
    public var id: String {
        switch self {
        case .coach: "coach"
        case .importCV: "import"
        case .scan: "scan"
        case .examples: "examples"
        case .examplesIssue: "examples.issue"
        case .blank: "blank"
        }
    }

    /// The kind of row the entry is, which the screen dresses with its symbol and colour; nil for the reason the
    /// examples are missing, which stays a line of text.
    public var row: StartRow? {
        switch self {
        case .coach: .coach
        case .importCV: .importCV
        case .scan: .scan
        case .examples: .examples
        case .examplesIssue: nil
        case .blank: .blank
        }
    }
}

/// The kind of row of a way to start: the screen gives each kind its symbol, its tile and its words.
public enum StartRow: Hashable, Sendable {
    case coach
    case importCV
    case scan
    case examples
    case blank
}

/// An example CV the person can start from. Its title and summary are the example's own text.
public struct ExampleChoice: Hashable, Sendable {
    public let title: String
    /// The example's own summary, which tells two examples apart.
    public let summary: String
    let id: CVID

    /// The first sentence of the summary, which the row of the example shows: it tells two examples apart in a line or
    /// two. A sentence ends at a full stop, a question mark or an exclamation mark followed by a space or a line break,
    /// so the point of "4.5" or of a web address ends none. Nor does the full stop of an abbreviation (`isAbbreviation`),
    /// or a full stop before a small letter, which goes on with the sentence ("etc. on ships"): the six languages of the
    /// app start a sentence with a capital, so "etc." before a capital still ends one. A summary of one sentence is its
    /// own lead.
    public var lead: String {
        let text = Array(summary.trimmingWhitespace())
        for (index, character) in text.enumerated() where Self.sentenceEnds.contains(character) {
            let next = index + 1
            guard next < text.count, text[next].isWhitespace else { continue }
            if character == ".", Self.isAbbreviation(Self.word(endingBefore: index, in: text)) { continue }
            if character == ".", Self.startsWithSmallLetter(text, after: next) { continue }
            return String(text[...index])
        }
        return String(text)
    }

    private static let sentenceEnds: Set<Character> = [".", "?", "!"]

    /// The word in front of a full stop, back to the space before it.
    private static func word(endingBefore index: Int, in text: [Character]) -> [Character] {
        var start = index
        while start > 0, !text[start - 1].isWhitespace { start -= 1 }
        return Array(text[start..<index])
    }

    /// Whether the first character after the spaces from `index` on is a small letter.
    private static func startsWithSmallLetter(_ text: [Character], after index: Int) -> Bool {
        text[index...].first { !$0.isWhitespace }?.isLowercase ?? false
    }

    /// Whether a word before a full stop is an abbreviation, whose full stop ends no sentence: a single letter ("z. B."),
    /// a word with a full stop inside ("e.g."), or a capital and at most two small letters ("Sr.", "Ing."). A word in
    /// capitals ("UK") or a longer word ("Rome") ends its sentence.
    private static func isAbbreviation(_ word: [Character]) -> Bool {
        guard let first = word.first else { return false }
        if word.count == 1 { return first.isLetter }
        if word.contains(".") { return true }
        return word.count <= 3 && first.isUppercase && word.dropFirst().allSatisfy { $0.isLowercase }
    }
}

private extension String {
    /// The text without the spaces and line breaks around it.
    func trimmingWhitespace() -> Substring {
        let start = firstIndex { !$0.isWhitespace } ?? endIndex
        let end = lastIndex { !$0.isWhitespace }.map(index(after:)) ?? start
        return self[start..<end]
    }
}

/// Where a choice leads: a draft for the editor, or the import flow, which this view model does not run.
public enum StartDestination: Sendable {
    case draft(CVDraft)
    /// The coach's chat, which another view model runs.
    case coach
    case importCV
    /// The import flow with the camera open, to scan a printed CV.
    case scan
}

public enum FirstRunState: Hashable, Sendable {
    case loading
    /// The store holds nothing at all: no CV and no file with an issue.
    case firstRun
    case returning
    /// The store could not be read.
    case failed
}

/// Why the examples are missing.
public enum ExamplesIssue: Hashable, Sendable {
    case unavailable
    case failed
}

extension ExamplesIssue {
    init(_ failure: EditFailure) {
        switch failure {
        case .unavailable: self = .unavailable
        case .conflict, .deletedElsewhere, .tooLarge, .notEnoughContent, .textTooLong, .tooManyEntries, .cvTooLarge,
             .draftNotValid:
            self = .failed
        }
    }
}
