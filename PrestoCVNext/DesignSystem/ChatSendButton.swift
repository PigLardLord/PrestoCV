import SwiftUI

/// What the round button of a chat's bar does: the words VoiceOver reads, whether there is something to send, the
/// identifier UI tests find it by, and the action.
struct ChatSending {
    let words: LocalizedStringResource
    let isReady: Bool
    let actionIdentifier: String
    let perform: () -> Void
}

/// The round button that sends an answer: an arrow up on the filled accent, grey while there is nothing to send. Its tap
/// target is a full one on each side. It stops growing at the largest of the regular text sizes and offers the system's
/// large content viewer instead.
struct ChatSendButton: View {
    private let sending: ChatSending
    @Environment(\.wordsLanguage) private var language

    init(_ sending: ChatSending) {
        self.sending = sending
    }

    var body: some View {
        Button(action: sending.perform) {
            Image(symbol: .send)
                .font(.barTitle)
                .foregroundStyle(sending.isReady ? Color.tileSymbol : Color.secondary)
                .frame(width: ChatInputBarSize.send, height: ChatInputBarSize.send)
                .background(sending.isReady ? Color.filledControl : Color.chipFill, in: Circle())
                .frame(width: TapTarget.minimumHeight, height: TapTarget.minimumHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!sending.isReady)
        .accessibilityLabel(Text(sending.words, spokenIn: language))
        .accessibilityIdentifier(sending.actionIdentifier)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
    }
}
