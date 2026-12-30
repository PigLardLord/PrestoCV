import SwiftUI

/// A small button inside a row or a card, such as the one that puts a phrase in the CV (#720): its words on a capsule,
/// filled with the accent for the way to take (`.preferred`) and grey for another way. Off, it is grey and its words
/// are too. The capsule is shorter than a tap target, and the room above and under it takes the tap too. It takes its
/// own tap, so that in a row of a list it never selects the row. It grows with the text. It never removes anything, so
/// the destructive emphasis looks as the standard one.
struct MiniButton: View {
    private let title: LocalizedStringResource
    private let emphasis: ButtonEmphasis
    /// Whether it takes the width it is given, and a full tap target's height.
    private let fills: Bool
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: LocalizedStringResource, emphasis: ButtonEmphasis, action: @escaping () -> Void) {
        self.title = title
        self.emphasis = emphasis
        fills = false
        self.action = action
    }

    /// One of the ways on under a card, which share its width (`ProposalCard`): the capsule is as tall as its tap
    /// target.
    init(filling title: LocalizedStringResource, emphasis: ButtonEmphasis = .standard, action: @escaping () -> Void) {
        self.title = title
        self.emphasis = emphasis
        fills = true
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            WholeWordsText(title)
                .font(.groupLabel)
                .foregroundStyle(words)
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.tight)
                .multilineTextAlignment(.center)
                .frame(maxWidth: fills ? .infinity : nil,
                       minHeight: fills ? TapTarget.minimumHeight : MiniButtonSize.height)
                .background(isFilled ? Color.filledControl : Color.chipFill, in: .capsule)
                .frame(minHeight: TapTarget.minimumHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
    }

    private var isFilled: Bool { isEnabled && emphasis == .preferred }

    private var words: Color {
        if isFilled { return Color.tileSymbol }
        return isEnabled ? Color.chipInk : Color.secondary
    }
}
