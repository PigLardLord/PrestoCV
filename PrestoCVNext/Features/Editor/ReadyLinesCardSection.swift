import PrestoCVPresentation
import SwiftUI

/// The card under the person's own in the editor (#720): how many phrases there are for their trade and how far they
/// are with them. A tap opens the page of the phrases, and the X puts the card away; the menu then leads to the page.
struct ReadyLinesCardSection: View {
    let lines: ReadyLinesViewModel

    var body: some View {
        if let card = lines.card {
            Section {
                OfferRow(
                    card.title, line: card.line, symbol: .readyPhrases, colour: TileColour.accent,
                    opening: NoticeAction("readyLines.title", actionIdentifier: "readyLines.card") { lines.open() },
                    dismissal: NoticeAction(
                        "readyLines.card.hide", actionIdentifier: "readyLines.card.hide",
                        label: "readyLines.card.hide.label"
                    ) { lines.closeCard() }
                )
            }
        }
    }
}

/// What the export says of the phrases that wait for a value (#720): they are not in the PDF, and Review leads to them.
/// The export stays on: nothing is wrong with the PDF.
struct ReadyLinesExportNotice: View {
    let waiting: Int
    let review: () -> Void

    var body: some View {
        if waiting > 0 {
            StateMarkCard(
                StateMark.waiting, title: "readyLines.export.waiting \(waiting)",
                line: "readyLines.export.left",
                action: NoticeAction(
                    "readyLines.export.review", actionIdentifier: "readyLines.export.review",
                    label: "readyLines.export.review.label", perform: review
                )
            )
        }
    }
}
