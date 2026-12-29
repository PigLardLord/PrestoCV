import SwiftUI

// The bar and the detents of a sheet. A screen that roots a sheet names what the one button of its bar does (it
// cancels, it is done, or it closes); the placement, the tick and the size of the title are written here once.

/// What the one button of a sheet's bar does.
enum SheetBarButton {
    /// The person leaves without keeping anything: the words, at the place the system gives to a cancel
    case cancel
    /// The work of the sheet or the cover is done: a tick with its words, at the place of a confirmation
    case done
    /// The sheet closes and nothing was begun in it, such as the settings: an X at the place of a cancel, whose words
    /// VoiceOver reads
    case closeMark

    /// Where the system puts the button: a cancel at the leading side of the bar, a confirmation at the trailing side
    fileprivate var placement: ToolbarItemPlacement {
        switch self {
        case .cancel, .closeMark: .cancellationAction
        case .done: .confirmationAction
        }
    }
}

extension View {
    /// The bar of a sheet: the title, small, and one button. The title is a `Text` because one title is a file name,
    /// which is no key of the catalogue; it takes no modifier. The words of the button are a key.
    func sheetTitleBar(
        _ title: Text, button: SheetBarButton, words: LocalizedStringKey, actionIdentifier: String,
        action: @escaping () -> Void
    ) -> some View {
        navigationTitle(title)
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: button.placement) {
                    switch button {
                    case .cancel:
                        Button(words, action: action)
                            .accessibilityIdentifier(actionIdentifier)
                    case .done:
                        Button(action: action) {
                            Label(words, symbol: .confirm)
                        }
                        // The system fills this button with its tint: the deep fill, on which its white words read
                        // in dark mode too, where the accent is bright (#748)
                        .tint(.filledControl)
                        .accessibilityIdentifier(actionIdentifier)
                    case .closeMark:
                        Button(action: action) {
                            Label(words, symbol: .close)
                        }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier(actionIdentifier)
                    }
                }
            }
    }

    /// The detents of a sheet that opens at half the screen and may grow to all of it. At the accessibility text
    /// sizes it opens at full height, where half a sheet shows one row.
    func sheetDetents() -> some View {
        modifier(SheetDetents(opensAtHalf: true))
    }

    /// The same on a narrow screen; on a wide one, such as an iPad's, the sheet opens as a roomy page at once.
    func roomySheetDetents(isNarrow: Bool) -> some View {
        modifier(SheetDetents(opensAtHalf: isNarrow))
            .presentationSizing(.page)
    }
}

private struct SheetDetents: ViewModifier {
    let opensAtHalf: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content
            .presentationDetents(textSize.isAccessibilitySize || !opensAtHalf ? [.large] : [.medium, .large])
    }
}
