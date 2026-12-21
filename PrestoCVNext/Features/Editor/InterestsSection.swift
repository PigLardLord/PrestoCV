import PrestoCVPresentation
import SwiftUI

/// The interests as chips side by side, a name each (#697); a tap on one opens its sheet. While the menu's Reorder has
/// edit mode on, they show as rows with their names, which move by a drag and go by the delete control of edit mode.
/// They stay in the form on every screen.
struct InterestsSection: View {
    @Bindable var editor: EditorViewModel
    let focus: FieldFocus<RowFocus>

    var body: some View {
        if editor.isReordering {
            RowsSection(
                editor: editor, section: .interests, rows: editor.content.interests, name: \.rowName, summary: nil,
                focus: focus
            ) { row, _ in
                Text(verbatim: row.rowName.words)
                    .accessibilityIdentifier("editor.chip.interest")
            }
        } else {
            ChipsSection(
                editor: editor, section: .interests, title: "editor.section.interests", addLabel: "editor.add.interest",
                actionIdentifier: "editor.chip.interest")
        }
    }
}
