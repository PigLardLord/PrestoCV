import PrestoCVPresentation
import SwiftUI

/// The fields of a view that Done works on, by one name for the two focuses: the keyboard's, which Done takes off the
/// field the person types in, and VoiceOver's, which goes back to that field once the keyboard is gone (#479). A view
/// gives its `DoneFields`; a test gives its own, as XCUITest cannot read VoiceOver's focus.
@MainActor
protocol DoneFocus {
    associatedtype Field: Hashable
    /// The field the person types in; nil when none of these fields has the keyboard.
    var typing: Field? { get }
    /// Takes the keyboard's focus off the field, which puts the keyboard away.
    func putKeyboardAway()
    /// Gives VoiceOver's focus to `field`.
    func speak(_ field: Field)
}

/// A view's fields as Done works on them: the field with the keyboard, which the view's body reads from its own focus,
/// and the focuses of the same fields, which Done changes.
@MainActor
struct DoneFields<Field: Hashable>: DoneFocus {
    let typing: Field?
    private let focus: FieldFocus<Field>

    /// - Parameters:
    ///   - typing: The field with the keyboard, which the view's body reads from its own focus.
    ///   - focus: The focuses of the same fields.
    init(typing: Field?, in focus: FieldFocus<Field>) {
        self.typing = typing
        self.focus = focus
    }

    func putKeyboardAway() {
        focus.keyboard.wrappedValue = nil
    }

    func speak(_ field: Field) {
        focus.voiceOver.wrappedValue = field
    }
}

/// Where VoiceOver goes once Done has put the keyboard away, as `FocusAfterDone` answers: the view keeps it in its
/// state and gives it to `doneAboveTheKeyboard` (#608). The alias lets the tests name it without importing
/// `PrestoCVPresentation`, which R1 keeps out of the test target.
typealias AfterDone<Field: Hashable> = FocusAfterDone<Field>

/// A field of one of two kinds, such as the editor's details and its rows' fields.
enum FieldOfTwoKinds<First: Hashable, Second: Hashable>: Hashable {
    case first(First)
    case second(Second)
}

/// The fields of two kinds a view gives Done, such as the editor's details and its rows' fields, which have a focus
/// each: one field of either kind has the keyboard at a time.
@MainActor
struct DoneFocusPair<First: DoneFocus, Second: DoneFocus>: DoneFocus {
    typealias Field = FieldOfTwoKinds<First.Field, Second.Field>

    let first: First
    let second: Second

    var typing: Field? {
        first.typing.map(Field.first) ?? second.typing.map(Field.second)
    }

    func putKeyboardAway() {
        first.putKeyboardAway()
        second.putKeyboardAway()
    }

    func speak(_ field: Field) {
        switch field {
        case .first(let field): first.speak(field)
        case .second(let field): second.speak(field)
        }
    }
}

extension View {
    /// Puts the Done bar above the keyboard while a field of `focus` has the keyboard (`aboveTheKeyboard`), and gives
    /// VoiceOver's focus back to the field Done closed once the bar has folded, the keyboard gone (#479). Where the
    /// focus goes is `FocusAfterDone`'s answer; the view states only its fields, and keeps the answer in its state.
    /// Done reads the field before it takes the keyboard away: once taken, no field has it, and VoiceOver would have
    /// nowhere to go back to.
    ///
    /// The view keeps `afterDone`, not a view modifier: kept in a modifier's own state, even one SwiftUI does not
    /// watch, it left Done out of the accessibility hit test while a field lay under the bar, the hit test finding the
    /// field (#608).
    ///
    /// - Parameters:
    ///   - title: The words of the Done button, which the feature gives.
    ///   - focus: The fields Done works on.
    ///   - afterDone: Where VoiceOver goes once the bar has folded, from the view's state.
    func doneAboveTheKeyboard<Focus: DoneFocus>(
        _ title: LocalizedStringResource, focus: Focus, afterDone: Binding<AfterDone<Focus.Field>>
    ) -> some View {
        let typing = focus.typing != nil
        return aboveTheKeyboard(shown: typing) {
            KeyboardDoneBar(title) {
                afterDone.wrappedValue.done(leaving: focus.typing)
                focus.putKeyboardAway()
            }
        } folded: {
            if let field = afterDone.wrappedValue.barFolded() { focus.speak(field) }
        }
        .onChange(of: typing) { _, typing in afterDone.wrappedValue.keyboardFocusChanged(toAField: typing) }
    }

    /// Puts the Done bar above the keyboard as `doneAboveTheKeyboard(_:focus:afterDone:)` does, for fields of two
    /// kinds: VoiceOver goes back to the field Done closed, of either kind.
    func doneAboveTheKeyboard<First: DoneFocus, Second: DoneFocus>(
        _ title: LocalizedStringResource, focus first: First, _ second: Second,
        afterDone: Binding<AfterDone<FieldOfTwoKinds<First.Field, Second.Field>>>
    ) -> some View {
        doneAboveTheKeyboard(title, focus: DoneFocusPair(first: first, second: second), afterDone: afterDone)
    }
}
