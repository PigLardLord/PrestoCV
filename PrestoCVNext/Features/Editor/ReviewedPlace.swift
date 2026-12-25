import PrestoCVPresentation
import SwiftUI

// From a value of an import's review to its field (#700). The editor says where the value is (`spotToShow`); each form
// hands that on with `leadsToReviewed(_:)`, and the field that is meant takes the focus, flashes once and reports.

/// The place asked for, and what to call once it is shown.
struct ReviewedPlace {
    let spot: ReviewSpot
    let shown: () -> Void
}

extension EnvironmentValues {
    /// The place in the editor the person chose in the import's review, until it is shown.
    @Entry fileprivate var reviewedPlace: ReviewedPlace?
}

extension View {
    /// Hands the place the editor asks for on to the fields of a form.
    func leadsToReviewed(_ editor: EditorViewModel) -> some View {
        environment(\.reviewedPlace, editor.spotToShow.map { spot in
            ReviewedPlace(spot: spot) { editor.spotWasShown(spot) }
        })
    }

    /// When the review leads to this field, `focus` runs once the field is on screen, and the field flashes. `row` is
    /// the row the field is in, nil for a detail and for the summary.
    func takesReviewed(_ field: EditorField, row: RowID? = nil, focus: @escaping () -> Void) -> some View {
        modifier(ReviewedPlaceTaker(isMeant: { $0.leads(to: field, row: row) }, focus: focus))
    }

    /// When the review leads to a section with no row to show, the row that adds one flashes, and VoiceOver goes to it.
    func takesReviewed(_ section: EditorSection) -> some View {
        modifier(ReviewedSectionTaker(section: section))
    }
}

private struct ReviewedSectionTaker: ViewModifier {
    let section: EditorSection
    @AccessibilityFocusState private var isRead: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityFocused($isRead)
            .modifier(ReviewedPlaceTaker(isMeant: { $0.place == .section(section) }, focus: { isRead = true }))
    }
}

private struct ReviewedPlaceTaker: ViewModifier {
    let isMeant: (ReviewSpot) -> Bool
    let focus: () -> Void
    @Environment(\.reviewedPlace) private var asked
    @State private var flashes = 0

    func body(content: Content) -> some View {
        let mine = asked.flatMap { isMeant($0.spot) ? $0 : nil }
        content
            .flash(on: flashes)
            .task(id: mine?.spot) {
                guard let mine else { return }
                focus()
                flashes += 1
                mine.shown()
            }
    }
}
