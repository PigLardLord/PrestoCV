import SwiftUI

extension View {
    /// Tells `changed` whether the screen is narrow, when the view shows and whenever its width class changes: a compact
    /// width is narrow (an iPhone, an iPad in a narrow split). A Mac window is never narrow.
    func onNarrowScreen(_ changed: @escaping (Bool) -> Void) -> some View {
        modifier(NarrowScreenReader(changed: changed))
    }
}

private struct NarrowScreenReader: ViewModifier {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    let changed: (Bool) -> Void

    func body(content: Content) -> some View {
        #if os(iOS)
        content.onChange(of: horizontalSizeClass, initial: true) { _, size in changed(size == .compact) }
        #else
        content.onAppear { changed(false) }
        #endif
    }
}

/// Lays out `content` for the width of the screen: `true` on a compact width (an iPhone, an iPad in a narrow split),
/// `false` on a regular one and in a Mac window. The width class is read as the view is laid out, so its first frame
/// already has the layout of its screen, where `onNarrowScreen` tells it only once the view shows.
struct NarrowScreenLayout<Content: View>: View {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @ViewBuilder let content: (_ isNarrow: Bool) -> Content

    var body: some View {
        #if os(iOS)
        content(horizontalSizeClass == .compact)
        #else
        content(false)
        #endif
    }
}
