import UIKit
import XCTest

/// A part of a screenshot in gray levels, to tell whether a page is drawn. PDFKit lays a PDF's pages out at once but
/// draws them a moment later on its own queues, and says nothing once it has drawn them: a screenshot that needs the
/// drawn page reads the pixels. A drawn page holds ink, the dark pixels of its text, from its top to its bottom, and
/// stands still: two captures of it are the same. A page laid out and not drawn yet is light all over, on the
/// screenshots' light appearance, and a page drawn in part is light where it is not drawn yet.
struct ScreenPart: Equatable {
    /// One gray level a pixel, row by row from the top.
    let levels: [UInt8]
    /// The pixels of a row.
    let width: Int

    /// The bands of rows of equal height, from the top, that a drawn page holds ink in each of: each quarter of a CV's
    /// first page holds text. A page drawn in part that stands still for longer than the time between two captures
    /// holds none in a band it has not drawn yet. Columns are no such band: the right of a CV's page is often empty.
    static let bands = 4

    /// The share of the pixels that each band of a page with text has at the very least: each quarter of the small first
    /// page of a CV on the export sheet (#699) holds 1.8 % to 9.7 % of ink on the walk's captures of the iPhone and the
    /// iPad, a page laid out and not drawn yet none, and the least is under a third of the lowest.
    static let leastInk = 0.005

    /// The gray level under which a pixel is ink, three quarters of white: the small page draws its text in strokes
    /// thinner than a pixel, mostly the light gray of a glyph's edge, so mid gray left its lowest quarter at 0.2 % of
    /// ink, drawn as it was (#699). The page's white and a page laid out and not drawn yet stay above it.
    static let inkLevel: UInt8 = 192

    /// The whole pixels of `image` inside `pixels`, a rectangle of the image's pixels from its top left corner; nil
    /// when that rectangle holds no whole pixel of the image. A pixel that the rectangle's edge cuts is left out.
    init?(of image: CGImage, in pixels: CGRect) {
        let left = pixels.minX.rounded(.up)
        let top = pixels.minY.rounded(.up)
        let right = pixels.maxX.rounded(.down)
        let bottom = pixels.maxY.rounded(.down)
        guard right - left >= 1, bottom - top >= 1 else { return nil }
        let whole = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        let inside = whole.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard !inside.isNull, inside.width >= 1, inside.height >= 1, let cropped = image.cropping(to: inside) else {
            return nil
        }
        let width = cropped.width
        let height = cropped.height
        var levels = [UInt8](repeating: 0, count: width * height)
        let drawn = levels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.levels = levels
        self.width = width
    }

    /// The share of its pixels darker than `inkLevel`.
    var ink: Double { Self.ink(of: levels[...]) }

    /// The gray level of its darkest pixel.
    var darkest: UInt8 { levels.min() ?? .max }

    /// The ink of each of its `bands`, from the top; none in a band with no row, on a part less than `bands` rows high.
    var inkOfBands: [Double] {
        let height = levels.count / width
        return (0 ..< Self.bands).map { band in
            let rows = (band * height / Self.bands) ..< ((band + 1) * height / Self.bands)
            return rows.isEmpty ? 0 : Self.ink(of: levels[(rows.lowerBound * width) ..< (rows.upperBound * width)])
        }
    }

    /// Whether `first` and `second`, two captures of a page in that order, show it drawn: with ink in each of its
    /// `bands`, from its top to its bottom, and the same on both, so PDFKit had nothing left to draw between them.
    ///
    /// Its limit: it catches a page laid out and still empty, and a page drawn at its top only, that stand still
    /// between the captures. It lets through a page with ink in each of its quarters and some lines still missing, as
    /// its last lines, and a page drawn on its left side only. On the made-up page of `ScreenPartUITests`, with its
    /// 30 lines, 26 of them from the top pass. PDFKit says nothing once it has drawn a page, so nothing surer than its
    /// pixels tells. A screenshot of such a page is caught only by looking at the set before uploading it (the contact
    /// sheets of `docs/release/store-listing.md`).
    static func isDrawnPage(_ first: ScreenPart, then second: ScreenPart) -> Bool {
        first == second && first.inkOfBands.allSatisfy { $0 >= leastInk }
    }

