import Testing

/// The margins of a form's rows come from the width in the layout itself. Kept in state and set by `onGeometryChange`,
/// they can miss the last width when a screen opens in a narrow window on an iPad: 3 openings of 60 kept the margins of
/// the wide window, and the rows stayed a thin column (#718). No test on a device provokes it each time, so the code is
/// read here.
@Suite("Readable width - the margins of a form's rows are worked out in the layout")
struct ReadableWidthInLayoutTests {
    private static let path = "PrestoCVNext/DesignSystem/ReadableWidthModifier.swift"

    /// Whether `source` reads the width in the layout and keeps none in state
    static func readsTheWidthInTheLayout(_ source: String) -> Bool {
        let code = SwiftCode(source).skeleton.joined(separator: "\n")
        return code.contains("GeometryReader") && !code.contains("onGeometryChange") && !code.contains("@State")
    }

    @Test("the modifier reads the width in the layout")
    func theModifier() throws {
        let source = try Repository.text(Self.path)

        #expect(source.contains("func readableScrollContent()"), "The modifier has left \(Self.path)")
        #expect(Self.readsTheWidthInTheLayout(source), "Read the width with GeometryReader, not from a callback")
    }

    @Test("the check finds a width kept in state, a callback and no reading at all", arguments: [
        "GeometryReader { proxy in content }\n@State private var margins = 0",
        "GeometryReader { proxy in content }\n.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in }",
        "// GeometryReader\ncontent",
    ])
    func findsTheOldWay(source: String) {
        #expect(!Self.readsTheWidthInTheLayout(source))
    }
}
