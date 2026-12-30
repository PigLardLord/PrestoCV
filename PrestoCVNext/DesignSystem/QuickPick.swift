import SwiftUI

/// What a quick pick stands on, which decides the ground of its capsule. A chosen pick has the wash of the accent on
/// both.
enum QuickPickGround: CaseIterable {
    /// The grey of a chat: the capsule has the ground of a card
    case page
    /// A row or a card, such as a skill to take in the page of the phrases (#720): the capsule has the grey of a chip
    case row

    fileprivate var fill: Color {
        switch self {
        case .page: Color.cardGround
        case .row: Color.chipFill
        }
    }
}

/// A short answer the person gives with a tap, under the question of a chat (#719) or in a row of a form (#720): its
/// words in a capsule on a ground that stands out from what is around it (`QuickPickGround`). Among several that can be
/// chosen together, a chosen one has a tick, the wash of the accent and a ring, and VoiceOver reads it as selected. The
/// capsule is a little shorter than a tap target, and the room above and under it takes the tap too. It grows with the
/// text, whose words wrap and never break inside. Picks stand side by side in a `FlowLayout`. A pick can start with the
/// flag of a country, for the eye alone: VoiceOver reads the words, and at the accessibility text sizes the words take
/// the whole line.
struct QuickPick: View {
    private let words: String
    private let flag: String?
    private let isChosen: Bool
    private let ground: QuickPickGround
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .subheadline) private var gap = Spacing.small

    /// `words` are shown as they are and never looked up: a pick can be the person's own.
    /// - Parameter flag: The emoji of a flag, which stands before the words.
    init(
        verbatim words: String, flag: String? = nil, isChosen: Bool = false, ground: QuickPickGround = .page,
        action: @escaping () -> Void
    ) {
        self.words = words
        self.flag = flag
        self.ground = ground
        self.isChosen = isChosen
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: gap) {
                if isChosen {
                    Image(symbol: .selected)
                        .font(.noteStrong)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                if !textSize.isAccessibilitySize, let flag {
                    Text(verbatim: flag)
                        .font(.detail)
                        .accessibilityHidden(true)
                }
                WholeWordsText(verbatim: words)
                    .font(.detail)
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, ChatBubbleSize.inset)
            .padding(.vertical, Spacing.tight)
            .frame(minWidth: TapTarget.minimumHeight, minHeight: QuickPickSize.height)
            .background(isChosen ? Color.accentWash : ground.fill, in: shape)
            .overlay {
                if isChosen {
                    shape.strokeBorder(.tint, lineWidth: SelectionRing.width)
                }
            }
            // Outside the capsule, so that picks one under the other stay apart at the largest text sizes too
            .padding(.vertical, QuickPickSize.margin)
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// Round ends on one line; on more lines corners that leave the words clear.
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: CornerRadius.card)
    }
}

#if DEBUG
#Preview {
    FlowLayout {
        QuickPick(verbatim: "Precisione", isChosen: true) {}
        QuickPick(verbatim: "Autonomia") {}
    }
    .padding()
}
#endif
