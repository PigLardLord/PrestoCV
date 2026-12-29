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
        _ title: Text, button: SheetBarButton, words: LocalizedStringResource, actionIdentifier: String,
        action: @escaping () -> Void
    ) -> some View {
        navigationTitle(title)
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: button.placement) {
                    switch button {
                    case .cancel:
                        Button(action: action) {
                            Text(words)
                        }
                        .accessibilityIdentifier(actionIdentifier)
                    case .done:
                        Button(action: action) {
                            Label(Text(words), symbol: .confirm)
                        }
                        // The system fills this button with its tint: the deep fill, on which its white words read
                        // in dark mode too, where the accent is bright (#748)
                        .tint(.filledControl)
                        .accessibilityIdentifier(actionIdentifier)
                    case .closeMark:
                        Button(action: action) {
                            CloseLabel(words: words)
                        }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier(actionIdentifier)
                    }
                }
            }
    }

    /// Draws the title in the middle of the bar, over the bar's own, for a title that changes while it shows, such as
    /// the chat's. The bar draws its own title anew too, but VoiceOver can go on reading the one before (#718). The
    /// bar's height does not grow with the text, so the title keeps to the size of the system's and offers the large
    /// content viewer.
    func changingBarTitle(_ title: Text) -> some View {
        toolbar {
            ToolbarItem(placement: .principal) {
                title
                    .font(.lead)
                    .lineLimit(1)
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityShowsLargeContentViewer()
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

/// The X of a sheet, whose words VoiceOver reads in the language of the sheet.
private struct CloseLabel: View {
    let words: LocalizedStringResource
    @Environment(\.wordsLanguage) private var language

    var body: some View {
        if let language {
            // The system draws a label of a bar as its own button, whose words lose their language
            Image(symbol: .close)
                .accessibilityLabel(Text(words, spokenIn: language))
        } else {
            Label(Text(words), symbol: .close)
        }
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
