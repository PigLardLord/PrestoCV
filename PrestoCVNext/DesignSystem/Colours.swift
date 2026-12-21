import SwiftUI

// The colour roles. A screen names a role or a SwiftUI style (`.primary`, `.secondary`, `.tint`, `.background`) and
// never a hue, a colour set or a platform colour: the colour family of `LookValuesTests` refuses them outside this file
// and `FilledControl.swift`. A role is named for what it marks, not for its hue, and never takes the name the build
// makes for a colour set (`AssetSymbolClashTests`). A role lands here with its first user.

extension ShapeStyle where Self == Color {
    /// The mark of something that went wrong: a field that cannot be read, a share that did not go through
    static var statusProblem: Color { .red }
    /// The mark of something that works and lacks a part, such as a CV whose import left details out
    static var statusCaution: Color { .orange }
    /// The fill of a swipe action that removes what the person made. The system draws its symbol in white.
    static var destructiveFill: Color { .red }
    /// The bin of a row that removes an entry: the red of the system's role that removes, which draws the row's words
    static var removalMark: Color { .red }
    /// The sign of a row that adds an entry: a green deep enough to reach 3:1 on a row (`PositiveMarkColor`, #696)
    static var addMark: Color { Color(ColorResource(name: "PositiveMarkColor", bundle: .main)) }
    /// The mark of work the store holds, beside "Saved on this device" in the editor's bar: the same green, on the bar
    static var savedMark: Color { Color(ColorResource(name: "PositiveMarkColor", bundle: .main)) }
}
