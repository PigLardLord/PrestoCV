import Foundation
import Observation
import PrestoCVWorkflowPorts

/// The Contact support screen (#621, ADR 0043): the support file the person can read before they write, the ways to write
/// with it or without it, and the emptying of the record the file is made from, as codes the view words (R13). Each time
/// the screen opens it reads the file again, so it shows what would be sent now, and asks the device again whether it can
/// write a mail: with an account in Mail the person writes with the file attached, without one they copy the address and
/// share the file. What leaves is always the file as the screen shows it.
@MainActor
@Observable
public final class SupportViewModel {

    public private(set) var state: SupportState = .loading
    /// The file's text, as it would be sent
    public private(set) var file = ""
    /// The language the file is written in, as a language tag: always English, for support, whatever the screen's language
    public let fileLanguage = "en"
    /// What the record held when the file was made
    public private(set) var record: SupportRecord = .empty
    /// The last Clear could not empty the record; the record and the file are as they were
    public private(set) var clearFailed = false
    /// Counts the Clears that emptied the record, so that the view tells each one once, when the file shows what it left
    public private(set) var cleared = 0
    /// Counts the Clears that could not, so that the view tells each one once, also when one fails after another
    public private(set) var clearFailures = 0
    /// The mail with nothing attached, to the support address with no subject and no body; nil when the address makes no
    /// mail link, and the screen then offers no way to write without the file
    public let mailWithoutFile: URL?
    /// The address support answers at, which the person copies when this device cannot write a mail
    public let supportAddress: String
    /// The mail with the file the system's composer shows, from the moment its copy is written until the composer ends it
    public private(set) var mail: SupportMail?
    /// The share of the file the system's share sheet shows, from the moment its copy is written until the sheet ends it
    public private(set) var share: SupportShare?
    /// What the screen tells after the last mail or share; a new mail or share takes it away
    public private(set) var notice: SupportNotice?
    /// The notice the view announces: every notice but one that the focus moves to, since the moved focus reads it
    public private(set) var announcement: SupportNotice?
    /// Whether the device could write a mail when the screen last opened
    private(set) var canWriteMail = false
    /// The last copy of the address, which the button says and the view announces; nil before the first one
    public private(set) var copyConfirmation: SupportCopyConfirmation?
    /// Where the focus of VoiceOver goes after the last composer closed; nil before the first one. It is set with the
    /// result, once the composer has finished closing, so that the focus does not move while the screen changes.
    public private(set) var focus: SupportFocus?

    /// The PDF of a CV a mail or a share attaches (#680), produced when the copy is written, off the main actor.
    public typealias CVBytes = @Sendable () async throws -> Data

    /// Told once a mail or a share ended, as the import's sheet needs it: whether it failed. Set by that sheet, which
    /// owns the screen.
    @ObservationIgnored var finished: (@MainActor (_ failed: Bool) -> Void)?

    @ObservationIgnored private let reading: any SupportFileReading
    @ObservationIgnored private let mailAvailability: any MailAvailability
    @ObservationIgnored private let subject: String
    /// Counts the reads begun, so that only the latest one shows
    @ObservationIgnored private var reads = 0
    /// Counts the openings and departures of the screen, so that a copy written for one opening is never shown on another
    /// or after the screen is gone; the model outlives the screen, so its own end cannot decide this
    @ObservationIgnored private var sessions = 0
    /// Whether the screen is open: set when it reads the file, cleared when it is left
    @ObservationIgnored private var screenIsOpen = false
    @ObservationIgnored private var isClearing = false
    /// True while a copy for a mail or a share is written, so that a second tap writes no second one
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var notices = 0
    @ObservationIgnored private var copies = 0
    @ObservationIgnored private var focusMoves = 0
    /// The mail whose composer is closing and has not ended yet, so that no second composer opens meanwhile
    @ObservationIgnored private var closing: SupportMail?

    /// - Parameters:
    ///   - mail: Whether this device can write a mail, asked each time the screen opens.
    ///   - subject: The subject of the mail with the file, worded by the caller in the app's language (R13).
    public init(reading: any SupportFileReading, mail: any MailAvailability, supportAddress: String, subject: String) {
        self.reading = reading
        mailAvailability = mail
        self.supportAddress = supportAddress
        self.subject = subject
        mailWithoutFile = SupportMailLink.link(to: supportAddress)
    }