    /// The share of `levels` darker than `inkLevel`; `levels` holds at least one.
    private static func ink(of levels: ArraySlice<UInt8>) -> Double {
        Double(levels.count { $0 < inkLevel }) / Double(levels.count)
    }

    /// The part of the screen inside `points` now, in the points of `app`'s frame; nil when it lies off the screen.
    @MainActor
    static func onScreen(_ points: CGRect, of app: XCUIApplication) -> ScreenPart? {
        guard let image = XCUIScreen.main.screenshot().image.cgImage, app.frame.width > 0 else { return nil }
        let scale = CGFloat(image.width) / app.frame.width
        return ScreenPart(of: image, in: points.applying(CGAffineTransform(scaleX: scale, y: scale)))
    }
}

/// Where the page of the export sheet's preview lies, from what XCUITest reads of the sheet: the preview itself is
/// hidden from it, as from VoiceOver (`PagePreview`). The page is an A4 shape centred over the line that counts
/// its pages, with its corner button in its lower trailing corner, `Spacing.small` in from both edges.
enum ExportPreviewPage {
    /// The A4 shape, its width over its height, as `PageShape.a4`.
    static let shape = 210.0 / 297.0
    /// The room between the corner button and the page's edges, as `Spacing.small`.
    static let cornerInset = 8.0

    /// The part of the page above its corner button and under the bar whose bottom is `barBottom`, in points: the
    /// page's text and none of the button's symbol, the bar's title or what lies around the page.
    static func textArea(corner: CGRect, pageCount: CGRect, barBottom: CGFloat) -> CGRect {
        let right = corner.maxX + cornerInset
        let half = right - pageCount.midX
        let top = corner.maxY + cornerInset - 2 * half / shape
        let from = max(top, barBottom)
        return CGRect(x: right - 2 * half, y: from, width: 2 * half, height: max(0, corner.minY - from))
    }
}

/// The top of the system's share sheet, which names the file that is shared. The sheet opens before it has read the
/// file: a blank page and the file's name, both in mid gray. Once it has, it shows the file's first page and its name
/// in black. On the iPad another process draws the sheet and its texts do not reach XCUITest, so the pixels tell.
struct ShareSheetHeader {
    /// The small page at the leading edge, in points.
    let page: CGRect
    /// The file's name beside it, in points.
    let name: CGRect

    /// The height of the header, above the row of apps, whose icons are dark from the start.
    static let height = 104.0
    /// The width that holds the small page and none of the name.
    static let pageWidth = 80.0
    /// The gray level under which a pixel is the file's own ink: on the screenshots' light appearance the blank page
    /// and the gray name are no darker than 137, the file's page goes down to 64 or less and its name to 10.
    static let inkLevel: UInt8 = 100

    /// The header of the sheet that fills `sheet`, in points.
    init(of sheet: CGRect) {
        page = CGRect(x: sheet.minX, y: sheet.minY, width: Self.pageWidth, height: Self.height)
        name = CGRect(
            x: page.maxX, y: sheet.minY, width: max(0, sheet.width - Self.pageWidth), height: Self.height)
    }

    /// Whether `first` and `second`, two captures of the header's parts in that order, show the file: with its ink in
    /// each part, and the same on both, so nothing was still coming in between them.
    static func isFilled(_ first: [ScreenPart], then second: [ScreenPart]) -> Bool {
        first.count == 2 && first == second && first.allSatisfy { $0.darkest < inkLevel }
    }

    /// The two parts on the screen now; fewer when one lies off it.
    @MainActor
    func onScreen(of app: XCUIApplication) -> [ScreenPart] {
        [page, name].compactMap { ScreenPart.onScreen($0, of: app) }
    }
}
