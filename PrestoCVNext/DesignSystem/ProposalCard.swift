import SwiftUI

/// What a `ProposalCard` is about, at its head.
enum ProposalCardHead {
    /// The place of the text, such as "Experience · Venn Build"
    case place(String)
    /// Something for the person to look at, after the caution mark, then the place
    case toCheck(LocalizedStringResource, place: String)
}

/// A card that proposes a change of a text of the person's and leaves the choice to them (#993): its head, the texts
/// the caller gives, why the last action changed nothing, and the ways on. The ways on weigh the same, so none is
/// filled; they share the line, and stand one under the other when they do not fit. The head is a heading for
/// VoiceOver, which the screen moves there by its name. It stands in a row of a form.
struct ProposalCard<Content: View, Focus: Hashable>: View {
    private let head: ProposalCardHead
    private let problem: LocalizedStringResource?
    private let actions: [ProposalCardAction]
    private let voiceOver: AccessibilityFocusState<Focus?>.Binding
    private let name: Focus
    private let content: Content

    init(
        _ head: ProposalCardHead, problem: LocalizedStringResource?, actions: [ProposalCardAction],
        voiceOver: AccessibilityFocusState<Focus?>.Binding, as name: Focus, @ViewBuilder content: () -> Content
    ) {
        self.head = head
        self.problem = problem
        self.actions = actions
        self.voiceOver = voiceOver
        self.name = name
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            headWords
                .accessibilityFocused(voiceOver, equals: name)
            content
            if let problem {
                FieldNote(problem)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.small) { buttons }
                VStack(spacing: Spacing.small) { buttons }
            }
            .padding(.top, Spacing.tight)
        }
        .padding(.vertical, Spacing.tight)
        // A row already on screen gave a text that changes too little room, as in `ProposalRow`
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var headWords: some View {
        switch head {
        case .place(let place):
            WholeWordsText(verbatim: place)
                .font(.groupLabel)
                .accessibilityAddTraits(.isHeader)
        case .toCheck(let title, let place):
            VStack(alignment: .leading, spacing: Spacing.tight) {
                SideBySide(.rowParts) {
                    Image(symbol: .toCheck)
                        .foregroundStyle(Color.statusCaution)
                        .accessibilityHidden(true)
                    WholeWordsText(title)
                }
                .font(.lead)
                WholeWordsText(verbatim: place)
                    .font(.note)
                    .foregroundStyle(Color.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }

    private var buttons: some View {
        ForEach(actions.indices, id: \.self) { index in
            let action = actions[index].action
            MiniButton(filling: action.title, action: action.perform)
                .disabled(!actions[index].isOn)
                .accessibilityLabel(Text(action.label ?? action.title))
                .accessibilityInputLabels(action.inputLabels.map { Text($0) })
                .accessibilityIdentifier(action.identifier ?? "")
        }
    }
}

/// One way on of a `ProposalCard`, off while it cannot be taken.
struct ProposalCardAction {
    let action: NoticeAction
    let isOn: Bool

    init(_ action: NoticeAction, isOn: Bool = true) {
        self.action = action
        self.isOn = isOn
    }
}

/// A text of a `ProposalCard` under its small caption, the person's own in grey, or the proposed one with its changed
/// words marked, and the button that changes it at the far side of the caption. VoiceOver reads the caption, then what
/// changed when something did, then the text.
struct CaptionedText: View {
    private let caption: LocalizedStringResource
    private let text: String
    private let changed: [Range<String.Index>]
    private let isProposed: Bool
    private let spoken: String
    private let edit: NoticeAction?

    /// The person's own text.
    init(own text: String, caption: LocalizedStringResource) {
        self.caption = caption
        self.text = text
        changed = []
        isProposed = false
        spoken = text
        edit = nil
    }

    /// The proposed one: `spoken` is what VoiceOver reads for it, the changes first.
    init(
        proposed text: String, changed: [Range<String.Index>], spoken: String, caption: LocalizedStringResource,
        edit: NoticeAction
    ) {
        self.caption = caption
        self.text = text
        self.changed = changed
        isProposed = true
        self.spoken = spoken
        self.edit = edit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: edit == nil ? Spacing.tight : 0) {
            NameAndValue {
                WholeWordsText(caption)
                    .font(.note)
                    .foregroundStyle(Color.secondary)
            } value: {
                if let edit {
                    TintedButton(edit, symbol: .changeText)
                }
            }
            Text(text, changed: changed)
                .foregroundStyle(isProposed ? Color.primary : Color.secondary)
                .accessibilityLabel(Text(verbatim: spoken))
        }
    }
}
