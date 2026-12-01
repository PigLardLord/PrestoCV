import Testing
import PrestoCVPresentation

/// The bar above the on-screen keyboard folds only once the keyboard is still (down, or up for a field of another view),
/// never while the keyboard's own animation still moves it (#584).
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
        fold.keyboardDidShow(shown: true)

        fold.shownChanged(to: false)
        fold.keyboardWillHide()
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
        fold.keyboardWillHide()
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
        fold.keyboardWillHide()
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
        fold.keyboardWillHide()
        #expect(fold.isInView(shown: false))
    }

    @Test("a late did-hide of a hide the focus cut short is undone by the did-show that follows")
    func lateDidHideUndoneByDidShow() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        fold.keyboardWillHide()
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
        fold.keyboardWillHide()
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
        fold.keyboardWillHide()

        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        #expect(fold.isInView(shown: true))
        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))
    }

    @Test("the focus moving to another view's field after the keyboard's notice folds the bar once the keyboard is still")
    func noticeBeforeTheFocusMovesAway() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.keyboardDidShow(shown: true)

        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))

        fold.keyboardDidShow(shown: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("the did-show of a rise that a hide overtook keeps the bar until the keyboard is down")
    func didShowWhileGoingDownKeepsIt() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        fold.keyboardWillHide()

        fold.keyboardDidShow(shown: false)
        #expect(fold.isInView(shown: false))

        fold.keyboardDidHide()
        #expect(!fold.isInView(shown: false))
    }

    @Test("a keyboard turned back up ends the hide: the next move to another view's field folds the bar at its did-show")
    func showEndsTheHide() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        fold.keyboardWillHide()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)

        fold.keyboardWillShow(shown: true)
        fold.shownChanged(to: false)
        fold.keyboardDidShow(shown: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("a field of this view focused while the keyboard goes down keeps the bar until it is down")
    func focusWhileGoingDownKeepsIt() {
        var fold = KeyboardBarFold()
        fold.keyboardWillShow(shown: false)
        fold.keyboardWillHide()

        fold.shownChanged(to: true)
        fold.shownChanged(to: false)
        #expect(fold.isInView(shown: false))

        fold.keyboardDidHide()
        #expect(!fold.isInView(shown: false))
    }

    @Test("the keyboard turned back up for another view's field while it goes down keeps the bar until its did-show")
    func backUpForAnotherViewWhileGoingDownKeepsIt() {
        var fold = KeyboardBarFold()
        fold.shownChanged(to: true)
        fold.keyboardWillShow(shown: true)
        fold.keyboardDidShow(shown: true)
        fold.shownChanged(to: false)
        fold.keyboardWillHide()

        fold.keyboardWillShow(shown: false)
        #expect(fold.isInView(shown: false))

        fold.keyboardDidShow(shown: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("the keyboard turned back up for another view's field leaves a bar that was never shown folded")
    func backUpWhileGoingDownLeavesAFoldedBarFolded() {
        var fold = KeyboardBarFold()
        fold.keyboardWillShow(shown: false)
        fold.keyboardDidShow(shown: false)
        fold.keyboardWillHide()

        fold.keyboardWillShow(shown: false)
        #expect(!fold.isInView(shown: false))
    }

    @Test("a view that comes back on screen while the keyboard is up for another view's field keeps its bar folded")
    func backOnScreenWithAnotherViewsKeyboard() {
        var fold = KeyboardBarFold()
        fold.keyboardWillShow(shown: false)
        fold.keyboardDidShow(shown: false)

        fold.shownChanged(to: false)
        #expect(!fold.isInView(shown: false))
    }
}
