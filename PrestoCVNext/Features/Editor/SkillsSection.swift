import PrestoCVPresentation
import SwiftUI

/// The skills as chips side by side, each with its level (#697); a tap on one opens its sheet. While the menu's Reorder
/// has edit mode on, they show as rows with their names, which move by a drag and go by the delete control of edit
/// mode. They stay in the form on every screen.
struct SkillsSection: View {
    @Bindable var editor: EditorViewModel
    let focus: FieldFocus<RowFocus>

    var body: some View {
        if editor.isReordering {
            RowsSection(
                editor: editor, section: .skills, rows: editor.content.skills, name: \.rowName, summary: nil,
                focus: focus
            ) { row, _ in
                Text(verbatim: row.rowName.words)
                    .accessibilityIdentifier("editor.chip.skill")
            }
        } else {
            ChipsSection(
                editor: editor, section: .skills, title: "editor.section.skills", addLabel: "editor.add.skill",
                actionIdentifier: "editor.chip.skill")
        }
    }
}
