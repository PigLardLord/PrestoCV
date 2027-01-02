import PrestoCVPresentation
import SwiftUI

/// The card under the person's own in the editor (#720): that there are phrases to copy and skills to tick for their
/// trade, or skills alone. A tap opens the page of the phrases, and the X puts the card away; the menu then leads to
/// the page.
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
