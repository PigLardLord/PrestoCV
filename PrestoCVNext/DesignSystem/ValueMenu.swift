import SwiftUI

/// How a value menu shows its name and its value. A case says what the menu is; it carries no look value.
enum ValueMenuForm: CaseIterable {
    /// The name in front and the value in the tint, as the system draws a menu in a form
    case nameShown
    /// The name is not on screen, because a label above the menu says it. VoiceOver still reads the name.
    case nameHidden
    /// The value is the person's own word and not an action: it shows in grey, and the menu still opens on a tap
    case quietValue
}

/// A menu that carries its chosen value: the system's picker in its menu style, at least as tall as a tap target.
/// The caller gives the name, the selection and the choices, each with its tag; how a value menu looks is written
/// here once. The name is a key of the catalogue, or a string resource where the screen holds one. The identifier
/// stays with the caller.
struct ValueMenu<Value: Hashable, Choices: View>: View {
    @Binding private var selection: Value
    private let name: Text
    private let form: ValueMenuForm
    private let choices: Choices

    init(
        _ name: LocalizedStringKey, selection: Binding<Value>, form: ValueMenuForm, @ViewBuilder choices: () -> Choices
    ) {
        _selection = selection
        self.name = Text(name)
        self.form = form
        self.choices = choices()
    }

    /// The same, for a name the screen holds as a string resource.
    init(
        name: LocalizedStringResource, selection: Binding<Value>, form: ValueMenuForm,
        @ViewBuilder choices: () -> Choices
    ) {
        _selection = selection
        self.name = Text(name)
        self.form = form
        self.choices = choices()
    }

    var body: some View {
        styled
            .frame(minHeight: TapTarget.minimumHeight)
    }

    @ViewBuilder
    private var styled: some View {
        switch form {
        case .nameShown:
            menu
        case .nameHidden:
            menu
                .labelsHidden()
        case .quietValue:
            menu
                .tint(Color.secondary)
        }
    }

    private var menu: some View {
        Picker(selection: $selection) {
            choices
        } label: {
            name
        }
        .pickerStyle(.menu)
    }
}
