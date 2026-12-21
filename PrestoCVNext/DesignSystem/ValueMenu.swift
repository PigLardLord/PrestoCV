import SwiftUI

/// How a value menu shows its name and its value. A case says what the menu is; it carries no look value.
enum ValueMenuForm: CaseIterable {
    /// The name in front and the value in the tint, as the system draws a menu in a form
    case nameShown
    /// The value is the person's own word and not an action: it shows in grey, and the menu still opens on a tap
    case quietValue
    /// The value alone, in grey, on one line as wide as its words, beside other parts of a row that carries the name,
    /// such as the month beside the year of a date. VoiceOver still reads the name. At the accessibility text sizes,
    /// where the row puts its parts one under the other, the value breaks between its words rather than leave the screen.
    case valueAlone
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
    @Environment(\.dynamicTypeSize) private var textSize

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
        case .quietValue:
            menu
                .tint(Color.secondary)
        case .valueAlone where textSize.isAccessibilitySize:
            // "Nessun mese" is 391 points wide at the largest size: one line would leave a column of 360
            menu
                .tint(Color.secondary)
                .labelsHidden()
        case .valueAlone:
            // The part beside it yields: the value never breaks inside its words, as "No / mont / h" did (#698)
            menu
                .tint(Color.secondary)
                .labelsHidden()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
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
