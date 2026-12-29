import PrestoCVPresentation
import SwiftUI

/// The card under the person's own in the editor (#993): how many corrections of their texts are proposed, and whether
/// a sentence seems cut off. A tap opens the page of the corrections, and the X puts the card away; the menu still
/// leads to the page.
struct CorrectionsCardSection: View {
    let corrections: CorrectionsViewModel

    var body: some View {
        if let card = corrections.card {
            Section {
                OfferRow(
                    card.title, line: card.line, symbol: .corrections, colour: TileColour.azure,
                    opening: NoticeAction("corrections.title", actionIdentifier: "corrections.card") {
                        corrections.open()
                    },
                    dismissal: NoticeAction(
                        "readyLines.card.hide", actionIdentifier: "corrections.card.hide",
                        label: "corrections.card.hide.label"
                    ) { corrections.closeCard() }
                )
            }
        }
    }
}
