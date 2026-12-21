import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

extension Color {
    /// The background of a grouped form (`.formStyle(.grouped)`), for a view that stands above or beside the form on the
    /// same screen, so that it reads as part of it: the system's grouped grey on iOS, the window's background on a Mac.
    static var groupedBackground: Color {
        #if os(iOS)
        Color(uiColor: .systemGroupedBackground)
        #elseif os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    /// The ground of a row of a grouped form: white, or the system's dark grey, lighter in a sheet. A card that stands on
    /// the grouped background takes it (`cardGround`), so that it reads as one of the form's groups.
    static var groupedRowBackground: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemGroupedBackground)
        #elseif os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    /// The ground of a block raised above the plain background of a screen: a light grey, or the system's dark grey,
    /// lighter in a sheet (`plainCardGround`). On a Mac, whose window is grey, the block is the controls' own ground.
    static var plainRaisedBackground: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemBackground)
        #elseif os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #endif
    }
}
