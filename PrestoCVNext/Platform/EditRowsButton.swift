import SwiftUI

extension View {
    /// Puts the Edit button in the bar: while it reads Done, each row shows the system's delete control, and each row
    /// that can move a handle to drag it. It is off while no section has a row, except while it reads Done, so that
    /// edit mode can always be left. A Mac moves a row by a drag with no edit mode, so there it changes nothing.
    func editRowsButton(editsRows: Bool) -> some View {
        #if os(iOS)
        toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditRowsButton(editsRows: editsRows)
            }
        }
        #else
        self
        #endif
    }

    /// Shows the view where the Edit button is, on iOS: a hint that names the button. A Mac has no Edit button, so
    /// there it shows nothing.
    @ViewBuilder
    func besideTheEditButton() -> some View {
        #if os(iOS)
        self
        #else
        EmptyView()
        #endif
    }

    /// Lets a row move while `canMove` holds, and on iOS only while the Edit button reads Done. A row that could move
    /// with edit mode off would be lifted for a drag by the same touch and hold that opens its context menu, and that lift
    /// stays paused for as long as the menu is open: the app never comes to rest, and a UI test waits on it for two
    /// minutes (#584). A Mac moves a row by a drag with no edit mode.
    func rowMoves(when canMove: Bool) -> some View {
        modifier(RowMoves(canMove: canMove))
    }
}

/// Whether a row can move: on iOS only in edit mode.
private struct RowMoves: ViewModifier {
    let canMove: Bool
    #if os(iOS)
    @Environment(\.editMode) private var editMode
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content.moveDisabled(!canMove || editMode?.wrappedValue.isEditing != true)
        #else
        content.moveDisabled(!canMove)
        #endif
    }
}

#if os(iOS)
/// The system's Edit button, off while there is no row to edit and edit mode is off.
private struct EditRowsButton: View {
    let editsRows: Bool
    @Environment(\.editMode) private var editMode

    var body: some View {
        EditButton()
            // Only while it reads Done, which the bar fills: Edit is text, and stays in the accent
            .tint(editMode?.wrappedValue.isEditing == true ? Color.filledControl : nil)
            .disabled(!editsRows && editMode?.wrappedValue.isEditing != true)
            .accessibilityIdentifier("editor.edit")
    }
}
#endif