    /// Whether Clear is offered: once the file shows, while the record holds something to empty, an unreadable record
    /// included.
    public var offersClear: Bool {
        state == .shown && record != .empty
    }

    /// Whether the screen offers to write with the file attached: once the file shows, on a device that can write a mail.
    public var offersMailWithFile: Bool {
        state == .shown && canWriteMail
    }

    /// Whether the screen says that this device has no account in Mail, and offers to copy the address and share the file
    /// instead: once the file shows, on a device that cannot write a mail.
    public var offersAddressAndShare: Bool {
        state == .shown && !canWriteMail
    }

    /// Whether the address was copied since the screen was made, so that the button says so.
    public var didCopyAddress: Bool { copyConfirmation != nil }

    /// Reads the file as it would be sent now, and asks the device whether it can write a mail. A read that a later one
    /// overtook shows nothing.
    public func load() async {
        sessions += 1
        screenIsOpen = true
        reads += 1
        let read = reads
        let made = await reading.file()
        guard read == reads else { return }
        canWriteMail = mailAvailability.canWriteMail()
        show(made)
    }

    /// Empties the record, then shows the file as it now is. A Clear while one runs does nothing. When the record could not
    /// be emptied, the file stays as it was and the view says so.
    public func clear() async {
        guard !isClearing else { return }
        isClearing = true
        defer { isClearing = false }
        clearFailed = false
        do {
            try await reading.clear()
        } catch is CancellationError {
            return
        } catch {
            clearFailed = true
            clearFailures += 1
            return
        }
        reads += 1
        let read = reads
        let made = await reading.file()
        if read == reads { show(made) }
        cleared += 1
    }

    /// The screen was left. A copy still being written for a mail or a share is removed when it is done, and opens nothing;
    /// a mail or a share that no presenter took yet is let go with its copy, and tells nothing; a composer or a share sheet
    /// already shown keeps its copy until it ends.
    public func screenDeparted() {
        sessions += 1
        screenIsOpen = false
        if let mail, !mail.isTaken {
            self.mail = nil
            mail.discard()
        }
        if let share, !share.isTaken {
            self.share = nil
            share.discard()
        }
    }

    /// The session a mail or a share asked for now belongs to, taken at the tap, before any task runs; nil when the screen
    /// is not open. The only way a preparation starts, so every one is checked the same way (`isCurrent`).
    private func ticket() -> Int? { screenIsOpen ? sessions : nil }

    /// Whether the screen the ticket was taken on is the one open now: it was not left, nor left and opened again, since.
    private func isCurrent(_ ticket: Int?) -> Bool { screenIsOpen && ticket == sessions }

    // MARK: - Writing

    /// Opens the mail to support with the file attached, as the screen shows it: a copy of it is written for the composer.
    /// Nothing happens before the file shows, on a device that cannot write a mail, or while a mail or a share is open or
    /// being prepared. A copy that cannot be written opens no composer, and the screen says the email could not be prepared.
    @discardableResult
    public func writeWithFile() -> Task<Void, Never> {
        writeWithFile(attaching: nil)
    }

    /// As `writeWithFile()`, with the PDF of the CV `cv` makes attached too (#680); nil attaches none. A CV that cannot be
    /// made opens no composer, and the screen says the email could not be prepared.
    @discardableResult
    func writeWithFile(attaching cv: CVBytes?) -> Task<Void, Never> {
        let ticket = ticket()
        return Task { await self.prepareMail(ticket, cv: cv) }
    }

    private func prepareMail(_ ticket: Int?, cv: CVBytes?) async {
        guard offersMailWithFile else { return }
        let text = file
        guard let prepared = await prepareCopy(of: text, cv: cv, ticket: ticket, failing: .mailFailed) else { return }
        mail = SupportMail(
            recipient: supportAddress, subject: subject, text: text, copy: prepared.copy, cv: prepared.cv, screen: self
        )
    }

    /// Opens the share sheet with a copy of the file as the screen shows it, on a device that cannot write a mail. Nothing
    /// happens while a mail or a share is open or being prepared. A copy that cannot be written opens no share sheet, and
    /// the screen says the file could not be shared.
    @discardableResult
    public func shareFile() -> Task<Void, Never> {
        shareFile(attaching: nil)
    }

