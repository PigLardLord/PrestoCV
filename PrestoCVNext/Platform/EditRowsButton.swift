import SwiftUI

/// Where a row moves: on iOS in edit mode, which the editor's menu turns on (Reorder); a Mac moves a row by a drag,
/// with no edit mode.
enum RowEditing {
    #if os(iOS)
    static let movesRowsInEditMode = true
    #else
    static let movesRowsInEditMode = false
    #endif
}

extension View {
    /// Turns the rows' edit mode on and off with `isOn` (#696): while it is on, each row shows the system's delete
    /// control, each row that can move a handle to drag it, and the bar shows the system's Done, which turns it off.
    /// Edit mode is the system's own, so a swipe that deletes a row keeps working as it does. A Mac moves a row by a
    /// drag with no edit mode, so there it changes nothing.
    func rowEditing(isOn: Binding<Bool>) -> some View {
        #if os(iOS)
        modifier(RowEditing.EditModeSync(isOn: isOn))
        #else
        self
        #endif
    }

    /// Shows the view where a row moves in edit mode, on iOS: a hint that names the menu's Reorder. A Mac has no edit
    /// mode, so there it shows nothing.
    @ViewBuilder
    func whereRowsMoveInEditMode() -> some View {
        #if os(iOS)
        self
        #else
        EmptyView()
        #endif
    }

    /// Lets a row move while `canMove` holds, and on iOS only in edit mode. A row that could move with edit mode off
    /// would be lifted for a drag by the same touch and hold that opens its context menu, and that lift stays paused
    /// for as long as the menu is open: the app never comes to rest, and a UI test waits on it for two minutes (#584).
    /// A Mac moves a row by a drag with no edit mode.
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
extension RowEditing {
    /// The edit mode of the rows, which follows `isOn` alone: the rows read it as on while `isOn` holds, whatever the
    /// form writes, and only the bar's Done turns `isOn` off. Kept in step with the system's own edit mode instead, it
    /// went off as a row's minus asked whether to delete the row, while the person was still reordering (#696). With
    /// `isOn` off, the form keeps the short edit mode of a swipe that deletes a row, as the system's own does.
    fileprivate struct EditModeSync: ViewModifier {
        @Binding var isOn: Bool
        /// The mode the form wrote while `isOn` was off: a swipe's short edit mode, or none
        @State private var swipe = EditMode.inactive

        func body(content: Content) -> some View {
            content
                .toolbar {
                    if isOn {
                        ToolbarItem(placement: .topBarTrailing) {
                            DoneButton()
                                .environment(\.editMode, done)
                        }
                    }
                }
                .environment(\.editMode, rows)
                .onChange(of: isOn) { swipe = .inactive }
        }

        /// The edit mode the rows read: on while `isOn` holds, else the swipe's. The form never turns edit mode on.
        private var rows: Binding<EditMode> {
            Binding<EditMode> {
                isOn ? .active : swipe
            } set: { mode in
                if !isOn { swipe = mode == .active ? .inactive : mode }
            }
        }

        /// The edit mode Done reads: on, as long as it shows. Its tap, which writes it off, turns `isOn` off.
        private var done: Binding<EditMode> {
            Binding<EditMode> {
                .active
            } set: { mode in
                if mode != .active { isOn = false }
            }
        }
    }
}

/// The system's Done of edit mode, which the bar fills. It is the system's Edit button, shown only in edit mode, which
/// it reads as on until the bar has taken it away.
private struct DoneButton: View {
    @Environment(\.editMode) private var editMode

    var body: some View {
        EditButton()
            .tint(editMode?.wrappedValue.isEditing == true ? Color.filledControl : nil)
            .accessibilityIdentifier("editor.edit")
    }
}
#endif
