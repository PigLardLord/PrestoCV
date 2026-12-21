import Testing
import PrestoCVPresentation

/// The "…" menu of the editor's bar (#696): Rename takes the person to the CV's title field, and Reorder turns on the
/// rows' edit mode, where a row moves in edit mode.
@MainActor
@Suite("Editor menu")
struct EditorMenuTests {

    @Test("the menu offers Rename then Reorder where rows move in edit mode, Rename alone where they move by a drag")
    func actionsWhereRowsMove() {
        let editor = Editing().editor(.blank)

        #expect(editor.menuActions(rowsMoveInEditMode: true) == [.rename, .reorder])
        #expect(editor.menuActions(rowsMoveInEditMode: false) == [.rename])
    }

    @Test("Reorder is off while no section has a row, and does nothing then; one row of any section turns it on")
    func reorderNeedsARow() {
        let editor = Editing().editor(.blank)
        #expect(editor.canPerform(.rename))
        #expect(!editor.canPerform(.reorder), "no section has a row")

        editor.perform(.reorder)
        #expect(!editor.isReordering, "Reorder that is off turns nothing on")

        editor.addRow(to: .interests)
        editor.rowWasShown()
        #expect(editor.canPerform(.reorder), "one interest is a row to delete")
    }

    @Test("Reorder turns edit mode on and is off while it is on; Done turns it off")
    func reorderThenDone() {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .skills)
        editor.rowWasShown()
        #expect(!editor.isReordering)

        editor.perform(.reorder)
        #expect(editor.isReordering)
        #expect(!editor.canPerform(.reorder), "edit mode is on already")

        editor.stopReordering()
        #expect(!editor.isReordering)
        #expect(editor.canPerform(.reorder))
    }

    @Test("edit mode stays on when its last row goes, so that Done can still end it")
    func editModeOutlivesTheLastRow() throws {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .skills)
        let row = try #require(editor.addedRow)
        editor.rowWasShown()
        editor.perform(.reorder)

        // A blank row goes at once
        editor.removeRow(in: .skills, id: row)

        #expect(!editor.editsRows)
        #expect(editor.isReordering, "Done still ends edit mode")
        editor.stopReordering()
        #expect(!editor.isReordering)
    }

    @Test("Rename asks once for the focus in the title field, until the view reports it focused")
    func renameAsksForTheTitleField() {
        let editor = Editing().editor(.blank)
        #expect(editor.fieldToFocus == nil)

        editor.perform(.rename)
        #expect(editor.fieldToFocus == .title)

        editor.fieldWasFocused()
        #expect(editor.fieldToFocus == nil)
        #expect(!editor.isReordering, "Rename turns no edit mode on")
    }
}
