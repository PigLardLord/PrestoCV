/// How a notice stands, as a code the view draws (#702): the colour of the tile at the head of its card, and the word
/// VoiceOver reads before the notice's own words. The view model that raises a notice names its tone, so that a notice
/// keeps its meaning wherever it shows.
public enum NoticeTone: Hashable, Sendable {
    /// Something went wrong: a text, a CV or the list is not where the person left it, and the notice says what to do.
    case problem
    /// It worked, and a part is missing or out of date.
    case warning
}

extension ListNotice {
    /// A change was saved while the list could not be read again: the rows may be out of date. The others failed.
    public var tone: NoticeTone {
        switch self {
        case .stale: .warning
        case .failed, .unreadable, .rowFailure: .problem
        }
    }
}

extension SaveStatus {
    /// The tone of the notice above the form, for a status that keeps the person in the editor (`blocksLeaving`): the
    /// text cannot be stored as it is. Nil for a status that shows no notice.
    public var noticeTone: NoticeTone? {
        blocksLeaving ? .problem : nil
    }
}

extension KeptNotice {
    /// The text of an editor the person left is not stored, whatever kept it.
    public var tone: NoticeTone { .problem }
}

extension LegacyImportNotice {
    /// Old CVs the import left out, while the others came in; or an import that did not run at all.
    public var tone: NoticeTone {
        switch self {
        case .notImported: .warning
        case .didNotRun: .problem
        }
    }
}
