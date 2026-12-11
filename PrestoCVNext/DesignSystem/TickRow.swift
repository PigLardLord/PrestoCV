import SwiftUI

/// A row that picks one thing among several: what it stands for at the leading edge, and a tick at the far side when
/// it is the chosen one. The whole row takes the tap, VoiceOver reads it as one element, and the chosen row has the
/// selected trait. The identifier stays with the caller.
struct TickRow<Label: View>: View {
    private let isSelected: Bool
    private let action: () -> Void
    private let label: Label

    init(isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.isSelected = isSelected
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.small) {
                label
                Spacer(minLength: Spacing.small)
                if isSelected {
                    Image(symbol: .selected)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
