import Foundation
import Observation
import PrestoCVWorkflowPorts

/// What the alert of a failed import offers beside OK (#680): Contact Support, and what the sheet it opens may attach.
public struct SupportOffer: Hashable, Sendable {
    /// What the CV that failed is, when the app kept it for the person to attach: the scan, or the PDF.
    public let cvKind: AttachableCV?

    public init(cvKind: AttachableCV?) {
        self.cvKind = cvKind
    }

    /// Whether the sheet offers the switch that attaches the CV.
    public var canAttachCV: Bool { cvKind != nil }
}

/// What kind of CV the person may attach to a mail to support: the pages they scanned, or the PDF they chose.
public enum AttachableCV: Hashable, Sendable {
    case scan
    case pdf
}

/// The CV of a failed import, kept in memory only, on purpose, for as long as the person may still attach it: from the
/// failure until OK, a new import, Cancel, the end of the mail or the share, or the end of the screen. Nothing of it is
/// written to disk until the person taps Write to Support with the switch on.
enum RetainedCV: Sendable {
    case pdf(Data)
    case pages(any ScannedPages)

    var kind: AttachableCV {
        switch self {
        case .pdf: .pdf
        case .pages: .scan
        }
    }

    /// The PDF to attach: the bytes read, or the pages encoded now, off the main actor (R19).
    var bytes: SupportViewModel.CVBytes {
        switch self {
        case .pdf(let data): return { data }
        case .pages(let pages): return { try await pages.pdf() }
        }
    }
}

/// The sheet Contact Support opens from a failed import (#680): the support file that goes with the mail, one switch that
/// attaches the CV, off, offered only when the app kept a CV to attach, and the ways to write. It holds the CV until the
/// mail or the share ends, the sheet is cancelled, or the screen is let go.
@MainActor
@Observable
public final class ImportSupportViewModel: Identifiable {
    /// The Contact support screen the sheet is over: the same file, mail and share as in Settings.
    public let support: SupportViewModel
    /// Whether the CV goes with the mail; off until the person turns it on, and never on without a CV.
    public private(set) var attachesCV = false
    /// What the CV is, for the switch's words; nil when the app kept none.
    public private(set) var cvKind: AttachableCV?

    @ObservationIgnored private var cv: RetainedCV?
    @ObservationIgnored private let closing: @MainActor (ImportSupportViewModel) -> Void

    init(support: SupportViewModel, cv: RetainedCV?, closing: @escaping @MainActor (ImportSupportViewModel) -> Void) {
        self.support = support
        self.cv = cv
        cvKind = cv?.kind
        self.closing = closing
        support.finished = { [weak self] failed in self?.ended(failed: failed) }
    }

    /// Whether the sheet shows the switch.
    public var offersCVSwitch: Bool { cvKind != nil }

    /// Whether the sheet still holds a CV in memory.
    var holdsCV: Bool { cv != nil }

    /// The switch. Without a CV it stays off.
    public func setAttachesCV(_ on: Bool) {
        attachesCV = on && cv != nil
    }

    /// Opens the mail with the support file, and the CV when the switch is on.
    @discardableResult
    public func write() -> Task<Void, Never> {
        support.writeWithFile(attaching: attached)
    }

    /// Opens the share sheet with the support file, and the CV when the switch is on, on a device with no account in Mail.
    @discardableResult
    public func share() -> Task<Void, Never> {
        support.shareFile(attaching: attached)
    }

    /// The sheet went: the CV is dropped, and the screen under it is told that it is left.
    public func departed() {
        cv = nil
        attachesCV = false
        support.finished = nil
        support.screenDeparted()
    }

    private var attached: SupportViewModel.CVBytes? { attachesCV ? cv?.bytes : nil }

    /// The mail or the share ended: the CV is dropped, and the sheet closes, but for a failure, which it tells in the
    /// sheet, over the support file alone.
    private func ended(failed: Bool) {
        cv = nil
        attachesCV = false
        cvKind = nil
        if !failed { closing(self) }
    }
}
