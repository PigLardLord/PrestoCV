#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The pages the CV list draws (#694): a row with the page of a CV whose look is not known yet carries no colour, as the
/// row does; a known page shows the ink of its palette; the quiet button of the card is grey, never the accent; and a
/// list of many pages costs little more than the same rows with no page, as nothing is rendered or kept.
@MainActor
@Suite("CVPageThumbnail")
struct CVPageThumbnailTests {
    /// A palette of a deep blue ink on a white page, as a CV's palette gives it
    private static let ocean = PagePalette(ink: (red: 0.1, green: 0.25, blue: 0.6), page: (red: 1, green: 1, blue: 1))

    @Test(
        "A row with the page of a look not known yet carries no colour", arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func unknownPageIsGrey(style: UIUserInterfaceStyle) throws {
        let list = List {
            ListRow("Site foreman · Maasbouw", detail: "2019 – 2023", note: "list.delete.message", status: nil,
                    leading: .page(nil, .small))
        }
        .listStyle(.sidebar)
        let pixels = try Pixels(of: list, in: style)

        #expect(
            pixels.mostColourful.chroma < 0.12, "The outline shows a colour in \(style.name): \(pixels.mostColourful.hex)"
        )
        #expect(pixels.brightest - pixels.darkest > 0.5, "The row's text stands out in \(style.name).")
    }

    @Test("A page of a known look shows the ink of its palette", arguments: PageSketch.allCases)
    func knownPageShowsItsInk(sketch: PageSketch) throws {
        let page = CVPageThumbnail(PageLook(sketch: sketch, palette: Self.ocean), size: .card)
        let pixels = try Pixels(of: page, in: .light)

        #expect(pixels.mostColourful.chroma > 0.3, "The \(sketch) page shows no ink: \(pixels.mostColourful.hex)")
    }

    @Test(
        "The quiet button is grey with words in the text's colour, never the accent",
        arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func quietButtonIsGrey(style: UIUserInterfaceStyle) throws {
        let list = List {
            QuietCapsuleButton("list.action.export", symbol: .export, label: "list.action.export") {}
        }
        let pixels = try Pixels(of: list, in: style)

        #expect(
            pixels.mostColourful.chroma < 0.12, "The button shows a colour in \(style.name): \(pixels.mostColourful.hex)"
        )
        #expect(pixels.brightest - pixels.darkest > 0.5, "The button's words stand out in \(style.name).")
    }

    /// Measured against the same rows with no page, drawn the same way after a first draw of each, so that the cost
    /// of the first list and the load of the simulator count on both sides: a time alone failed under the load of two
    /// simulators (5.7 s for forty rows, #694).
    @Test("Forty rows with their pages draw in at most three times the time of the same rows with no page")
    func manyPagesDrawAtOnce() throws {
        let withPages = try Self.drawingTime { index in
            ListRow("CV \(index)", detail: "Mara Ellison · Engineer", note: nil, status: nil,
                    leading: .page(PageLook(sketch: PageSketch.allCases[index % PageSketch.allCases.count],
                                            palette: Self.ocean), .small))
        }
        let withoutPages = try Self.drawingTime { index in
            ListRow("CV \(index)", detail: "Mara Ellison · Engineer", note: nil, status: nil)
        }

        #expect(withPages < withoutPages * 3, "Forty pages took \(withPages), the rows alone \(withoutPages)")
    }

    /// The time to lay out and draw forty rows in a list, the second time they are drawn.
    private static func drawingTime(_ row: @escaping (Int) -> ListRow) throws -> Duration {
        let rows = List { ForEach(0..<40, id: \.self) { index in row(index) } }
        _ = draw(rows)
        let start = ContinuousClock.now
        _ = draw(rows)
        return ContinuousClock.now - start
    }

    private static func draw(_ view: some View) -> UIImage {
        let host = UIHostingController(rootView: view)
        host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 4000)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        return UIGraphicsImageRenderer(size: host.view.bounds.size).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
    }
}
#endif
