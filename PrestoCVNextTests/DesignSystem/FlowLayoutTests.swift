import SwiftUI
import Testing
@testable import PrestoCV

/// Where the pieces of a flow stand (#697): side by side while the line holds them, with the small gap between them,
/// then on the next line under the tallest piece of the line before; one per line at the accessibility text sizes;
/// never wider than the line.
@Suite("FlowLayout")
struct FlowLayoutTests {

    private let chip = CGSize(width: 80, height: 44)

    @Test("Pieces stand side by side with the small gap, and the next goes under once the line is full")
    func piecesWrap() {
        let placed = FlowLines.placed([chip, chip, chip], width: 200, onePerLine: false)

        #expect(placed.frames.map(\.origin) == [
            CGPoint(x: 0, y: 0), CGPoint(x: 80 + Spacing.small, y: 0), CGPoint(x: 0, y: 44),
        ])
        #expect(placed.size == CGSize(width: 160 + Spacing.small, height: 88))
    }

    @Test("A piece that fits only without the gap goes on the next line")
    func theGapCounts() {
        let placed = FlowLines.placed([chip, chip], width: 160 + Spacing.small - 1, onePerLine: false)

        #expect(placed.frames.map(\.minY) == [0, 44])
    }

    @Test("At the accessibility text sizes each piece stands on a line of its own")
    func onePerLine() {
        let placed = FlowLines.placed([chip, chip, chip], width: 400, onePerLine: true)

        #expect(placed.frames.map(\.origin) == [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 44), CGPoint(x: 0, y: 88)])
    }

    @Test("A piece wider than the line takes the line's width, and the next line starts under the tallest piece")
    func widePieceKeepsToTheLine() {
        let wide = CGSize(width: 500, height: 60)
        let placed = FlowLines.placed([chip, wide, chip], width: 300, onePerLine: false)

        #expect(placed.frames.map(\.width) == [80, 300, 80])
        #expect(placed.frames.map(\.minY) == [0, 44, 104])
        #expect(placed.size.width == 300)
    }

    @Test("No piece takes no room")
    func nothingIsEmpty() {
        let placed = FlowLines.placed([], width: 300, onePerLine: false)

        #expect(placed.frames.isEmpty)
        #expect(placed.size == .zero)
    }
}
