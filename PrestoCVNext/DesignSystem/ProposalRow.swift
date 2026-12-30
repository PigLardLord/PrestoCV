import SwiftUI

/// A piece of a phrase the person can take: words as they are, or a gap that waits for a value of theirs.
enum ProposalPart: Hashable, Sendable {
    case words(String)
    /// The word that stands in the gap, such as "how many?"
    case gap(String)
}

/// A phrase the person can take into the CV (#720): a `StateMarkRow` with the phrase, the notes under it, each on lines
/// of its own, such as where the phrase comes from, and under them what the phrase needs, such as the field of its gap.
/// What is under the phrase takes its own taps. VoiceOver reads the phrase as `label` says it, then `value`: the notes
/// and where the phrase stands; the screen moves it to the phrase by its name, such as when the button under the phrase
/// goes away.
///
/// The row takes the height its pieces need: when a field opens in a row already on screen, at the largest text size,
/// the form gave the row too little room, which cut the words of the button under the field.
struct ProposalRow<Below: View, Focus: Hashable>: View {
    private let parts: [ProposalPart]
    private let mark: StateMark
    private let notes: [String]
    private let label: String
    private let value: String
    private let voiceOver: AccessibilityFocusState<Focus?>.Binding
    private let name: Focus
    private let identifier: String
    private let action: () -> Void
    private let below: Below

    init(
        _ parts: [ProposalPart], mark: StateMark, notes: [String], label: String, value: String,
        voiceOver: AccessibilityFocusState<Focus?>.Binding, as name: Focus, actionIdentifier: String,
        action: @escaping () -> Void, @ViewBuilder below: () -> Below
    ) {
        self.parts = parts
        self.mark = mark
        self.notes = notes
        self.label = label
        self.value = value
        self.voiceOver = voiceOver
        self.name = name
        identifier = actionIdentifier
        self.action = action
        self.below = below()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            StateMarkRow(mark, action: action) {
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    ProposalText(parts)
                    ForEach(notes, id: \.self) { note in
                        Text(verbatim: note)
                            .font(.note)
                            .foregroundStyle(Color.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
            }
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(verbatim: value))
            // Both on the phrase, not on the row, whose field and button have names and a focus of their own
            .accessibilityFocused(voiceOver, equals: name)
            .accessibilityIdentifier(identifier)
            below
                .underTheWordsOfAMark()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The phrase, with each gap as a word on an amber ground with round corners.
struct ProposalText: View {
    private let parts: [ProposalPart]

    init(_ parts: [ProposalPart]) {
        self.parts = parts
    }

    var body: some View {
        if let words {
            WholeWordsText(verbatim: words)
                .foregroundStyle(Color.primary)
        } else {
            phrase
                .foregroundStyle(Color.primary)
                .textRenderer(GapRenderer())
        }
    }

    /// The phrase as plain words; nil when it has a gap.
    private var words: String? {
        var words = ""
        for part in parts {
            guard case .words(let more) = part else { return nil }
            words += more
        }
        return words
    }

    /// One text made of the parts, so that it breaks into lines as a sentence does.
    private var phrase: Text {
        var sentence = LocalizedStringKey.StringInterpolation(literalCapacity: 0, interpolationCount: parts.count)
        for part in parts { sentence.appendInterpolation(Self.text(part)) }
        return Text(LocalizedStringKey(stringInterpolation: sentence))
    }

    private static func text(_ part: ProposalPart) -> Text {
        switch part {
        case .words(let words): Text(verbatim: words)
        // The no-break spaces are the room at each side of the word, inside its ground
        case .gap(let word):
            Text(verbatim: "\u{A0}\(word)\u{A0}")
                .foregroundStyle(Color.gapInk)
                .customAttribute(GapMark())
        }
    }
}

/// Marks the runs of a text that are a gap.
private struct GapMark: TextAttribute {}

/// Draws the ground of each gap under its word.
private struct GapRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            for run in line {
                if run[GapMark.self] != nil {
                    let ground = Path(roundedRect: run.typographicBounds.rect, cornerRadius: CornerRadius.tile)
                    context.fill(ground, with: .color(Color.gapFill))
                }
                context.draw(run)
            }
        }
    }
}

#if DEBUG
#Preview {
    @Previewable @AccessibilityFocusState var voiceOver: String?
    List {
        ProposalRow(
            [.gap("quanti?"), .words(" anni di esperienza nei magazzini.")], mark: .waiting, notes: [],
            label: "a", value: "b", voiceOver: $voiceOver, as: "a", actionIdentifier: "a", action: {}
        ) {
            MiniButton("readyLines.putIn", emphasis: .preferred) {}
        }
        ProposalRow(
            [.words("Tagliare i tessuti.")], mark: .taken, notes: ["ESCO", "Già in: Sarta · Atelier Po"],
            label: "a", value: "b", voiceOver: $voiceOver, as: "b", actionIdentifier: "b", action: {}
        ) {}
    }
}
#endif
