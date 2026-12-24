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
}

