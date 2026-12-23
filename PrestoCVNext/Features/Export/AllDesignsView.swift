import PrestoCVPresentation
import SwiftUI

/// Every design the app offers (#699), on a page of the export sheet's own stack that See all opens: a grid of look
/// cards in the app's order, the one in use ringed, a design from an earlier version last. A tap chooses the design at
/// once, as in the row: the sheet makes the PDF again and keeps the choice in the CV, and the page stays open until the
/// person goes back. While the designs are being checked, a line says that more can join (#566).
struct AllDesignsView: View {
    let sheet: ExportSheetViewModel

    var body: some View {
        let designs = sheet.lookPicker.designs
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.small) {
                LookCardGrid {
                    ForEach(designs.all) { item in
                        LookCard(LookName.of(item), sample: item.cardSample, isChosen: item.isSelected) {
                            sheet.pick(item)
                        }
                        .accessibilityIdentifier("look.all.\(item.part).\(LookName.identifier(item))")
                    }
                }
                LookGroupLines(group: designs)
            }
            .card()
            .screenColumn(.content)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.groupedBackground)
        .navigationTitle("look.all.title")
        .inlineNavigationTitle()
    }
}
