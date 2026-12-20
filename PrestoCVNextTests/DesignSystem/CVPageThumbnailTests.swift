#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The pages the CV list draws (#694): a row with the page of a CV whose look is not known yet carries no colour, as the
/// row does; a known page shows the ink of its palette; the quiet button of the card is grey, never the accent; and a
/// list of many pages draws at once, as nothing is rendered or kept.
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

    @Test("Forty rows with their pages are laid out and drawn in well under a second")
    func manyPagesDrawAtOnce() throws {
        let rows = List {
            ForEach(0..<40, id: \.self) { index in
                ListRow("CV \(index)", detail: "Mara Ellison · Engineer", note: nil, status: nil,
                        leading: .page(PageLook(sketch: PageSketch.allCases[index % PageSketch.allCases.count],
                                                palette: Self.ocean), .small))
            }
        }
        let start = ContinuousClock.now
        let host = UIHostingController(rootView: rows)
        host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 4000)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        _ = UIGraphicsImageRenderer(size: host.view.bounds.size).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let elapsed = ContinuousClock.now - start

        #expect(elapsed < .milliseconds(1000), "Forty pages took \(elapsed)")
    }
}
#endif
