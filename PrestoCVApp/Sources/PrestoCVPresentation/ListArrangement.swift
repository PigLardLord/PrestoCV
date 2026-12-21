/// Where the list of CVs stands, which decides how it arranges its CVs: a phone shows the list alone, a pad and a Mac
/// show it as a sidebar beside the editor.
public enum ListDevice: Hashable, Sendable {
    case phone
    case pad
    case mac
}

/// How the list arranges its CVs (#694).
public enum ListArrangement: Hashable, Sendable {
    /// No CV: the ways to start.
    case empty
    /// Rows alone, as a sidebar beside the editor shows them.
    case rows
    /// The one CV on a page of its own, large.
    case oneCV
    /// The CV saved last as a card, then the others as rows.
    case cardAndOthers
}

/// A change of the list the store took, for the view to give its haptic: once per change, never on the tap nor on a
/// failure.
public struct CompletedChange: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case duplicated
        case deleted
    }

    public let kind: Kind
    /// Tells two changes of the same kind apart.
    let number: Int
}
