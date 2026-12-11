/// How a way on stands beside the others a notice offers (HIG: Buttons), as a code the view draws: the way to take, which
/// keeps what the person made; another way; or a way that drops what the person made, which never looks like the way to
/// take.
public enum ActionEmphasis: Hashable, Sendable {
    /// The way to take: the one that keeps the person's work. A notice offers at most one.
    case preferred
    /// Another way, which drops nothing.
    case standard
    /// A way that drops what the person made.
    case destructive
}
