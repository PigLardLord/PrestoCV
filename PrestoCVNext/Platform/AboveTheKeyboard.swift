import SwiftUI

extension View {
    /// Puts `content` at the bottom of the view while `shown`. The on-screen keyboard is part of the view's safe area,
    /// so the content rides just above it; with a hardware keyboard it sits at the bottom of the view. A Mac has no
    /// on-screen keyboard, so there it changes nothing.
    ///
    /// While not shown, the content stays in the view and folds away: no height, no ink and no taps. It is not taken
    /// out of the view, because the focus leaves as the keyboard starts to go down, and taking the content out then
    /// cuts the animations that still move it. When UIKit had started one of them twice, XCTest's count of running
    /// animations then stays above zero, and every later step of a UI test waits for the app to stop moving until the
    /// test's limit (#584).
    ///
    /// Folded, the content is out of what VoiceOver reads: SwiftUI leaves a view of no opacity out of the accessibility
    /// tree, where no height, the clipping and no taps leave it in (`AboveTheKeyboardTests`). XCUITest still lists
    /// the folded content, so a UI test finds the folded Done button; no tap reaches it, and that is what the UI tests
    /// check.
    ///
    /// - Parameters:
    ///   - shown: Whether the content is there: while a field of the view has the focus.
    ///   - content: What goes above the keyboard, such as `KeyboardDoneBar`.
    func aboveTheKeyboard<Content: View>(shown: Bool, @ViewBuilder content: () -> Content) -> some View {
        #if os(iOS)
        safeAreaInset(edge: .bottom, spacing: 0) {
            content()
                .frame(height: shown ? nil : 0, alignment: .top)
                .clipped()
                .opacity(shown ? 1 : 0)
                .allowsHitTesting(shown)
        }
        #else
        self
        #endif
    }
}
