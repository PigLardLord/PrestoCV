// The codes of the import screen (#396): where the import stands, why it gave no draft, and where its text came from.
// Codes, not sentences: the view chooses the words (R13). Contents and allowed imports: docs/architecture/modules.md.

/// Where the import stands.
public enum ImportStatus: Hashable, Sendable {
    case idle
    case importing
    /// The import gave no draft; the text typed is kept.
    case failed(ImportProblem)
    /// The draft is in `ImportViewModel.result`, until the editor opened it.
    case ready
}

/// Why an import gave no draft: one for each reason the import port gives. A cancelled import is none of them.
public enum ImportProblem: Hashable, Sendable, CaseIterable {
    /// No text at all.
    case empty
    case tooLarge
    case tooManyPages
    /// A PDF that needs a password.
    case encrypted
    /// The text or the PDF cannot be read.
    case unreadable
    /// A PDF in which no text could be read, also by recognising its pages, such as a blank scan: the person can choose a
    /// sharper copy, or paste its text instead.
    case noText
    /// The file the person chose could not be read.
    case fileNotRead
    /// A ZIP with none of the files of LinkedIn's data archive: the person chose another ZIP.
    case notLinkedIn
    /// LinkedIn's archive could not be read: damaged, cut, or locked with a password. It can be downloaded again.
    case archiveUnreadable
    /// LinkedIn's archive is larger than the import reads: the first email's archive is smaller.
    case archiveTooLarge
    /// A camera scan in which no text could be read, such as blank pages (#167).
    case scanEmpty
    /// A camera scan of more pages than a CV has.
    case scanTooManyPages
    /// A camera scan larger than the import reads, in bytes: fewer pages make it smaller.
    case scanTooLarge
    /// The camera stopped before it handed over any page: nothing was imported.
    case scanFailed
    /// The pages saved could not be made into a document, or the document could not be read: nothing was imported.
    case scanUnreadable
    /// The person does not let the app use the camera: the app's page in Settings can allow it.
    case cameraDenied
    /// The device turns the camera off for the app (Screen Time, or a profile), which its page in Settings cannot undo.
    case cameraRestricted

    /// Whether the alert also offers Contact Support (#680): where the app may be at fault, as a PDF or a scan that gave no
    /// text or could not be read, a camera that stopped or a file that could not be opened. Not where the message says
    /// what to do instead: a text too short, a CV over the limits, a password, or the camera not allowed. Named one by one.
    public var offersSupport: Bool {
        switch self {
        case .noText, .unreadable, .scanEmpty, .scanUnreadable, .scanFailed, .fileNotRead, .archiveUnreadable: true
        case .empty, .tooLarge, .tooManyPages, .encrypted, .scanTooManyPages, .scanTooLarge, .cameraDenied,
             .cameraRestricted, .notLinkedIn, .archiveTooLarge:
            false
        }
    }

    /// Whether the alert offers to scan again, with the camera open at once (#916): for each problem of a scan, whose
    /// message says to try again. Not for a camera the app may not use, which another scan cannot open.
    public var offersAnotherScan: Bool {
        switch self {
        case .scanEmpty, .scanTooManyPages, .scanTooLarge, .scanFailed, .scanUnreadable: true
        case .empty, .tooLarge, .tooManyPages, .encrypted, .unreadable, .noText, .fileNotRead, .cameraDenied,
             .cameraRestricted, .notLinkedIn, .archiveUnreadable, .archiveTooLarge:
            false
        }
    }

    /// Whether the CV that failed is kept for the person to attach to a mail to support, from `source`: only for a scan or
    /// a PDF that gave no text or could not be read. Never for a pasted text, which is the person's own, and never for
    /// LinkedIn's archive, which holds far more than a CV.
    func keepsCV(from source: ImportSource) -> Bool {
        switch source {
        case .scan, .file:
            switch self {
            case .noText, .unreadable, .scanEmpty, .scanUnreadable: true
            case .empty, .tooLarge, .tooManyPages, .encrypted, .fileNotRead, .scanTooManyPages, .scanTooLarge, .scanFailed,
                 .cameraDenied, .cameraRestricted, .notLinkedIn, .archiveUnreadable, .archiveTooLarge:
                false
            }
        case .pasted, .linkedIn: false
        }
    }

    /// Whether the alert offers to open the app's page in Settings, where the problem can be undone.
    public var opensSettings: Bool { self == .cameraDenied }

    /// Whether closing the alert goes back to the text, which takes the keyboard: true for a problem of a text or a PDF,
    /// whose words say to paste the text or choose another PDF. A scan's or the camera's says to scan again or to go to
    /// Settings, which is no work on the text.
    public var returnsToText: Bool {
        switch self {
        case .empty, .tooLarge, .tooManyPages, .encrypted, .unreadable, .noText, .fileNotRead: true
        case .notLinkedIn, .archiveUnreadable, .archiveTooLarge, .scanEmpty, .scanTooManyPages, .scanTooLarge, .scanFailed, .scanUnreadable, .cameraDenied, .cameraRestricted:
            false
        }
    }
}

/// Where the text of an import came from: typed or pasted, a PDF, from a file or the clipboard, or the pages of a camera
/// scan.
public enum ImportSource: Hashable, Sendable {
    case pasted
    case file
    case scan
    /// The ZIP of LinkedIn's data archive, from a file.
    case linkedIn
}
