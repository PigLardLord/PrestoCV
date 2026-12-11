/// A way on the editor offers when its CV could not be opened, as a code the view words (R13).
public enum OpeningAction: Hashable, Sendable {
    /// Reads the CV again (`EditorViewModel.load()`).
    case retry
    /// Closes the editor (`ShellNavigationModel.discardEditor()`): nothing was opened, so nothing is lost.
    case close
}

extension OpeningStatus {
    /// The ways on the editor offers while its CV is not open, in the order it shows them, the way to take last: none while it opens or once it
    /// is open.
    public var actions: [OpeningAction] {
        switch self {
        case .failed: [.close, .retry]
        case .missing: [.close]
        case .opening, .open: []
        }
    }
}

extension OpeningAction {
    /// How the way stands beside the others: reading again is the way to take; closing drops nothing.
    public var emphasis: ActionEmphasis {
        switch self {
        case .retry: .preferred
        case .close: .standard
        }
    }
}
