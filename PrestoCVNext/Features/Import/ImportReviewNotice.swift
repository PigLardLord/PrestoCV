import PrestoCVPresentation
import SwiftUI

/// The notice above the form while the review of an import is shown (#404, #700): a card with the tile of a caution,
/// where the draft came from, what to check or copy, and an X that hides it. When the review has something to show, the
/// row under a line opens its sheet, with the number of values to check. The notice goes with no announcement once the
/// person hid it, or once the editor stored a change they made before going from the review to a field, since the
/// person's focus is in the form.
struct ImportReviewNotice: View {
    let review: ImportReviewViewModel

    var body: some View {
        if let kind = review.noticeKind {
            InlineNotice(tone: .caution, dismissal: dismissal, actions: [], lead: lead) {
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    WholeWordsText(kind.title)
                        .font(.lead)
                    WholeWordsText(kind.words)
                }
            }
            .accessibilityIdentifier("import.review.notice")
        }
    }

    private var dismissal: NoticeAction {
        NoticeAction("import.notice.dismiss", actionIdentifier: "import.review.notice.dismiss",
                     label: "import.notice.dismiss.label") { review.dismiss() }
    }

    /// The way to the sheet: what to check, with its number, or, with a text to copy alone, the review.
    private var lead: NoticeLead? {
        guard review.offersSheet else { return nil }
        return NoticeLead(
            NoticeAction(
                review.hasEntries ? "import.notice.checks" : "import.notice.review",
                actionIdentifier: "import.review.notice.review", label: "import.notice.review.label"
            ) { review.openSheet() },
            count: review.hasEntries ? review.entries.count : nil
        )
    }
}
