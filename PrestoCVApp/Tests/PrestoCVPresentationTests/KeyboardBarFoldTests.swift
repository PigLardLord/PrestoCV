import Testing
import PrestoCVPresentation

/// The bar above the on-screen keyboard folds only once the keyboard is down, never while the keyboard's own animation
/// still moves it (#584).
@Suite("Keyboard bar fold")
struct KeyboardBarFoldTests {

    @Test("a shown bar is in the view, with or without a keyboard")
    func shownIsInView() {
        var fold = KeyboardBarFold()
        #expect(fold.isInView(shown: true))
        fold.keyboardWillShow(shown: true)
        #expect(fold.isInView(shown: true))
    }

    @Test("with no bar shown and no keyboard, nothing is in the view")
    func nothingShownIsFolded() {
        #expect(!KeyboardBarFold().isInView(shown: false))
    }

    @Test("when the focus leaves, the bar stays while the keyboard goes down and folds once it is down")
    func lingersUntilTheKeyboardIsDown() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)

        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))

        fold.keyboardDidHide()
        #expect(!fold.isInView(shown: false))
    }

    @Test("the keyboard's notice may come before the focus: the bar still stays while the keyboard goes down")
    func keyboardBeforeTheFocus() {
        var fold = KeyboardBarFold()
        fold.keyboardWillShow(shown: false)
        fold.shownChanged(to: true)

        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))

        fold.keyboardDidHide()
        #expect(!fold.isInView(shown: false))
    }

    @Test("with no on-screen keyboard (a hardware keyboard), the bar folds as soon as the focus leaves")
    func noKeyboardFoldsAtOnce() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        #expect(fold.isInView(shown: true))

        fold.shownChanged(to: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("a keyboard raised for a field of another view leaves this view's bar folded")
    func anotherViewsKeyboardKeepsItFolded() {
        var fold = KeyboardBarFold()
        fold.keyboardWillShow(shown: false)
        #expect(!fold.isInView(shown: false))
        fold.keyboardDidShow(shown: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("after the keyboard is down, a field focused with a hardware keyboard folds the bar as soon as it leaves")
    func hardwareKeyboardAfterTheOnScreenOne() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        fold.keyboardDidHide()

        fold.shownChanged(to: true)
        fold.shownChanged(to: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("a keyboard already up when a field of this view takes the focus keeps the bar while it goes down")
    func keyboardAlreadyUp() {
        var fold = KeyboardBarFold()
        fold.keyboardDidShow(shown: false)
        fold.shownChanged(to: true)

        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))
    }

    @Test("a late did-hide of a hide the focus cut short is undone by the did-show that follows")
    func lateDidHideUndoneByDidShow() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)

        fold.keyboardDidHide()
        fold.keyboardDidShow(shown: true)
        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))
    }

    @Test("a keyboard that stays up for another view's field folds the bar at its next notice")
    func keyboardKeptForAnotherViewFolds() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)

        fold.shownChanged(to: false)
        fold.keyboardWillShow(shown: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("after the keyboard is down, the next keyboard starts afresh")
    func eachKeyboardStartsAfresh() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        fold.keyboardDidHide()

        fold.keyboardWillShow(shown: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("the focus coming back while the keyboard goes down keeps the bar")
    func focusBackWhileGoingDown() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)

        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        #expect(fold.isInView(shown: true))
        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))
    }
}
