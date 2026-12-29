import PrestoCVPresentation
import SwiftUI

/// What the export says of what waits for the person, in one card with a row for each: the phrases that wait for a
/// value, which are not in the PDF (#720), then the corrections to decide, whose texts go in the PDF as the person
/// wrote them (#993). Review, on each row, leads to it. The export stays on: nothing is wrong with the PDF.
struct ExportNotice: View {
    let rows: [ExportNoticeRow]
    let review: (ExportNoticeRow) -> Void

    var body: some View {
        if !rows.isEmpty {
            StateMarkCard(rows.map { row in cardRow(row) })
        }
    }

    private func cardRow(_ row: ExportNoticeRow) -> StateMarkCardRow {
        switch row {
        case .readyLines(let waiting):
            StateMarkCardRow(
                StateMarkCardLead.mark(StateMark.waiting), title: "readyLines.export.waiting \(waiting)",
                line: "readyLines.export.left",
                action: NoticeAction(
                    "readyLines.export.review", actionIdentifier: "readyLines.export.review",
                    label: "readyLines.export.review.label"
                ) { review(row) }
            )
        case .corrections(let counts):
            StateMarkCardRow(
                StateMarkCardLead.tile(Symbol.corrections, TileColour.azure),
                title: counts.corrections > 0
                    ? CorrectionsCard.proposed(counts.corrections) : CorrectionsCard.unfinished(counts.cutOffs),
                line: counts.corrections > 0 ? "corrections.export.line" : "corrections.export.cutOff",
                action: NoticeAction(
                    "readyLines.export.review", actionIdentifier: "corrections.export.review",
                    label: "corrections.export.review.label"
                ) { review(row) }
            )
        }
    }
}
