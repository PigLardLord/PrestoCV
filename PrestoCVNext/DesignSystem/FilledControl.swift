import SwiftUI

extension Color {
    /// The fill of a filled control, in a bar, such as the editor's Done and the export sheet's Share, or in the content,
    /// the way to take of a notice or a screen (`ActionButton`): the deep Mint of the light-mode accent in both modes, on
    /// which the white glyph reaches about 4.5:1. The accent of dark mode is bright, and white on it reaches about 1.8:1.
    ///
    /// The value is the one of the swipe action colour (`SwipeActionColor`, #008575). It is its own asset because the two
    /// roles may part: a change to one must not move the other.
    static var filledControl: Color { Color(ColorResource(name: "FilledControlFill", bundle: .main)) }

    /// The fill of the import's paste button, a secondary action beside a main one in the bar: a quiet grey, not the
    /// accent. The system draws the button's words in white on its tint and takes no button style, so the grey is dark
    /// enough for white to reach 4.5:1: `#6C6C74` in light mode, about 5.2:1, and `#3A3A3C` in dark mode, about 11:1.
    /// Its name is not the asset's: the build makes `Color.pasteButtonFill` from the asset, and a second one would
    /// clash.
    static var pasteButton: Color { Color(ColorResource(name: "PasteButtonFill", bundle: .main)) }
}
