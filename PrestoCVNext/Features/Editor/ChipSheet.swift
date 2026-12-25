import PrestoCVPresentation
import SwiftUI

/// The small sheet of one chip (#697): its name, a skill's level (not set, or 1 to 5), and Delete, under a bar with
/// Done. A chip just added puts the cursor in its name. The return key closes the sheet, as Done does; a chip left with
/// no name and no level goes then. Delete of a chip with something in it asks first, here. The sheet opens at half the
/// screen, at full height at the accessibility text sizes.
struct ChipSheet: View {
    @Bindable var editor: EditorViewModel
    let chip: EditorEntry
    @FocusState private var focus: RowFocus?
    @AccessibilityFocusState private var spoken: RowFocus?
    /// How many times the return key made the name field anew, since a field that wraps shows its line break until
    /// then.
    @State private var refreshed = 0
    /// What the name field was handed last, since a field can hand the same text over twice.
    @State private var entries = FieldEntries()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    fields
                }
                Section {
                    ActionRow("editor.row.delete", sign: .remove) {
                        editor.removeRow(in: chip.section, id: chip.row)
                    }
                    .accessibilityIdentifier("editor.chip.delete")
                }
            }
            .formStyle(.grouped)
            .sheetTitleBar(title, button: .done, words: "editor.done", actionIdentifier: "editor.chip.done") {
                editor.closeChip()
            }
            .confirmationDialog(
                Text("editor.row.delete.title \(name)"), isPresented: asksToRemove, titleVisibility: .visible
            ) {
                Button("editor.row.delete", role: .destructive) { editor.confirmRemoval() }
                Button("editor.cancel", role: .cancel) { editor.cancelRemoval() }
            } message: {
                Text("editor.row.delete.message")
            }
        }
        .sheetDetents()
        .presentationSizing(.form)
        // A chip just added takes the cursor in its name; a chip the person tapped opens with the keyboard down
        .task {
            guard editor.addedRow == chip.row else { return }
            focus = RowFocus(row: chip.row, field: chip.section.firstField)
            editor.rowWasShown()
        }
    }

    @ViewBuilder
    private var fields: some View {
        switch chip.section {
        case .skills:
            if let skill = editor.content.skills[row: chip.row] {
                nameField($editor.content.skills[row: chip.row, or: skill].name, .skillName)
                LevelPicker(level: $editor.content.skills[row: chip.row, or: skill].level)
                    .accessibilityIdentifier("editor.field.skillLevel")
            }
        case .interests:
            if let interest = editor.content.interests[row: chip.row] {
                nameField($editor.content.interests[row: chip.row, or: interest].text, .interest)
            }
        case .experiences, .education, .languages, .certifications, .profiles:
            EmptyView()
        }
    }

    private var title: Text {
        chip.section == .skills ? Text("editor.field.skill") : Text("editor.field.interest")
    }

    /// The chip's name as the question of its removal says it.
    private var name: String {
        editor.chips(in: chip.section).first { $0.id == chip.row }?.name.words ?? ""
    }

    private func nameField(_ text: Binding<String>, _ field: EditorField) -> some View {
        LabeledField(
            "editor.chip.name", text: entry(text, in: field), focus: FieldFocus(keyboard: $focus, voiceOver: $spoken),
            as: RowFocus(row: chip.row, field: field), refreshed: refreshed
        )
        .fieldInput(field.input)
        .submitLabel(.done)
        .onSubmit { editor.closeChip() }
        .accessibilityIdentifier("editor.field.\(field)")
    }

    /// The name as the field hands it over: the return key, which a field that wraps takes as a line break, closes the
    /// sheet and keeps the text as it was.
    private func entry(_ text: Binding<String>, in field: EditorField) -> Binding<String> {
        Binding {
            text.wrappedValue
        } set: { new in
            switch entries.entry(new, after: text.wrappedValue, in: field) {
            case .text(let kept):
                text.wrappedValue = kept
            case .returnKey:
                refreshed += 1
                editor.closeChip()
            }
        }
    }

    /// Whether the editor waits for the person to confirm the removal of this chip in its sheet.
    private var asksToRemove: Binding<Bool> {
        Binding {
            editor.asksToRemoveChip(chip.row, inItsSheet: true)
        } set: { shown in
            if !shown { editor.cancelRemoval() }
        }
    }
}

extension View {
    /// The sheet of the open chip, of either section. It goes on the whole form: Reorder swaps the chips of a section
    /// for rows and back, and a sheet of the section's own closed by itself once they had been swapped.
    func chipSheet(of editor: EditorViewModel) -> some View {
        modifier(OpenedChipSheet(editor: editor))
    }
}

private struct OpenedChipSheet: ViewModifier {
    let editor: EditorViewModel

    func body(content: Content) -> some View {
        content.sheet(item: openedChip) { opened in
            ChipSheet(editor: editor, chip: opened.entry)
        }
    }

    /// The chip whose sheet is open; closing the sheet closes the chip.
    private var openedChip: Binding<OpenedChip?> {
        Binding {
            editor.openedChip.map(OpenedChip.init)
        } set: { opened in
            if opened == nil { editor.closeChip() }
        }
    }
}

/// The chip whose sheet is open, as a sheet's item: the sheet changes with the chip it shows.
private struct OpenedChip: Identifiable {
    let entry: EditorEntry
    var id: EditorEntry { entry }
}
