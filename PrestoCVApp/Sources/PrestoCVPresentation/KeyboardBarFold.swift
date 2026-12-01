/// When the bar above the on-screen keyboard (the Done button) folds away (#584). The bar is shown while a field of its
/// view has the focus. The focus leaves as the keyboard starts to go down, but the bar folds only once the keyboard is
/// down: folding it while the keyboard's own animation still moves it made UIKit start that animation twice, and XCTest's
/// count of running animations then stayed above zero, so every later step of a UI test waited until the test's limit.
/// The view forwards the focus and the keyboard's notices; the rule is here, where a test reaches it without a screen.
///
/// What it accepts:
/// - It learns of the keyboard only from its notices. UIKit sends "will show" and "did show" each time another field
///   takes the focus, so a view that appears while the keyboard is already up learns of it when one of its fields takes
///   the focus. A view created with its field already focused and the keyboard up learns nothing before that focus
///   leaves: that first time, the bar folds at once, while the keyboard goes down.
/// - A "did hide" that never comes (a hide cut short by the focus coming back) is made up for by the "did show" that
///   ends the keyboard's way back up; until a notice comes, the bar stays in the view, folded only to taps.
/// - While it rides down with the keyboard, VoiceOver can still read the bar, for the time the keyboard takes.
public struct KeyboardBarFold: Hashable, Sendable {
    /// Whether the on-screen keyboard is up or on its way up, from its "will show" or "did show" notice to its "did
    /// hide" notice.
    private var keyboardIsUp = false
    /// Whether the bar was shown while that keyboard was up: a keyboard raised for a field of another view leaves the bar
    /// of this one folded, and with no on-screen keyboard (a hardware keyboard) the bar folds as soon as it is not shown.
    private var wasShownWhileUp = false

    public init() {}

    /// Whether the bar is in the view, with its height and its ink: while shown, and after that while the keyboard it
    /// was shown over is still going down. A tap reaches it only while shown: that is the view's to apply.
    public func isInView(shown: Bool) -> Bool {
        shown || wasShownWhileUp
    }

    /// The keyboard will show, or changes while up (another field, another kind of keyboard): `shown` is whether the
    /// bar is shown at that moment.
    public mutating func keyboardWillShow(shown: Bool) {
        keyboardIsUp = true
        wasShownWhileUp = shown
    }

    /// The keyboard is up and still: `shown` is whether the bar is shown at that moment. It keeps what an earlier notice
    /// learnt, and stands in for a "did hide" that a focus coming back cut short.
    public mutating func keyboardDidShow(shown: Bool) {
        keyboardIsUp = true
        if shown {
            wasShownWhileUp = true
        }
    }

    /// The bar is shown or not any more: a field of its view took or gave up the focus.
    public mutating func shownChanged(to shown: Bool) {
        if shown && keyboardIsUp {
            wasShownWhileUp = true
        }
    }

    /// The keyboard is down: nothing moves the bar any more, so it folds if it is not shown.
    public mutating func keyboardDidHide() {
        keyboardIsUp = false
        wasShownWhileUp = false
    }
}
