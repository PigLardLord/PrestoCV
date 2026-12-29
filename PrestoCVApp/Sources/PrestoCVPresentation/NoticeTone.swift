/// How a notice stands, as a code the view draws (#702): the colour of the tile at the head of its card, and the word
/// VoiceOver reads before the notice's own words. The view model that raises a notice names its tone, so that a notice
/// keeps its meaning wherever it shows.
public enum NoticeTone: Hashable, Sendable {
    /// Something went wrong: a text, a CV or the list is not where the person left it, and the notice says what to do.
    case problem
    /// It worked, and a part is missing or out of date.
    case warning
    /// A fact the person should know, with nothing wrong, such as what a record holds or that a mail went to Mail.
    case information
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

extension CoachReminder {
    /// Questions left halfway are a fact to know; answers that could not be deleted or read are a problem.
    public var tone: NoticeTone {
        switch self {
        case .halfway: .information
        case .notDeleted, .unreadable: .problem
        }
    }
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

extension LicencesState {
    /// The licences could not be read: a problem, with Try again. Nil for a list that loads or is shown.
    public var noticeTone: NoticeTone? {
        switch self {
        case .failed: .problem
        case .loading, .loaded: nil
        }
    }
}

extension DiagnosticsState {
    /// What the summary holds and where it stays: a fact to know, over the runs and over none. Nil while the screen
    /// loads, which shows no notice.
    public var noticeTone: NoticeTone? {
        switch self {
        case .empty, .listed: .information
        case .loading: nil
        }
    }
}

extension ExportStatus {
    /// No design can print the PDF: a problem, with Try again. Nil for every other status, which shows a plain line or
    /// nothing.
    public var noticeTone: NoticeTone? {
        switch self {
        case .designsUnavailable: .problem
        case .idle, .exporting, .done, .truncated, .notReady, .unsupportedLanguage, .invalid, .incomplete,
             .textNotVisible, .failed:
            nil
        }
    }
}

extension SupportNotice {
    /// A mail handed to Mail is a fact to know; a mail that could not be prepared, or a share that did not go through,
    /// is a problem.
    public var tone: NoticeTone {
        switch kind {
        case .mailSent: .information
        case .mailFailed, .shareFailed: .problem
        }
    }
}

extension TipAttempt {
    /// A purchase that waits for an approval is a fact to know; one that failed, or that could not reach the store, is
    /// a problem. Nil while nothing has gone out of the ordinary: the thanks carry their own mark.
    public var noticeTone: NoticeTone? {
        switch self {
        case .pending: .information
        case .failed, .unreachable: .problem
        case .idle, .buying, .thanked: nil
        }
    }
}

extension TipUnavailability {
    /// A device where purchases are switched off has nothing wrong; the other reasons are problems, with Try again.
    public var tone: NoticeTone {
        switch self {
        case .notAllowed: .information
        case .unreachable, .noOffers, .failed: .problem
        }
    }
}
