import SwiftUI
import Testing
@testable import PrestoCV

/// Pieces side by side (`SideBySide`, `NameAndValue`, #729): at the default text size two short texts stand on one
/// line, so the pair is less tall than the two texts together; at an accessibility text size they stand one under the
/// other, so the pair is at least as tall as the two together. Each case of `SideBySidePieces` is measured.
@Suite("Side by side: on one line at the default text size, one under the other at the accessibility sizes")
@MainActor
struct SideBySideTests {

    #if os(iOS)
    /// The default text size and an accessibility one, each with whether the pieces stand side by side there.
    private static let sizes: [(textSize: DynamicTypeSize, sideBySide: Bool)] = [
        (textSize: .large, sideBySide: true),
        (textSize: .accessibility3, sideBySide: false),
    ]

    /// Checks the pair against the heights of its two texts, measured alone at the same text size.
    private func check(_ name: String, pair: AnyView) throws {
        for size in Self.sizes {
            let first = try laidOutSize(of: Text(verbatim: "a"), at: size.textSize).height
            let second = try laidOutSize(of: Text(verbatim: "b"), at: size.textSize).height
            let drawn = try laidOutSize(of: pair, at: size.textSize).height
            let expected = size.sideBySide ? "side by side" : "one under the other"
            let message = "`\(name)` at `\(size.textSize)`: `\(drawn)` points for pieces of `\(first)` and `\(second)` "
                + "points; expected `\(expected)`."

            #expect(size.sideBySide ? drawn < first + second : drawn >= first + second, Comment(rawValue: message))
        }
    }

    @Test("Each case of SideBySidePieces puts two texts on one line, then one under the other")
    func eachCaseOfSideBySide() throws {
        for pieces in SideBySidePieces.allCases {
            let pair = SideBySide(pieces) {
                Text(verbatim: "a")
                Text(verbatim: "b")
            }
            try check("\(pieces)", pair: AnyView(pair))
        }
    }

    @Test("A name and its value stand on one line, then one under the other")
    func nameAndValue() throws {
        let pair = NameAndValue {
            Text(verbatim: "a")
        } value: {
            Text(verbatim: "b")
        }
        try check("NameAndValue", pair: AnyView(pair))
    }
    #endif
}
