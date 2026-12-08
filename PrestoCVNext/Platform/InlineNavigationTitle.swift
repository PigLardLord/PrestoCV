import SwiftUI

extension View {
    /// Shows the navigation title in the bar's small, inline style. The large style is iOS only; on macOS the title has
    /// one style, so there it changes nothing.
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Shows the navigation title large, under the bar, where it is the screen's one title; the bar takes it in its
    /// small style once the content scrolls. Where the window is wide (an iPad, a Mac window) the system keeps the title
    /// small in the bar of the detail beside the list: the screen then asks for the small style, so that no large copy
    /// of the title lies in the accessibility tree over the bar's buttons, out of reach of VoiceOver's touch. The large
    /// style is iOS only; on macOS the title has one style, so there it changes nothing.
    func largeNavigationTitle() -> some View {
        modifier(LargeNavigationTitle())
    }
}

private struct LargeNavigationTitle: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        #if os(iOS)
        content.navigationBarTitleDisplayMode(horizontalSizeClass == .compact ? .large : .inline)
        #else
        content
        #endif
    }
}
