import PrestoCVPresentation
import SwiftUI
#if os(iOS)
import UIKit
#endif

extension ListDevice {
    /// The device the app runs on, which decides how the list arranges its CVs and the word of its footnote: a phone,
    /// a pad (the list is a sidebar beside the editor) or a Mac.
    @MainActor static var current: ListDevice {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone
        #else
        .mac
        #endif
    }
}
