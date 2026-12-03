import Testing
import PrestoCVPresentation

/// Where VoiceOver's focus goes once Done has put the keyboard away (#479): back to the field Done closed, once the bar
/// has folded, unless a field took the keyboard again meanwhile.
@Suite("Focus after Done")
struct FocusAfterDoneTests {
    @Test("Once the bar folds, VoiceOver's focus goes back to the field Done closed")
    func theFieldDoneClosedGetsTheFocus() {
        var focus = FocusAfterDone<String>()

        focus.done(leaving: "email")
        focus.keyboardFocusChanged(toAField: false)

        #expect(focus.barFolded() == "email", "Done closed the email field, so VoiceOver goes back to it")
    }

    @Test("The field is given once: a later fold moves VoiceOver nowhere")
    func theFieldIsGivenOnce() {
        var focus = FocusAfterDone<String>()
        focus.done(leaving: "email")

        let first = focus.barFolded()
        let second = focus.barFolded()

        #expect(first == "email", "the first fold after Done gives the field")
        #expect(second == nil, "a second fold, with no Done before it, must not move VoiceOver again")
    }

    @Test("A bar that folds without Done moves VoiceOver nowhere")
    func noDoneNoMove() {
        var focus = FocusAfterDone<String>()

        focus.keyboardFocusChanged(toAField: false)

        #expect(focus.barFolded() == nil, "the keyboard went away by other means, so VoiceOver stays where it is")
    }

    @Test("Done with no field of this kind moves VoiceOver nowhere")
    func doneWithoutAField() {
        var focus = FocusAfterDone<String>()

        focus.done(leaving: nil)

        #expect(focus.barFolded() == nil, "no field of this kind had the keyboard")
    }

    @Test("Done activated again while the bar folds keeps the field the first Done closed")
    func doneTwiceKeepsTheField() {
        var focus = FocusAfterDone<String>()
        focus.done(leaving: "email")

        focus.done(leaving: nil)

        #expect(focus.barFolded() == "email", "the second Done found no field with the keyboard, the first one did")
    }

    @Test("A field that takes the keyboard before the bar folds keeps VoiceOver where the person is")
    func aFieldTakingTheKeyboardWins() {
        var focus = FocusAfterDone<String>()
        focus.done(leaving: "email")
        focus.keyboardFocusChanged(toAField: false)

        focus.keyboardFocusChanged(toAField: true)

        #expect(focus.barFolded() == nil, "the person went on to another field, so VoiceOver must not be pulled back")
    }

    @Test("With a hardware keyboard the bar folds in the same update as Done, and the field is still given")
    func hardwareKeyboardFoldsAtOnce() {
        var focus = FocusAfterDone<String>()

        focus.done(leaving: "summary")
        let folded = focus.barFolded()
        focus.keyboardFocusChanged(toAField: false)

        #expect(folded == "summary", "the fold came before the focus change was seen, and still gives the field")
    }
}
