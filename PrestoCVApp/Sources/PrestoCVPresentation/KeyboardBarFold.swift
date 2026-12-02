/// When the bar above the on-screen keyboard (the Done button) folds away (#584). The bar is shown while a field of its
/// view has the focus. When it is no longer shown, it folds only once the keyboard is still: down, or up for a field of
/// another view. Folding it while the keyboard's own animation still moved it made UIKit start that animation twice, and
/// XCTest's count of running animations then stayed above zero, so every later step of a UI test waited until the test's
/// limit. The view forwards the focus and the keyboard's notices; the rule is here, where a test reaches it without a
/// screen.
///
/// What it accepts:
/// - It learns of the keyboard only from its notices. UIKit sends "will show" and "did show" each time another field
///   takes the focus, so a view that appears while the keyboard is already up learns of it when one of its fields takes
///   the focus. A view created with its field already focused and the keyboard up learns nothing before that focus
///   leaves: that first time, the bar folds at once, while the keyboard goes down.
/// - A notice can come before the focus it follows: the "will show" of a field of another view finds this bar still
///   shown. The "did show" that ends that change folds it, as the keyboard is then up and still.
/// - A hide cut short by the focus coming back may still end with a late "did hide": the "did show" that ends the
///   keyboard's way back up sets the fold right again.
/// - While it rides down with the keyboard, VoiceOver can still read the bar, for the time the keyboard takes.
public struct KeyboardBarFold: Hashable, Sendable {
    /// Where the on-screen keyboard is, from its notices.
    private enum Keyboard: Hashable, Sendable {
        /// Down, or a hardware keyboard: nothing moves the bar.
        case down
        /// Up, or on its way up: from its "will show" or "did show" notice to its "will hide" notice.
        case up
        /// On its way down: from its "will hide" notice to its "did hide" notice, or to a "will show" that turns it back.
        case goingDown
    }

    private var keyboard = Keyboard.down
    /// Whether the bar was shown while that keyboard was on screen: a keyboard raised for a field of another view leaves
    /// the bar of this one folded, and with no on-screen keyboard (a hardware keyboard) the bar folds as soon as it is
    /// not shown.
    private var wasShownWhileUp = false

    public init() {}

    /// Whether the bar is in the view, with its height and its ink: while shown, and after that until the keyboard it
    /// was shown over is still. A tap reaches it only while shown: that is the view's to apply.
    public func isInView(shown: Bool) -> Bool {
        shown || wasShownWhileUp
    }

    /// The keyboard will show, or changes while up (another field, another kind of keyboard), or turns back up while
    /// going down: `shown` is whether the bar is shown at that moment. A bar still in the view while the keyboard goes
    /// down stays when it turns back up for a field of another view, as the keyboard still moves: the "did show" that
    /// ends that rise folds it.
    public mutating func keyboardWillShow(shown: Bool) {
        wasShownWhileUp = shown || (keyboard == .goingDown && wasShownWhileUp)
        keyboard = .up
    }

    /// The keyboard has come to rest, up: `shown` is whether the bar is shown at that moment. A bar no longer shown folds
    /// now, as nothing moves it; but a "did show" of a rise that a hide overtook comes while the keyboard goes down, and
    /// then the bar waits for the "did hide". A "did show" also stands in for a "did hide" that came late.
    public mutating func keyboardDidShow(shown: Bool) {
        if keyboard == .down {
            keyboard = .up
        }
        if shown {
            wasShownWhileUp = true
        } else if keyboard == .up {
            wasShownWhileUp = false
        }
    }

    /// The keyboard will go down: the bar stays while it moves.
    public mutating func keyboardWillHide() {
        keyboard = .goingDown
    }

    /// The bar is shown or not any more: a field of its view took or gave up the focus.
    public mutating func shownChanged(to shown: Bool) {
        if shown && keyboard != .down {
            wasShownWhileUp = true
        }
    }

    /// The keyboard is down: nothing moves the bar any more, so it folds if it is not shown.
    public mutating func keyboardDidHide() {
        keyboard = .down
        wasShownWhileUp = false
    }
}
