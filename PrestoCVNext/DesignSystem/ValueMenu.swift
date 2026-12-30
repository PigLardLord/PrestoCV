import SwiftUI

/// How a value menu shows its name and its value. A case says what the menu is; it carries no look value.
enum ValueMenuForm: CaseIterable {
    /// The name in front and the value in the tint, as the system draws a menu in a form
    case nameShown
    /// The value is the person's own word and not an action: it shows in grey, and the menu still opens on a tap. A
    /// value too long for the line goes under the name, at the name's leading edge; the arrows stay at the far side.
    case quietValue
    /// The value alone, in grey, on one line as wide as its words, beside other parts of a row that carries the name,
    /// such as the month beside the year of a date. VoiceOver still reads the name. At the accessibility text sizes,
    /// where the row puts its parts one under the other, the value breaks between its words rather than leave the screen.
    case valueAlone
}

/// A menu that carries its chosen value, at least as tall as a tap target. It is the system's picker in its menu style;
/// a quiet value is a menu that holds the picker, behind a label drawn here, so that a long value can wrap.
/// The caller gives the name, the selection and the choices, each with its tag; how a value menu looks is written
/// here once. The name is a key of the catalogue, or a string resource where the screen holds one. The identifier
/// stays with the caller. A quiet value alone in its row of a form opens with a tap anywhere on the row; one that shares
/// its row with a field, as the caller says, leaves the field its taps.
struct ValueMenu<Value: Hashable, Choices: View>: View {
    @Binding private var selection: Value
    private let name: Text
    private let form: ValueMenuForm
    private let sharesItsRow: Bool
    private let choices: Choices
    @Environment(\.dynamicTypeSize) private var textSize

    init(
        _ name: LocalizedStringKey, selection: Binding<Value>, form: ValueMenuForm, sharesItsRow: Bool = false,
        @ViewBuilder choices: () -> Choices
    ) {
        _selection = selection
        self.name = Text(name)
        self.form = form
        self.sharesItsRow = sharesItsRow
        self.choices = choices()
    }

    /// The same, for a name the screen holds as a string resource.
    init(
        name: LocalizedStringResource, selection: Binding<Value>, form: ValueMenuForm, sharesItsRow: Bool = false,
        @ViewBuilder choices: () -> Choices
    ) {
        _selection = selection
        self.name = Text(name)
        self.form = form
        self.sharesItsRow = sharesItsRow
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
            nameAndValueMenu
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

    /// The menu behind a label of the app. The system's own label is a button with margins of its own: a value that
    /// wraps stands indented under its name, and is drawn taller than the row is told, so the name loses the space
    /// above it, and at the largest text the name and most of the value are cut. The row lays this label out as its
    /// other rows: the value at the far side, or under the name when the line cannot hold both. The arrows stand at the
    /// far side of the row either way.
    private var nameAndValueMenu: some View {
        Menu {
            picker
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            HStack(spacing: Spacing.tight) {
                LabeledContent {
                    chosen
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(Color.secondary)
                } label: {
                    name
                        .foregroundStyle(Color.primary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(symbol: .opensMenu)
                    .font(.note)
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .padding(margins, Spacing.large)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        // The menu takes the taps on the margins of its row, which are narrower than this and cut it; the words stay
        // where they are
        .padding(margins, -Spacing.large)
        // VoiceOver reads the name and the value; who speaks to Voice Control says the name alone
        .accessibilityInputLabels([name])
    }

    /// The sides where nothing but the margin of the row is beside the menu.
    private var margins: Edge.Set {
        sharesItsRow ? .horizontal : .all
    }

    /// The words of the choice that is selected; none when no choice has the selection's tag.
    private var chosen: some View {
        Group(subviews: choices) { choices in
            choices.first { $0.containerValues.tag(for: Value.self) == selection }
        }
    }

    private var menu: some View {
        picker
            .pickerStyle(.menu)
    }

    private var picker: some View {
        Picker(selection: $selection) {
            choices
        } label: {
            name
        }
    }
}
