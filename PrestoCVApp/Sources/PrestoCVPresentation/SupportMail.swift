import Foundation
import PrestoCVWorkflowPorts

/// The mail to support with the support file attached (#621, ADR 0043), from the moment its copy of the file is written
/// until the system's composer is done with it. The platform presents it (`mailPresentation`): the composer of MessageUI
/// on iPhone and iPad, which attaches `attachment.data`, and on a Mac the mail app through the Compose Email service,
/// which attaches the file at `attachment.url`. The person can remove the attachment there before they send. The
/// presenter holds the mail until it calls `end`, and the copy goes then, or when the mail goes, whichever comes first.
@MainActor
public final class SupportMail: Identifiable {
    /// The support address, the only recipient
    public let recipient: String
    /// The subject, with the app's version and build, in the language the app shows
    public let subject: String
    /// What the mail attaches, in order: the support file as the screen showed it when the person asked for the mail, then,
    /// when the person chose it, the PDF of their CV (#680)
    public let attachments: [SupportAttachment]
    /// The support file, which is always the first attachment
    public var attachment: SupportAttachment { attachments[0] }
    private let copy: SupportCopy
    /// The screen the mail was asked from; it is told how the mail ended while it is there
    private weak var screen: SupportViewModel?
    /// How the composer ended, from the moment it began to close until `end` publishes it
    private var finished: SupportMailResult?
    /// Whether a presenter took the mail to show it (`presented`)
    private(set) var isTaken = false

    init(recipient: String, subject: String, text: String, copy: SupportCopy, cv: Data? = nil, screen: SupportViewModel) {
        self.recipient = recipient
        self.subject = subject
        var attached = [
            SupportAttachment(
                fileName: copy.files[0].url.lastPathComponent, data: Data(text.utf8), url: copy.files[0].url,
                mimeType: "text/plain"
            ),
        ]
        if let cv {
            attached.append(
                SupportAttachment(
                    fileName: copy.files[1].url.lastPathComponent, data: cv, url: copy.files[1].url,
                    mimeType: "application/pdf"
                )
            )
        }
        attachments = attached
        self.copy = copy
        self.screen = screen
    }

    /// The presenter is about to show the composer: false when the mail ended already, as when the screen was left before the
    /// presenter ran, and nothing may then be shown; else the mail is taken, and keeps its copy until `end`. The presenter
    /// calls it right before it shows the composer.
    public func presented() -> Bool {
        guard !copy.isRemoved else { return false }
        isTaken = true
        return true
    }

    /// The screen was left before a presenter took the mail: the copy goes, and nothing is told, as the screen is gone.
    func discard() {
        _ = copy.remove()
    }

    /// The composer began to close with `result`: the screen no longer shows the mail as open, and tells nothing yet, so
    /// that what it tells does not come while the screen changes. The presenter calls `end` once the composer has
    /// finished closing. Only the first call counts.
    public func finish(_ result: SupportMailResult) {
        guard finished == nil else { return }
        finished = result
        screen?.mailFinishing(self)
    }

    /// The composer has finished closing: the copy goes, and the screen tells how the mail ended, that being the result
    /// `finish` was given if it was called, else `result`. Only the first call counts.
    public func end(_ result: SupportMailResult) {
        guard copy.remove() else { return }
        screen?.mailEnded(self, with: finished ?? result)
    }
}

/// A file a mail attaches: its name, its bytes and media type for the composer of iPhone and iPad, and the copy on disk a
/// Mac's mail app reads.
public struct SupportAttachment: Hashable, Sendable {
    public let fileName: String
    public let data: Data
    public let url: URL
    /// The media type the composer of iPhone and iPad says, such as `text/plain` for the support file
    public let mimeType: String
}

/// How the composer ended, as the platform tells it.
public enum SupportMailResult: Hashable, Sendable {
    /// iPhone and iPad: the mail went to the outbox of Mail, which sends it.
    case sent
    /// iPhone and iPad: the mail was kept as a draft.
    case saved
    /// iPhone and iPad: the person closed the composer without sending.
    case cancelled
    /// A Mac: the mail app took the new message, which the person sends from there. The app cannot know whether it was sent.
    case handedOver
    /// The composer could not be shown, or the system reported an error.
    case failed

