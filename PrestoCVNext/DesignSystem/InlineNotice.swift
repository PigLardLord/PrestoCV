import SwiftUI

/// A message that stands among the content it is about, such as at the top of a list, drawn as a card (`card()`): at its
/// head a tile in the colour of its tone, when it has one, then the message with the actions it offers under it: read
/// the list again, write a text again or open it (`NoticeButtons`), or none, when the person acts in the content
/// itself; at the top trailing corner the button that hides it, when it can be hidden (`NoticeDismissButton`).
///
/// For VoiceOver the card is one container: first the tone's word, read in place of the tile, then the message and each
/// button as elements of their own, and last the button that hides it. At the accessibility text sizes the tile and
/// that button stand above the message, so that the words take the whole width.
///
/// A notice that leads somewhere, such as the review of an import, has a row under a line for it (`NoticeLead`).
struct InlineNotice<Message: View>: View {
    private let tone: Tone?
    private let dismissal: NoticeAction?
    private let actions: [NoticeAction]
    private let lead: NoticeLead?
    private let message: Message
    @Environment(\.wordsLanguage) private var language
    @Environment(\.dynamicTypeSize) private var textSize

    /// A notice with one action. `actionIdentifier`, `actionLabel` and `emphasis` are those of `NoticeAction`: the one
    /// action of a notice that keeps the person's work, such as Retry, is the way to take and is filled (`.preferred`).
    init(
        actionTitle: LocalizedStringResource,
        actionIdentifier: String? = nil,
        actionLabel: LocalizedStringResource? = nil,
        emphasis: ButtonEmphasis = .standard,
        tone: Tone? = nil,
        action: @escaping () -> Void,
        @ViewBuilder message: () -> Message
    ) {
        self.init(
            tone: tone,
            actions: [NoticeAction(
                actionTitle, actionIdentifier: actionIdentifier, label: actionLabel, emphasis: emphasis, perform: action
            )],
            message: message
        )
    }

    /// A notice with several actions, in the order given. `tone` gives the tile at its head; `dismissal` is the action
    /// of the button that hides it, whose title VoiceOver reads; `lead` is the row that goes on from the notice.
    init(
        tone: Tone? = nil,
        dismissal: NoticeAction? = nil,
        actions: [NoticeAction],
        lead: NoticeLead? = nil,
        @ViewBuilder message: () -> Message
    ) {
        self.tone = tone
        self.dismissal = dismissal
        self.actions = actions
        self.lead = lead
        self.message = message()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            head
            if let lead {
                Divider()
                NoticeLeadRow(lead)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
    }

    private var head: some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    if tone?.tile != nil || dismissal != nil {
                        HStack(alignment: .top, spacing: Spacing.medium) {
                            tile
                            Spacer(minLength: 0)
                            dismissButton
                        }
                    }
                    words
                }
            } else {
                HStack(alignment: .top, spacing: Spacing.medium) {
                    tile
                    words
                    dismissButton
                }
            }
        }
    }

    @ViewBuilder
    private var tile: some View {
        if let tone, let colour = tone.tile, let word = tone.noticeWord {
            SymbolTile(tone.symbol, colour: colour, size: .notice)
                .accessibilityRepresentation { Text(word, spokenIn: language) }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            message
                .frame(maxWidth: .infinity, alignment: .leading)
            if !actions.isEmpty {
                NoticeButtons(actions, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var dismissButton: some View {
        if let dismissal {
            NoticeDismissButton(dismissal)
                .accessibilitySortPriority(-1)
        }
    }
}
