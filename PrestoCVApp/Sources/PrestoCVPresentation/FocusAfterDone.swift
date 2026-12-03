/// Which field VoiceOver's focus goes back to once Done has put the keyboard away (#479). Done takes the keyboard's
/// focus off the field, and with no field to go to, VoiceOver's focus fell where the system chose: the top of the
/// screen, or the bar folding away. The view tells it which field Done closed, whether a field takes the keyboard
/// again, and when the bar has folded; it answers the field to give VoiceOver's focus to, once.
///
/// What it accepts:
/// - The bar folds once the keyboard is down (`KeyboardBarFold`), or at once with a hardware keyboard: either way the
///   field is answered when the bar folds, never while the keyboard still moves.
/// - A field that takes the keyboard before the bar folds means the person went on: VoiceOver stays where they are.
/// - Done activated again while the bar folds finds no field with the keyboard: the field the first Done closed stays
///   the one to go back to (#608).
public struct FocusAfterDone<Field: Hashable>: Hashable {
    private var field: Field?

    public init() {}

    /// Done closed the keyboard of `field`; nil when no field of this kind had it, which keeps a field an earlier Done
    /// closed and the bar has not yet given.
    public mutating func done(leaving field: Field?) {
        if let field { self.field = field }
    }

    /// Whether a field has the keyboard's focus now. A field that takes it after Done leaves VoiceOver where it is.
    public mutating func keyboardFocusChanged(toAField: Bool) {
        if toAField { field = nil }
    }

    /// The bar has folded, the keyboard gone: the field VoiceOver's focus goes to, once; nil when Done closed none.
    public mutating func barFolded() -> Field? {
        defer { field = nil }
        return field
    }
}

extension FocusAfterDone: Sendable where Field: Sendable {}
