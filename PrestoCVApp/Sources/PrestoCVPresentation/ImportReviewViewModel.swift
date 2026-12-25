import Observation

/// The review of an import, shown over the editor: the values to check and the text not imported. It ends when the
/// person dismisses it or when the editor stored the CV, unless they went from it to a field to correct. A review with
/// nothing in it is never shown, except a scan's, whose every field needs a check (#682). Its sheet may stay open after
/// it ended.
@MainActor
@Observable
public final class ImportReviewViewModel {

    public let entries: [ReviewEntry]
    public let notImported: String
    /// Whether the CV was read from a scan: a word may be misread or missing, so every field needs a check.
    public let isScanned: Bool
    /// Where the draft came from, for the notice to say it.
    private let source: ImportSource

    public var hasEntries: Bool { !entries.isEmpty }
    public var hasNotImported: Bool { !notImported.isEmpty }
    public var isShown: Bool { !ended && (hasEntries || hasNotImported || isScanned) }
    /// Whether the sheet has anything to show: values to check, or a text to copy. A scan's review may have neither,
    /// and then the notice alone says what to do.
    public var offersSheet: Bool { hasEntries || hasNotImported }

    private var ended = false
    /// Whether the person went from the review to a field: they correct value by value, and come back for the next.
    private var isWorkedThrough = false

    public init(review: ImportReview) {
        entries = review.entries
        notImported = review.notImported
        isScanned = review.isScanned
        source = review.source
    }

    /// What the notice says, by what the review holds and where the draft came from, while it is shown: nil once it
    /// ended, and for a review that holds nothing and is no scan's (R13: the view words it). A scan's says to check every
    /// field, whatever was flagged; LinkedIn's archive's says the draft came from the person's LinkedIn data (#166).
    public var noticeKind: ReviewNoticeKind? {
        guard isShown else { return nil }
        if isScanned { return hasNotImported ? .scanCheckAndCopy : .scanCheckOnly }
        let fromLinkedIn = source == .linkedIn
        return switch (hasEntries, hasNotImported) {
        case (true, true): fromLinkedIn ? .linkedInCheckAndCopy : .checkAndCopy
        case (true, false): fromLinkedIn ? .linkedInCheckOnly : .checkOnly
        case (false, true): fromLinkedIn ? .linkedInCopyOnly : .copyOnly
        case (false, false): nil
        }
    }

    /// Whether the sheet with the whole review is open. It stays open when the review ends meanwhile, so that the text to
    /// copy is not taken from under the person, until they close it.
    public private(set) var isSheetShown = false

    /// How many times the person copied the text not imported since the sheet opened, so that each copy is told.
    public private(set) var copyCount = 0

    /// Whether the text not imported was copied since the sheet opened, so that the button says so.
    public var didCopy: Bool { copyCount > 0 }

    /// The value the person chose in the sheet, whose field the editor shows once the sheet is gone.
    private var chosen: ReviewEntry?

    /// The person chose a value to correct: the sheet closes, and the editor shows its field once the sheet is gone.
    public func choose(_ entry: ReviewEntry) {
        guard isSheetShown else { return }
        chosen = entry
        isWorkedThrough = true
        closeSheet()
    }

    /// The value chosen in the sheet that just went, once: nil when the person closed it with no choice.
    func takeChosen() -> ReviewEntry? {
        defer { chosen = nil }
        return chosen
    }

    /// Opens the sheet with the whole review, while the review is shown and has something to show, with nothing copied
    /// yet.
    public func openSheet() {
        guard isShown, offersSheet else { return }
        copyCount = 0
        chosen = nil
        isSheetShown = true
    }

    /// Closes the sheet: the person is done with it, or swiped it away. The count of copies stays until the next sheet,
    /// so that the sheet on its way out tells nothing more.
    public func closeSheet() { isSheetShown = false }

    /// The person copied the text not imported.
    public func noteCopied() { copyCount += 1 }

    public func dismiss() { ended = true }

    /// The editor stored a change the person made: what the review points at is the person's CV now. A person who
    /// corrects the values from the review keeps it, for the values and the text still in it, until they dismiss it.
    public func editorStored() {
        if !isWorkedThrough { ended = true }
    }
}

/// What the notice over the editor says, so that it never offers a check or a copy that does not exist.
public enum ReviewNoticeKind: Hashable, Sendable {
    /// Values to check and a text the import could not place.
    case checkAndCopy
    /// Values to check only.
    case checkOnly
    /// A text the import could not place only.
    case copyOnly
    /// A scan, whose every field needs a check, with no text the import could not place.
    case scanCheckOnly
    /// A scan, whose every field needs a check, and a text the import could not place.
    case scanCheckAndCopy
    /// LinkedIn's archive: values to check and a text the import could not place.
    case linkedInCheckAndCopy
    /// LinkedIn's archive: values to check only.
    case linkedInCheckOnly
    /// LinkedIn's archive: a text the import could not place only.
    case linkedInCopyOnly
}

extension ImportReviewViewModel: Identifiable {}
