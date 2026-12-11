import PrestoCVPresentation
import SwiftUI

/// The notice above the form while the review of an import is shown (#404): that the CV was imported, from a scan when
/// it was one (#682), and what to check or copy, with Review, which opens the review's sheet when it has something to
/// show, and Dismiss. It goes with no announcement once the editor stored a change the person made or the person
/// dismissed it, since the person's focus is in the form.
struct ImportReviewNotice: View {
    let review: ImportReviewViewModel

    var body: some View {
        if let kind = review.noticeKind {
            InlineNotice(actions: actions) {
                WholeWordsText(kind.words)
            }
            .accessibilityIdentifier("import.review.notice")
        }
    }

    /// Review, when the sheet has something to show, then Dismiss.
    private var actions: [NoticeAction] {
        let dismiss = NoticeAction("import.notice.dismiss", actionIdentifier: "import.review.notice.dismiss",
                                   label: "import.notice.dismiss.label") { review.dismiss() }
        guard review.offersSheet else { return [dismiss] }
        return [
            NoticeAction("import.notice.review", actionIdentifier: "import.review.notice.review",
                         label: "import.notice.review.label") { review.openSheet() },
            dismiss,
        ]
    }
}