    /// As `shareFile()`, with the PDF of the CV `cv` makes shared too (#680); nil shares none.
    @discardableResult
    func shareFile(attaching cv: CVBytes?) -> Task<Void, Never> {
        let ticket = ticket()
        return Task { await self.prepareShare(ticket, cv: cv) }
    }

    private func prepareShare(_ ticket: Int?, cv: CVBytes?) async {
        guard offersAddressAndShare else { return }
        guard let prepared = await prepareCopy(of: file, cv: cv, ticket: ticket, failing: .shareFailed) else { return }
        share = SupportShare(copy: prepared.copy, screen: self)
    }

    /// The address the view puts on the clipboard, counted as copied so that the button says so.
    public func addressToCopy() -> String {
        copies += 1
        copyConfirmation = SupportCopyConfirmation(ordinal: copies)
        return supportAddress
    }

    /// Writes the copy of `text` for one mail or one share, once at a time and never while one is open; nil when nothing
    /// is to be shown, after telling `failing` when the copy could not be written.
    private func prepareCopy(
        of text: String, cv: CVBytes?, ticket: Int?, failing: SupportNotice.Kind
    ) async -> (copy: SupportCopy, cv: Data?)? {
        guard isCurrent(ticket), !isPreparing, mail == nil, closing == nil, share == nil else { return nil }
        isPreparing = true
        defer { isPreparing = false }
        notice = nil
        var written: [SharedFile] = []
        do {
            // The CV first: pages that cannot be encoded write nothing
            let cvData = try await cv?()
            written.append(try await reading.copy(of: text))
            if let cvData { written.append(try await reading.copy(ofCV: cvData)) }
            let copy = SupportCopy(files: written, reading: reading)
            guard isCurrent(ticket) else {
                _ = copy.remove()
                return nil
            }
            return (copy, cvData)
        } catch {
            // What was written before the failure goes with it
            if !written.isEmpty { _ = SupportCopy(files: written, reading: reading).remove() }
            if !(error is CancellationError) { tell(failing) }
            return nil
        }
    }

    /// The composer of `finishing` began to close: the mail is no longer open, and no second one may open until it ends.
    /// Nothing is told yet.
    func mailFinishing(_ finishing: SupportMail) {
        if mail === finishing { mail = nil }
        closing = finishing
    }

    /// The composer of `ended` has finished closing: a mail in the outbox and one that could not be prepared are told; a
    /// draft, a cancel and a Mac's hand-over to its mail app are not, as the person saw them happen. The focus of
    /// VoiceOver then goes to the notice, or, with none, to the row that writes.
    func mailEnded(_ ended: SupportMail, with result: SupportMailResult) {
        if mail === ended { mail = nil }
        if closing === ended { closing = nil }
        switch result {
        case .sent: tell(.mailSent, announced: false)
        case .failed: tell(.mailFailed, announced: false)
        case .saved, .cancelled, .handedOver: break
        }
        finished?(result == .failed)
        focusMoves += 1
        focus = SupportFocus(target: notice == nil ? .writing : .notice, ordinal: focusMoves)
    }

    /// The share sheet of `ended` closed: only a share that could not go through is told.
    func shareEnded(_ ended: SupportShare, with result: ShareResult) {
        if share === ended { share = nil }
        if result == .failed { tell(.shareFailed) }
        finished?(result == .failed)
    }

    /// Shows the notice; `announced` is false when the focus is moved to it, which reads it.
    private func tell(_ kind: SupportNotice.Kind, announced: Bool = true) {
        notices += 1
        notice = SupportNotice(kind: kind, ordinal: notices)
        if announced { announcement = notice }
    }

    private func show(_ made: SupportFile) {
        file = made.text
        record = switch made.record {
        case .events: .holdsEvents
        case .empty: .empty
        case .unreadable: .unreadable
        }
        state = .shown
    }
}

public enum SupportState: Hashable, Sendable { case loading, shown }

/// What the record held when the file was made: events, nothing, or a record that could not be read, of which the file
/// holds the facts only.
public enum SupportRecord: Hashable, Sendable { case holdsEvents, empty, unreadable }

/// The mail link to support, with no subject and no body, so that nothing about the person or the device goes with it
/// unless they attach the file themselves.
enum SupportMailLink {
    static func link(to address: String) -> URL? {
        var link = URLComponents()
        link.scheme = "mailto"
        link.path = address
        return link.url
    }
}
