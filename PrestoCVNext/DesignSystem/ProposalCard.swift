import SwiftUI

/// What a `ProposalCard` is about, at its head.
enum ProposalCardHead {
    /// The place of the text, such as "Experience · Venn Build"
    case place(String)
    /// Something for the person to look at, after the caution mark, then the place
    case toCheck(LocalizedStringResource, place: String)
    /// The small caption of the one text the card proposes, with the button that changes it, if any, at the far side
    case caption(LocalizedStringResource, edit: NoticeAction?)
    /// The card is the open field of its text, whose label says what it is: nothing stands above it
    case field
}

/// A card that proposes a change of a text of the person's and leaves the choice to them (#993): its head, the texts
/// the caller gives, why the last action changed nothing, and the ways on: grey, and filled for the one the caller
/// prefers (`NoticeAction.emphasis`). They share the line when the title of each fits on one line there, and stand one
/// under the other when one does not. The head is a heading for VoiceOver, which the screen moves there by its name. It
/// stands in a row of a form.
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
            content
            if let problem {
                FieldNote(problem)
            }
            EqualWidthsOrStack { buttons }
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
                .accessibilityFocused(voiceOver, equals: name)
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
            .accessibilityFocused(voiceOver, equals: name)
        case .caption(let caption, let edit):
            CaptionAndEdit(edit: edit) {
                WholeWordsText(caption)
                    .font(.note)
                    .foregroundStyle(Color.secondary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(voiceOver, equals: name)
            }
        case .field: EmptyView()
        }
    }

    private var buttons: some View {
        ForEach(actions.indices, id: \.self) { index in
            let action = actions[index].action
            MiniButton(filling: action.title, emphasis: action.emphasis, action: action.perform)
                .disabled(!actions[index].isOn)
                .accessibilityLabel(Text(action.label ?? action.title))
                .accessibilityInputLabels(action.inputLabels.map { Text($0) })
                .accessibilityIdentifier(action.identifier ?? "")
        }
    }
}

/// The buttons of a card side by side, all as wide as each other, while the widest of them fits so on one line; else
/// one under the other, each as wide as the card.
private struct EqualWidthsOrStack: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let count = CGFloat(subviews.count)
        guard count > 0 else { return .zero }
        let width = proposal.width ?? widest(subviews) * count + Spacing.small * (count - 1)
        let heights = heights(subviews, in: width)
        return CGSize(width: width, height: share(of: width, among: subviews) == nil
            ? heights.reduce(0, +) + Spacing.small * (count - 1) : heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let share = share(of: bounds.width, among: subviews), heights = heights(subviews, in: bounds.width)
        var corner = bounds.origin
        for (subview, height) in zip(subviews, heights) {
            subview.place(at: corner, proposal: ProposedViewSize(width: share ?? bounds.width, height: height))
            if let share { corner.x += share + Spacing.small } else { corner.y += height + Spacing.small }
        }
    }

    /// The width of each beside the others in `width`; nil when the widest does not fit in it.
    private func share(of width: CGFloat, among subviews: Subviews) -> CGFloat? {
        let count = CGFloat(subviews.count), share = (width - Spacing.small * (count - 1)) / count
        return widest(subviews) <= share ? share : nil
    }

    private func widest(_ subviews: Subviews) -> CGFloat {
        subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    }

    private func heights(_ subviews: Subviews, in width: CGFloat) -> [CGFloat] {
        let share = share(of: width, among: subviews) ?? width
        return subviews.map { $0.sizeThatFits(ProposedViewSize(width: share, height: nil)).height }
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
            CaptionAndEdit(edit: edit) {
                WholeWordsText(caption)
                    .font(.note)
                    .foregroundStyle(Color.secondary)
            }
            Text(text, changed: changed)
                .foregroundStyle(isProposed ? Color.primary : Color.secondary)
                .accessibilityLabel(Text(verbatim: spoken))
        }
    }
}

/// The caption of a text and, at the far side of the line, the button that changes the text.
private struct CaptionAndEdit<Caption: View>: View {
    let edit: NoticeAction?
    @ViewBuilder let caption: Caption

    var body: some View {
        NameAndValue {
            caption
        } value: {
            if let edit {
                TintedButton(edit, symbol: .changeText)
            }
        }
    }
}
