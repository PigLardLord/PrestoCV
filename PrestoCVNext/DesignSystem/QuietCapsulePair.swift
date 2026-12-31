import SwiftUI

/// The two quiet buttons under the words of a card, such as Export PDF and Duplicate on the card of the latest CV
/// (#1012). They stand side by side, as wide as each other, while both titles fit on one line beside their symbols, and
/// one under the other, as wide as the card, as soon as one does not. Both show their symbol, or both leave it out.
///
/// At the default text size and under it the two always stand side by side, and each finds the room for its own words.
/// At the accessibility sizes they always stand one under the other, without the symbols.
struct QuietCapsulePair<Buttons: View>: View {
    private let buttons: Buttons
    @Environment(\.dynamicTypeSize) private var textSize

    init(@ViewBuilder buttons: () -> Buttons) {
        self.buttons = buttons()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(QuietCapsuleArrangement.toTry(at: textSize), id: \.self) { arrangement in
                let layout = arrangement.isSideBySide
                    ? AnyLayout(EqualColumns(gap: Spacing.small))
                    : AnyLayout(VStackLayout(spacing: Spacing.small))
                layout { buttons }
                    .environment(\.quietCapsuleWords, arrangement.words)
            }
        }
    }
}

/// One way the two buttons of a `QuietCapsulePair` can stand, and what both show there.
struct QuietCapsuleArrangement: Hashable {
    let isSideBySide: Bool
    let words: QuietCapsuleWords

    /// The arrangements to try at a text size, the first that fits the width winning; the last one always does.
    static func toTry(at textSize: DynamicTypeSize) -> [Self] {
        if textSize.isAccessibilitySize {
            return [Self(isSideBySide: false, words: QuietCapsuleWords.asTheyFit)]
        }
        guard textSize.isOverTheDefault else {
            return [Self(isSideBySide: true, words: QuietCapsuleWords.asTheyFit)]
        }
        return [
            Self(isSideBySide: true, words: QuietCapsuleWords.symbolAndOneLine),
            Self(isSideBySide: false, words: QuietCapsuleWords.symbolAndWords),
            Self(isSideBySide: false, words: QuietCapsuleWords.wordsAlone),
        ]
    }
}

/// What a `QuietCapsuleButton` shows: what it has room for by itself, or what the pair it stands in chose for both.
enum QuietCapsuleWords {
    /// The symbol and the words where each word has room beside it, else the words alone
    case asTheyFit
    /// The symbol, and the words on one line
    case symbolAndOneLine
    /// The symbol, and the words on as many lines as they need
    case symbolAndWords
    case wordsAlone
}

extension EnvironmentValues {
    /// What the quiet buttons of this part show (`QuietCapsulePair` sets it).
    @Entry var quietCapsuleWords = QuietCapsuleWords.asTheyFit
}

/// Pieces side by side in columns of one width. Asked how wide it would be, it answers with room for its widest piece
/// in every column, where an `HStack` adds up the widths of the pieces: so a `ViewThatFits` takes it only if each piece
/// fits in its own column.
private struct EqualColumns: Layout {
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let column = proposal.width.map { columnWidth(in: $0, of: subviews.count) }
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)) }
        let widest = sizes.map(\.width).max() ?? 0
        return CGSize(
            width: widest * CGFloat(sizes.count) + gaps(between: sizes.count), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = columnWidth(in: bounds.width, of: subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(index) * (width + gap), y: bounds.midY), anchor: .leading,
                proposal: ProposedViewSize(width: width, height: nil))
        }
    }

    private func columnWidth(in width: CGFloat, of count: Int) -> CGFloat {
        max(0, width - gaps(between: count)) / CGFloat(max(1, count))
    }

    private func gaps(between count: Int) -> CGFloat {
        gap * CGFloat(max(0, count - 1))
    }
}
