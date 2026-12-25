import SwiftUI

/// One line that says where a thing stands: a mark in the colour of its tone, then the words in small print. It takes
/// the width it is given, and VoiceOver reads it as one element. The caller sets the accessibility identifier. It is
/// not for the label of a button: its small print takes a hierarchical style (`ButtonLabelStyleTests`).
struct StatusLine: View {
    private let words: LocalizedStringResource
    private let tone: Tone
    @Environment(\.isOnSelectionWash) private var isOnSelectionWash

    init(_ words: LocalizedStringResource, tone: Tone) {
        self.words = words
        self.tone = tone
    }

    var body: some View {
        // The words and the mark carry their colours themselves, and the label sets only the size: a list of the
        // sidebar style, as the CV list is, draws a label's title in the colour of the text over a style set on the
        // label from outside, and a grey set there moves the words' own grey by a shade (`StatusLineTests`).
        Label {
            WholeWordsText(words)
                .foregroundStyle(isOnSelectionWash ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.secondary))
        } icon: {
            Image(symbol: tone.symbol)
                .foregroundStyle(tone.mark)
        }
        .font(.note)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
