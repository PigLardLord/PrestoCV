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
}