    /// The end of the composer of iPhone and iPad as MessageUI reports it: the raw value of its `MFMailComposeResult`
    /// (0 cancelled, 1 saved, 2 sent, 3 failed) and whether it reported an error. An error, and a value MessageUI may add
    /// later, are a failure: a mail is said to be in the outbox only when MessageUI says it is.
    public init(composerResult: Int, failed: Bool) {
        self = switch (composerResult, failed) {
        case (_, true): .failed
        case (0, false): .cancelled
        case (1, false): .saved
        case (2, false): .sent
        default: .failed
        }
    }
}

/// One share of the support file through the system's share sheet (#621): the way to send it when this device has no
/// account in Mail. As `PDFShare`, it holds its copy of the file until the share sheet ends it.
@MainActor
public final class SupportShare: FileShare {
    public let urls: [URL]
    public var url: URL { urls[0] }
    public let fileName: String
    private let copy: SupportCopy
    /// The screen the share was asked from; it is told how the share ended while it is there
    private weak var screen: SupportViewModel?
    /// Whether a presenter took the share to show it (`presented`)
    private(set) var isTaken = false

    init(copy: SupportCopy, screen: SupportViewModel) {
        urls = copy.files.map(\.url)
        fileName = copy.files[0].url.lastPathComponent
        self.copy = copy
        self.screen = screen
    }

    /// The presenter is about to show the share sheet: false when the share ended already, as when the screen was left before
    /// the presenter ran, and nothing may then be shown; else the share is taken, and keeps its copy until `end`.
    public func presented() -> Bool {
        guard !copy.isRemoved else { return false }
        isTaken = true
        return true
    }

    /// The screen was left before a presenter took the share: the copy goes, and nothing is told, as the screen is gone.
    func discard() {
        _ = copy.remove()
    }

    /// The share sheet closed: the copy goes, and the screen tells a share that could not go through. Only the first call
    /// counts.
    public func end(_ result: ShareResult) {
        guard copy.remove() else { return }
        screen?.shareEnded(self, with: result)
    }
}

/// What the Contact support screen tells after a mail or a share: the mail is in the outbox, it could not be prepared, or
/// the file could not be shared. Each one is a new value, so that the same one twice in a row is told twice.
public struct SupportNotice: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case mailSent
        case mailFailed
        case shareFailed
    }

    public let kind: Kind
    /// Which notice of the screen this is, counted from one
    let ordinal: Int
}

/// Where the focus of VoiceOver goes once a composer has closed: to the notice of the result, or, with none, to the row
/// that writes.
public enum SupportFocusTarget: Hashable, Sendable { case notice, writing }

/// One move of the focus of VoiceOver after a composer closed. Each one is a new value, so that the view makes it again.
public struct SupportFocus: Hashable, Sendable {
    public let target: SupportFocusTarget
    /// Which move of the screen this is, counted from one
    let ordinal: Int
}

/// The address was copied, which the view tells. Each copy is a new value, so that the view tells each one.
public struct SupportCopyConfirmation: Hashable, Sendable {
    /// Which copy of the screen this is, counted from one
    let ordinal: Int
}

/// The copy of the files that one mail or one share reads. It is removed once, off the main actor (R19): by the
/// end of the mail or the share, or, when they go without an end, as when the composer was never shown, when it goes.
@MainActor
final class SupportCopy {
    /// The files written, the support file first
    let files: [SharedFile]
    private let reading: any SupportFileReading
    private var removed = false
    var isRemoved: Bool { removed }

    init(files: [SharedFile], reading: any SupportFileReading) {
        self.files = files
        self.reading = reading
    }

    /// Removes the copy; false when it was removed already, so that a second end does nothing.
    func remove() -> Bool {
        guard !removed else { return false }
        removed = true
        let reading = reading, files = files
        Task { for file in files { await reading.remove(file) } }
        return true
    }

    isolated deinit {
        guard !removed else { return }
        // A deinit cannot wait for the removal: a detached task, which holds only the port and the file, removes it off
        // the main actor (R19)
        let reading = reading, files = files
        Task.detached { for file in files { await reading.remove(file) } }
    }
}
