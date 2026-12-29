/// An action of the menu of the editor's bar (#696), as a code the view words (R13).
public enum EditorMenuAction: Hashable, Sendable, CaseIterable {
    /// Opens the page of the personal details with the keyboard in the CV's title field.
    case rename
    /// Turns on the rows' edit mode: each row shows the system's delete control, and each row that can move a handle to
    /// drag it.
    case reorder
}

extension EditorViewModel {

    /// The menu's actions, in the order it shows them. Where a row moves by a drag with no edit mode, as on a Mac,
    /// there is no Reorder.
    public func menuActions(rowsMoveInEditMode: Bool) -> [EditorMenuAction] {
        rowsMoveInEditMode ? [.rename, .reorder] : [.rename]
    }

    /// Whether the action is on: Rename always; Reorder while some section has a row (`editsRows`) and edit mode is
    /// off.
    public func canPerform(_ action: EditorMenuAction) -> Bool {
        switch action {
        case .rename: true
        case .reorder: editsRows && !isReordering
        }
    }

    /// Does the action, when it is on: Rename opens the page of the personal details (`isDetailsOpen`) and asks for the
    /// focus in its title field (`fieldToFocus`), Reorder turns edit mode on (`isReordering`).
    public func perform(_ action: EditorMenuAction) {
        guard canPerform(action) else { return }
        switch action {
        case .rename:
            // From the page of the ready lines too, where Back then leads to the form
            closeReadyLines()
            isDetailsOpen = true
            fieldToFocus = .title
        case .reorder: isReordering = true
        }
    }

    /// The view has put the focus in the field it was asked for: no field waits for it.
    public func fieldWasFocused() {
        fieldToFocus = nil
    }

    /// The person ended edit mode (Done).
    public func stopReordering() {
        isReordering = false
    }
}
