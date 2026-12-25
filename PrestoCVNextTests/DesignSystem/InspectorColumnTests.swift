import SwiftUI
import Testing
@testable import PrestoCV

@Suite("The column beside a page needs a wide room")
struct InspectorColumnTests {
    @Test("a wide room that is wider than tall holds the column", arguments: [
        CGSize(width: 1120, height: 834), CGSize(width: 1376, height: 1032), CGSize(width: 1133, height: 744)
    ])
    func fits(room: CGSize) {
        #expect(InspectorColumn.fits(in: room))
    }

    @Test("a room that is narrow, or as tall as it is wide, shows the page alone", arguments: [
        CGSize(width: 1119, height: 700), CGSize(width: 1032, height: 1376), CGSize(width: 1200, height: 1200),
        CGSize(width: 393, height: 852)
    ])
    func doesNotFit(room: CGSize) {
        #expect(!InspectorColumn.fits(in: room))
    }
}
