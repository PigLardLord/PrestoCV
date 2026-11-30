import UIKit
import XCTest

/// A part of a screenshot in gray levels, to tell whether a page is drawn. PDFKit lays a PDF's pages out at once but
/// draws them a moment later on its own queues, and says nothing once it has drawn them: a screenshot that needs the
/// drawn page reads the pixels. A drawn page holds ink, the dark pixels of its text, and stands still: two captures of
/// it are the same. A page laid out and not drawn yet is light all over, on the screenshots' light appearance.
struct ScreenPart: Equatable {
    /// One gray level a pixel, row by row from the top.
    let levels: [UInt8]
    /// The pixels of a row.
    let width: Int

    /// The share of the pixels that a page with text has at the very least: the first page of a CV on the export sheet
    /// holds about 2 % of dark pixels (2.0 % to 2.4 % on the store's captures), a page laid out and not drawn yet none,
    /// and the least is a quarter of that 2 %.
    static let leastInk = 0.005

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

    /// The share of its pixels darker than mid gray.
    var ink: Double { Double(levels.count { $0 < 128 }) / Double(levels.count) }

    /// Whether `first` and `second`, two captures of a page in that order, show it drawn: with ink, and the same on
    /// both, so PDFKit had nothing left to draw between them.
    static func isDrawnPage(_ first: ScreenPart, then second: ScreenPart) -> Bool {
        first == second && first.ink >= leastInk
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
/// hidden from it, as from VoiceOver (`ExportSheetView`). The page is an A4 shape centred over the line that counts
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
