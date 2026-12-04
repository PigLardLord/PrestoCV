import SwiftUI

extension Color {
    /// The fill of a filled control of a bar, such as the editor's Done and the export sheet's Share: the deep Mint of the
    /// light-mode accent in both modes, on which the white glyph reaches about 4.5:1. The accent of dark mode is bright, and
    /// white on it reaches about 1.8:1.
    static var filledControl: Color { Color(ColorResource(name: "FilledControlFill", bundle: .main)) }
}
