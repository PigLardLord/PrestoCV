import SwiftUI

/// An example phrase that a tap copies, such as one for the description of a job (#1070): the phrase in full, and under
/// it a small line that says what the tap does, then, once the phrase is the one copied, where to paste it. The whole
/// row takes the tap. Nothing else marks the phrase: the CV does not change.
///
/// The small line has a symbol in front, which goes away at the accessibility text sizes and leaves the words the whole
/// width. VoiceOver reads the phrase as one button, with what the tap does as its hint and, once copied, where to paste
/// it as its value; Voice Control also takes the word of the small line. The copy itself and what is announced stay
/// with the caller.
struct CopyRow: View {
    private let phrase: String
    private let copy: LocalizedStringResource
    private let copied: LocalizedStringResource
    private let isCopied: Bool
    private let hint: LocalizedStringResource
    private let identifier: String
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - phrase: The text a tap copies, shown as it is.
    ///   - copy: The small line before the copy.
    ///   - copied: The small line once the phrase is the one copied: where to paste it.
    ///   - hint: What a tap does, for VoiceOver.
    init(
        verbatim phrase: String, copy: LocalizedStringResource, copied: LocalizedStringResource, isCopied: Bool,
        hint: LocalizedStringResource, actionIdentifier: String, action: @escaping () -> Void
    ) {
        self.phrase = phrase
        self.copy = copy
        self.copied = copied
        self.isCopied = isCopied
        self.hint = hint
        identifier = actionIdentifier
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.tight) {
                WholeWordsText(verbatim: phrase)
                    .foregroundStyle(Color.primary)
                // Not a `Label`: a list gives its symbol a column of its own
                HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                    if !textSize.isAccessibilitySize {
                        // In the space of the first symbol, which is the taller, so that the row keeps its height
                        Image(symbol: .copy).hidden()
                            .overlay { Image(symbol: isCopied ? .copied : .copy) }
                    }
                    WholeWordsText(isCopied ? copied : copy)
                }
                .font(.groupLabel)
                .foregroundStyle(.tint)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: phrase))
        .accessibilityValue(isCopied ? Text(copied) : Text(verbatim: ""))
        .accessibilityHint(Text(hint))
        .accessibilityInputLabels([Text(copy), Text(verbatim: phrase)])
        .accessibilityIdentifier(identifier)
    }
}

#if DEBUG
#Preview {
    List {
        CopyRow(
            verbatim: "Preparo gli ordini.", copy: "import.review.copy",
            copied: "readyLines.examples.copied.description", isCopied: false, hint: "readyLines.examples.hint",
            actionIdentifier: "a") {}
        CopyRow(
            verbatim: "Sistemo la merce sugli scaffali.", copy: "import.review.copy",
            copied: "readyLines.examples.copied.description", isCopied: true, hint: "readyLines.examples.hint",
            actionIdentifier: "b") {}
    }
}
#endif
