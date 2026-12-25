import SwiftUI
import PrestoCVPresentation

extension View {
    /// Lays `content` below the view while `shown`, and the view gives it the room. The on-screen keyboard is part of
    /// the safe area, so the content rides just above it; with a hardware keyboard it sits at the bottom of the screen.
    /// A Mac has no on-screen keyboard, so there it changes nothing.
    ///
    /// When `shown` turns false, no tap reaches the content any more, but it stays in place and rides down with the
    /// keyboard; it folds away (no height, no ink) only once the keyboard is still: down, or up for a field of another
    /// view (`KeyboardBarFold`). The focus leaves as the keyboard starts to go down, and folding the content then, while
    /// the keyboard's animation still moves it, made UIKit start that animation twice: XCTest's count of running
    /// animations then stayed above zero, and every later step of a UI test waited for the app to stop moving until the
    /// test's limit (#584). With no on-screen keyboard, nothing goes down, so it folds at once.
    ///
    /// Folded, the content stays in the view and is out of what VoiceOver reads: SwiftUI leaves a view of no opacity
    /// out of the accessibility tree, where no height, the clipping and no taps leave it in (`AboveTheKeyboardTests`).
    /// XCUITest still lists the folded content, so a UI test finds the folded Done button; no tap reaches it, and that
    /// is what the UI tests check. While it rides down with the keyboard, VoiceOver can still read it, for the time the
    /// keyboard takes to go down.
    ///
    /// - Parameters:
    ///   - shown: Whether the content is there: while a field of the view has the focus.
    ///   - content: What goes above the keyboard, such as `KeyboardDoneBar`.
    func aboveTheKeyboard<Content: View>(shown: Bool, @ViewBuilder content: () -> Content) -> some View {
        aboveTheKeyboard(shown: shown, content: content, folded: {})
    }

    /// Puts `content` above the keyboard as `aboveTheKeyboard(shown:content:)` does, and calls `folded` each time the
    /// content folds away: once the keyboard is still, or at once with no on-screen keyboard. Moving VoiceOver's focus
    /// then reaches a screen that no longer moves (#479); when and how the content folds stays the same.
    ///
    /// - Parameters:
    ///   - shown: Whether the content is there: while a field of the view has the focus.
    ///   - content: What goes above the keyboard, such as `KeyboardDoneBar`.
    ///   - folded: What to do once the content has folded away. A Mac shows no content, so there it is never called.
    func aboveTheKeyboard<Content: View>(
        shown: Bool, @ViewBuilder content: () -> Content, folded: @escaping () -> Void
    ) -> some View {
        #if os(iOS)
        modifier(AboveTheKeyboard(shown: shown, bar: content(), folded: folded))
        #else
        self
        #endif
    }
}

#if os(iOS)
/// Holds when the bar folds (`KeyboardBarFold`), passes it the focus and the keyboard's notices, and says when it
/// folded.
private struct AboveTheKeyboard<Bar: View>: ViewModifier {
    let shown: Bool
    let bar: Bar
    let folded: () -> Void
    @State private var fold = KeyboardBarFold()

    func body(content: Content) -> some View {
        let inView = fold.isInView(shown: shown)
        // Below the content, not over it as a safe area inset: on a pushed page at the largest text size, the
        // hit test did not find the Done button of an inset (EditorDetailsUITests)
        VStack(spacing: 0) {
            content
            bar
                .frame(height: inView ? nil : 0, alignment: .top)
                .clipped()
                .opacity(inView ? 1 : 0)
                .allowsHitTesting(shown)
        }
        .onChange(of: shown, initial: true) { _, shown in fold.shownChanged(to: shown) }
        .onChange(of: inView) { _, isInView in
            if !isInView { folded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            fold.keyboardWillShow(shown: shown)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            fold.keyboardDidShow(shown: shown)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            fold.keyboardWillHide()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            fold.keyboardDidHide()
        }
    }
}
#endif
