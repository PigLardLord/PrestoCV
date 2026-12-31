import SwiftUI

/// A text, such as a title, a label or the code of an error, that breaks between its words and never inside one.
///
/// At the accessibility sizes a long word is wider than the line, and the system hyphenates it: the code of an error,
/// "launchFixturesRejected", broke in two on an iPad at the largest size. This text takes the largest size, up to the
/// one the person chose, at which each of its words fits on a line. It is never made smaller than the largest of the
/// regular sizes, where every word of the app fits on a line; a text in half a line, such as the words of a button
/// beside another, names a smaller one.
///
/// It takes its font, weight, colour and alignment from the modifiers around it, as a `Text` does.
struct WholeWordsText: View {
    private let content: Content
    private let smallest: DynamicTypeSize
    @Environment(\.locale) private var locale
    @Environment(\.wordsLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ resource: LocalizedStringResource, downTo smallest: DynamicTypeSize = WordFit.smallest) {
        content = .resource(resource)
        self.smallest = smallest
    }

    /// A text the person wrote, shown as it is and never looked up.
    init(verbatim text: String) {
        content = .verbatim(text)
        smallest = WordFit.smallest
    }

    var body: some View {
        let text = resolved
        let words = WordFit.words(in: text)
        OpenWidthAsUnlimited {
            ViewThatFits(in: .horizontal) {
                ForEach(WordFit.sizes(upTo: dynamicTypeSize, downTo: smallest), id: \.self) { size in
                    RoomForWords(words: words) {
                        Text(verbatim: text, spokenIn: language)
                    }
                    .dynamicTypeSize(size)
                }
            }
        }
    }

    /// The text in the language the view shows, so that the words measured are the words shown.
    private var resolved: String {
        switch content {
        case .resource(let resource):
            var resource = resource
            resource.locale = locale
            return String(localized: resource)
        case .verbatim(let text):
            return text
        }
    }

    /// A text of the app, looked up in the language the view shows, or one the person wrote.
    private enum Content {
        case resource(LocalizedStringResource)
        case verbatim(String)
    }
}

/// A text of the app at the size the person chose, which asks for the width of its widest word and no more: in a
/// `ViewThatFits`, such as the one that lets a symbol go where the words need its room, it fits wherever none of its
/// words would break.
struct TextWithRoomForItsWords: View {
    private let resource: LocalizedStringResource
    @Environment(\.locale) private var locale

    init(_ resource: LocalizedStringResource) {
        self.resource = resource
    }

    var body: some View {
        var shown = resource
        shown.locale = locale
        return RoomForWords(words: WordFit.words(in: String(localized: shown))) {
            Text(resource)
        }
    }
}

/// A text that asks for the width of the widest of its words.
private struct RoomForWords<Words: View>: View {
    let words: [String]
    @ViewBuilder let text: Words

    var body: some View {
        ZStack(alignment: .topLeading) {
            // The widest word is the width this size needs; the text itself asks for none
            ForEach(words.indices, id: \.self) { index in
                Text(verbatim: words[index])
                    .hidden()
                    .accessibilityHidden(true)
            }
            text
                .frame(idealWidth: 0, alignment: .leading)
        }
    }
}

/// Gives its content unlimited room where its parent leaves the width open, as a parent does when it asks for the
/// ideal size.
///
/// Inside, each size of `WholeWordsText` asks for the width of its widest word alone, so that `ViewThatFits` compares
/// only that with the line. Measured so, the text has no width, breaks after each letter and is as tall as half the
/// screen: a parent must never see that size. With unlimited room the text takes its own size, on one line.
private struct OpenWidthAsUnlimited: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(Self.room(in: proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: Self.room(in: proposal))
    }

    private static func room(in proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width ?? .infinity, height: proposal.height)
    }
}

/// The sizes and the words that `WholeWordsText` tries.
enum WordFit {
    /// The largest of the regular sizes. Every word of the app fits on a line there, so a text with a line of its own
    /// is never made smaller than that.
    static let smallest = DynamicTypeSize.xxxLarge

    /// The person's own size first, then each smaller one down to the smallest the text may take.
    static func sizes(
        upTo size: DynamicTypeSize, downTo smallest: DynamicTypeSize = WordFit.smallest
    ) -> [DynamicTypeSize] {
        guard size > smallest else { return [size] }
        return DynamicTypeSize.allCases.filter { $0 >= smallest && $0 <= size }.reversed()
    }

    /// The pieces between which a line surely may break: at a space, a tab or a line break, and after a hyphen between
    /// two letters. A point where a line may not break, such as a no-break space ("Code d’erreur : …" in French) or a
    /// hyphen before a digit, stays inside a piece: a piece measured wider than it is only makes the text a size smaller,
    /// one measured narrower would let it break inside a word.
    static func words(in text: String) -> [String] {
        let characters = Array(text)
        var pieces: [String] = []
        var piece = ""
        for (index, character) in characters.enumerated() {
            if isBreakingSpace(character) {
                if !piece.isEmpty {
                    pieces.append(piece)
                    piece = ""
                }
                continue
            }
            piece.append(character)
            if character == "-", index > 0, characters[index - 1].isLetter,
               index + 1 < characters.count, characters[index + 1].isLetter {
                pieces.append(piece)
                piece = ""
            }
        }
        if !piece.isEmpty {
            pieces.append(piece)
        }
        return pieces
    }

    /// A space at which a line may break: the ordinary space, a tab, a line break. The no-break spaces (U+00A0, U+2007,
    /// U+202F) are spaces too, but join the words around them.
    private static func isBreakingSpace(_ character: Character) -> Bool {
        character == " " || character == "\t" || character.isNewline
    }
}
