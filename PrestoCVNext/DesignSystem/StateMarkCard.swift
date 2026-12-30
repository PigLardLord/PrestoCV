import SwiftUI

/// A card that says of something chosen where it stands, with the small button that leads to it, such as the phrases
/// that wait for a value in the export (#720): its mark, a title over a line, and the button at the far side. At the
/// accessibility text sizes they stand one under the other. VoiceOver reads the words, then the button.
struct StateMarkCard: View {
    private let mark: StateMark
    private let title: LocalizedStringResource
    private let line: LocalizedStringResource
    private let action: NoticeAction

    init(_ mark: StateMark, title: LocalizedStringResource, line: LocalizedStringResource, action: NoticeAction) {
        self.mark = mark
        self.title = title
        self.line = line
        self.action = action
    }

    var body: some View {
        SideBySide(.tileAndWords) {
            StateMarkImage(mark)
            VStack(alignment: .leading) {
                WholeWordsText(title)
                    .font(.lead)
                WholeWordsText(line)
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            button
        }
        .card()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var button: some View {
        let base = MiniButton(action.title, emphasis: action.emphasis, action: action.perform)
            .accessibilityLabel(Text(action.label ?? action.title))
            .accessibilityInputLabels(action.inputLabels.map { Text($0) })
        if let identifier = action.identifier {
            base.accessibilityIdentifier(identifier)
        } else {
            base
        }
    }
}
