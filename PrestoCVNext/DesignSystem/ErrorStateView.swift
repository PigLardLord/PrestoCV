import SwiftUI

/// A screen for something that went wrong: a symbol, a title, a message, the code that names the failure and the action
/// that tries again. VoiceOver focus moves to the title when it appears. It scrolls, so that it stays usable at the largest text size.
struct ErrorStateView: View {
    private let title: LocalizedStringResource
    private let message: LocalizedStringResource
    private let code: LocalizedStringResource
    private let retryTitle: LocalizedStringResource
    private let retry: () -> Void
    @AccessibilityFocusState private var titleFocused: Bool

    /// `code` is the line that names the failure, already formed with the failure's code in it.
    init(
        title: LocalizedStringResource,
        message: LocalizedStringResource,
        code: LocalizedStringResource,
        retryTitle: LocalizedStringResource,
        retry: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.code = code
        self.retryTitle = retryTitle
        self.retry = retry
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.medium) {
                Glyph(.alert, size: .state)
                    .foregroundStyle(.secondary)
                ScreenTitle(title)
                    .accessibilityFocused($titleFocused)
                WholeWordsText(message)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("error.message")
                WholeWordsText(code)
                    .font(.code)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("error.code")
                ActionButton(wide: retryTitle, emphasis: .preferred, action: retry)
                    .accessibilityIdentifier("error.retry")
            }
            .screenColumn(.standalone)
        }
        // The screen replaces the loading state: VoiceOver moves to its heading and reads it
        .task { titleFocused = true }
    }
}
