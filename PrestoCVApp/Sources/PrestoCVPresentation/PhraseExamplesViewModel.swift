import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// Puts a text on the system's clipboard (#1070). The clipboard is the system's, so the app's platform layer does it,
/// as it gives the background time.
public protocol TextCopying: Sendable {
    @MainActor func copy(_ text: String)
}

/// An example phrase of the person's trade as its row shows it.
public struct ExampleRow: Hashable, Sendable, Identifiable {
    /// The field of the CV the phrase is an example for, where the row tells the person to paste it.
    public enum Field: Hashable, Sendable {
        case profile, description
    }

    public let id: ReadyLineID
    public let text: String
    public let field: Field
    /// Whether it is the phrase copied last.
    public let isCopied: Bool
}

/// The examples in one place: a few, until the person asks for all.
public struct ExampleList: Hashable, Sendable {
    public let rows: [ExampleRow]
    /// How many examples are not shown: never one alone, which takes the room of the button that would show it.
    public let more: Int
}

/// A copy the person made: each is another one, also of the same phrase.
public struct ExampleCopy: Hashable, Sendable {
    public let field: ExampleRow.Field
    let id: ReadyLineID
    let number: Int
}

/// The phrases of the profile and of the duties, which show the person how others of their trade write (ADR 0053): a
/// tap copies one, and the CV does not change. The page of the phrases shows them, and so does each job, beside its
/// description.
@MainActor
@Observable
public final class PhraseExamplesViewModel {
    /// Where examples show.
    public enum Place: Hashable, Sendable {
        /// The profile's, on the page of the phrases.
        case profile
        /// The duties', on the page of the phrases.
        case duties
        /// The duties', beside the description of the job in this row.
        case job(RowID)
    }

    /// The copy made last, which the app plays and says.
    public private(set) var lastCopy: ExampleCopy?

    private let editor: EditorViewModel
    private let clipboard: any TextCopying
    private var phrases: [PhraseExample] = []
    /// The places that show all their examples.
    private var whole: Set<Place> = []
    /// The jobs whose examples the person opened or closed in the form, or that were met there.
    private var opened: [RowID: Bool] = [:]

    public init(editor: EditorViewModel, clipboard: any TextCopying) {
        self.editor = editor
        self.clipboard = clipboard
    }

    /// Whether there is no example: the trade has no phrase written for it.
    public var isEmpty: Bool { phrases.isEmpty }

    /// The bank offers `phrases` now.
    func offer(_ phrases: [PhraseExample]) { self.phrases = phrases }

    /// The examples to show in `place`; nil when there is none.
    public func list(in place: Place) -> ExampleList? {
        let phrases = phrases.filter { $0.place == place.phrases }
        guard !phrases.isEmpty else { return nil }
        let shown = whole.contains(place) ? phrases[...] : phrases.firstShown(place.first)
        return ExampleList(rows: shown.map(row), more: phrases.count - shown.count)
    }

    public func showAll(in place: Place) { whole.insert(place) }

    /// Copies the phrase as it is. The CV does not change.
    public func copy(_ id: ReadyLineID) {
        guard let phrase = phrases.first(where: { $0.id == id.line }) else { return }
        clipboard.copy(phrase.text)
        lastCopy = ExampleCopy(field: row(phrase).field, id: id, number: (lastCopy?.number ?? 0) + 1)
    }

    private func row(_ phrase: PhraseExample) -> ExampleRow {
        let id = ReadyLineID(line: phrase.id)
        return ExampleRow(id: id, text: phrase.text, field: phrase.place == .profile ? .profile : .description,
                          isCopied: lastCopy?.id == id)
    }

    // MARK: - In the form

    /// Whether the examples of the job in `row` are open in the form.
    public func areOpen(for row: RowID) -> Bool { opened[row] ?? false }

    /// The person opens or closes them.
    public func setOpen(_ isOpen: Bool, for row: RowID) { opened[row] = isOpen }

    /// The form shows the job in `row`: its examples are open at first only when its description is empty, and then
    /// stay as they are while the person writes.
    public func jobAppeared(_ row: RowID) {
        guard opened[row] == nil, let job = editor.content.experiences.first(where: { $0.id == row }) else { return }
        opened[row] = job.description.allSatisfy(\.isWhitespace)
    }
}

private extension PhraseExamplesViewModel.Place {
    var phrases: PhraseExample.Place {
        switch self {
        case .profile: .profile
        case .duties, .job: .duties
        }
    }

    /// How many examples show at first.
    var first: Int {
        switch self {
        case .profile: 2
        case .duties, .job: 3
        }
    }
}
