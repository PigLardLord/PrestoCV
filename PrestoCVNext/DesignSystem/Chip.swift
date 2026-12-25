import SwiftUI

/// What a chip shows: an item the person made, or the words that add one.
enum ChipContent {
    /// The person's text, and the level of a skill after it in grey, when it has one; `spokenLevel` is what VoiceOver
    /// reads of that level, as the chip's value ("Galenica", "Level 4 of 5")
    case item(String, level: LocalizedStringResource?, spokenLevel: LocalizedStringResource?)
    /// A plus and short words that add an item; VoiceOver reads `label`, which says what it adds ("Add skill")
    case add(LocalizedStringResource, label: LocalizedStringResource)
}

/// One entry of the menu a long press on a chip opens.
struct ChipMenuItem {
    let title: LocalizedStringKey
    let symbol: Symbol
    var role: ButtonRole?
    let action: () -> Void
}

/// A small capsule that stands among others of its kind and opens what it names, such as a skill in the editor
/// (#697): the person's text on one line, cut at its end where the line is too short, and a skill's level after it in
/// grey; or a plus and the words that add one. At the accessibility text sizes the text wraps instead, so that a large
/// text hides none of it. The capsule is a little shorter than a tap target, and its tap target
/// is a tap target tall and at least as wide: the whole chip and the room above and under it take the tap. It grows
/// with the text. VoiceOver reads the text as the chip's name and the level as its value; Voice Control takes the words
/// on screen too. Chips stand side by side in a `FlowLayout`. A chip with a menu opens it on a long press: the menu is
/// the chip's own control, because a form row that holds several context menus opens the first one for all of them.
struct Chip: View {
    private let content: ChipContent
    private let action: () -> Void
    /// What the chip's menu holds; empty for a chip with no menu.
    private let menu: [ChipMenuItem]
    @Environment(\.dynamicTypeSize) private var textSize

    /// A chip that does `action` on a tap and, when `menu` has entries, opens them on a long press.
    init(_ content: ChipContent, menu: [ChipMenuItem] = [], action: @escaping () -> Void) {
        self.content = content
        self.menu = menu
        self.action = action
    }

    var body: some View {
        control
            .buttonStyle(.borderless)
            .accessibilityLabel(spokenName)
            .accessibilityValue(spokenValue)
            .accessibilityInputLabels(inputLabels)
            // A form row that holds one chip reads as a button as wide as the row; a tap still lands on the chip
            .accessibilityActivationPoint(.center)
    }

    @ViewBuilder
    private var control: some View {
        if menu.isEmpty {
            Button(action: action) {
                capsule
            }
        } else {
            Menu {
                ForEach(menu.indices, id: \.self) { index in
                    let item = menu[index]
                    Button(role: item.role, action: item.action) {
                        Label(item.title, symbol: item.symbol)
                    }
                }
            } label: {
                capsule
            } primaryAction: {
                action()
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
        }
    }

    private var capsule: some View {
        words
            .lineLimit(textSize.isAccessibilitySize ? nil : 1)
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.chipInk)
            .padding(.horizontal, ChipSize.inset)
            .padding(.vertical, Spacing.tight)
            .frame(minWidth: TapTarget.minimumHeight, minHeight: ChipSize.height)
            // Round ends on one line; on more lines corners that leave the words clear
            .background(Color.chipFill, in: .rect(cornerRadius: CornerRadius.card))
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(.rect)
    }

    @ViewBuilder
    private var words: some View {
        switch content {
        case .item(let name, let level, _):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.tight) {
                Text(verbatim: name)
                    .font(.detail)
                    .truncationMode(.tail)
                if let level {
                    Text(level)
                        .font(.note)
                        .foregroundStyle(Color.chipLevelInk)
                        .layoutPriority(1)
                }
            }
        case .add(let words, _):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.tight) {
                Image(symbol: .add)
                    .font(.note)
                Text(words)
                    .font(.detail)
            }
        }
    }

    private var spokenName: Text {
        switch content {
        case .item(let name, _, _): Text(verbatim: name)
        case .add(_, let label): Text(label)
        }
    }

    private var spokenValue: Text {
        switch content {
        case .item(_, _, .some(let level)): Text(level)
        case .item(_, _, .none), .add: Text(verbatim: "")
        }
    }

    private var inputLabels: [Text] {
        switch content {
        case .item(let name, _, _): [Text(verbatim: name)]
        case .add(let words, let label): [Text(words), Text(label)]
        }
    }
}

#if DEBUG
#Preview {
    FlowLayout {
        Chip(.item("Farmacovigilanza", level: nil, spokenLevel: nil)) {}
        Chip(.add("editor.chip.add", label: "editor.add.skill")) {}
    }
    .padding()
}
#endif
