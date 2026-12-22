import PrestoCVPresentation
import SwiftUI

/// A section whose rows show as chips side by side (#697): the skills, each with its level, and the interests. A tap on
/// a chip opens its sheet; the chip that adds one adds a row and opens its sheet with the cursor in the name. A chip
/// with no name shows what a row of its section with none is called. Move up, Move down and Delete are in a chip's
/// context menu and among VoiceOver's actions, named after the chip; a chip with something in it goes only once the
/// person confirms. A chip comes and goes with the editor's quick motion, at once with Reduce Motion, and a removal
/// plays the haptic of a removal.
struct ChipsSection: View {
    let editor: EditorViewModel
    let section: EditorSection
    /// The section's title.
    let title: LocalizedStringResource
    /// What VoiceOver reads of the chip that adds one, which says what it adds; the chip shows "Add".
    let addLabel: LocalizedStringResource
    /// The accessibility identifier of each chip of the section.
    let actionIdentifier: String

    var body: some View {
        Section {
            FlowLayout {
                ForEach(editor.chips(in: section)) { chip in
                    ChipItem(editor: editor, section: section, chip: chip)
                        .accessibilityIdentifier(actionIdentifier)
                }
                Chip(.add("editor.chip.add", label: addLabel)) {
                    editor.addChip(to: section)
                }
                .accessibilityIdentifier("editor.add.\(section)")
            }
            // A row of the form that holds one button reads as that button, over the row's whole width: a tap in its
            // middle, where no chip is, then misses. A containing element keeps each chip an element of its own
            .accessibilityElement(children: .contain)
            .motion(.quick, value: editor.chips(in: section))
            .haptic(.removal, trigger: editor.removedChips)
            .sheet(item: openedChip) { opened in
                ChipSheet(editor: editor, chip: opened.entry)
            }
        } header: {
            Text(title)
        }
    }

    /// The chip of this section whose sheet is open; closing the sheet closes the chip.
    private var openedChip: Binding<OpenedChip?> {
        Binding {
            editor.openedChip.flatMap { $0.section == section ? OpenedChip(entry: $0) : nil }
        } set: { opened in
            if opened == nil { editor.closeChip() }
        }
    }
}

/// One chip of a section, with the moves and the delete of its context menu and of VoiceOver.
private struct ChipItem: View {
    let editor: EditorViewModel
    let section: EditorSection
    let chip: EditorChip

    var body: some View {
        let name = chip.name.words
        Chip(.item(name, level: level, spokenLevel: spokenLevel)) {
            editor.openChip(in: section, id: chip.id)
        }
        .contextMenu {
            if canMove(by: -1) {
                Button("editor.row.moveUp.named \(name)", symbol: .moveUp) { move(by: -1) }
            }
            if canMove(by: 1) {
                Button("editor.row.moveDown.named \(name)", symbol: .moveDown) { move(by: 1) }
            }
            Button("editor.row.delete.named \(name)", symbol: .delete, role: .destructive, action: remove)
        }
        .accessibilityActions {
            if canMove(by: -1) {
                Button("editor.row.moveUp.named \(name)") { move(by: -1) }
            }
            if canMove(by: 1) {
                Button("editor.row.moveDown.named \(name)") { move(by: 1) }
            }
        }
        .accessibilityAction(named: Text("editor.row.delete.named \(name)"), remove)
        .confirmationDialog(
            Text("editor.row.delete.title \(name)"), isPresented: asksToRemove, titleVisibility: .visible
        ) {
            Button("editor.row.delete", role: .destructive) { editor.confirmChipRemoval() }
            Button("editor.cancel", role: .cancel) { editor.cancelRemoval() }
        } message: {
            Text("editor.row.delete.message")
        }
    }

    /// The level after the name, "4/5"; none for a chip without one.
    private var level: LocalizedStringResource? {
        chip.level.map { level in "editor.chip.level \(level.value) \(level.scale)" }
    }

    /// The level as VoiceOver reads it, "Level 4 of 5".
    private var spokenLevel: LocalizedStringResource? {
        chip.level.map { level in "editor.chip.level.spoken \(level.value) \(level.scale)" }
    }

    private func remove() {
        editor.removeChip(in: section, id: chip.id)
    }

    /// Whether the chip can move `offset` places, earlier for a negative offset: the editor decides.
    private func canMove(by offset: Int) -> Bool {
        editor.canMoveRow(in: section, id: chip.id, by: offset)
    }

    private func move(by offset: Int) {
        editor.moveRow(in: section, id: chip.id, by: offset)
    }

    /// Whether the editor waits for the person to confirm the removal of this chip here, not in its sheet.
    private var asksToRemove: Binding<Bool> {
        Binding {
            editor.asksToRemoveChip(chip.id, inItsSheet: false)
        } set: { shown in
            if !shown { editor.cancelRemoval() }
        }
    }
}

/// The chip whose sheet is open, as a sheet's item: the sheet changes with the chip it shows.
private struct OpenedChip: Identifiable {
    let entry: EditorEntry
    var id: EditorEntry { entry }
}
