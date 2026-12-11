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
    /// small style once the content scrolls. The large style is iOS only; on macOS the title has one style, so there it
    /// changes nothing.
    func largeNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.large)
        #else
        self
        #endif
    }

    /// Shows the navigation title large at a compact width when `large` is true, as `largeNavigationTitle()` does, and
    /// small at a regular one, or when it is false. For the screen in the detail of the split view: where the window is
    /// wide (an iPad, a Mac window) the system keeps the title small in the bar of the detail beside the list, and a
    /// screen that asked for the large style would still leave a large copy of the title in the accessibility tree over
    /// the bar's buttons, out of reach of VoiceOver's touch.
    func detailNavigationTitle(large: Bool) -> some View {
        modifier(DetailNavigationTitle(large: large))
    }
}

private struct DetailNavigationTitle: ViewModifier {
    let large: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        #if os(iOS)
        content.navigationBarTitleDisplayMode(large && horizontalSizeClass == .compact ? .large : .inline)
        #else
        content
        #endif
    }
}
