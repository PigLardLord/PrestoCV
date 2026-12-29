import UIKit
import XCTest

/// The check that the store screenshot of the export sheet makes before it is taken (#408): the page of the preview
/// must be drawn, not only laid out. PDFKit lays the pages out at once and draws them a moment later, so these tests
/// stand for a drawing that comes late with made-up screens, with no app: a page laid out and still empty, a page
/// drawing between two captures, a page drawn in part that stands still, a drawn page; and where the page's text lies
/// against the corner button and the bar.
final class ScreenPartUITests: RuntimeIssueFailingTestCase {

    /// The screen of the made-up captures, in pixels, and the page on it, as on an iPhone at three pixels a point.
    private let screen = (width: 1320, height: 2868)
    private let page = CGRect(x: 48, y: 420, width: 1224, height: 1731)

    // MARK: Tests

    /// A page laid out and not drawn yet is white on the preview's gray, and stays so on the next capture: the
    /// screenshot waits.
    @MainActor
    func testAPageLaidOutAndNotDrawnKeepsTheScreenshotWaiting() throws {
        let empty = try XCTUnwrap(ScreenPart(of: capture(textLines: 0), in: page), "The page is on the capture")
        let again = try XCTUnwrap(ScreenPart(of: capture(textLines: 0), in: page), "The page is on the capture")
        XCTAssertEqual(empty.ink, 0, "An empty page holds no ink")
        XCTAssertFalse(ScreenPart.isDrawnPage(empty, then: again), "An empty page that stands still is not drawn")
    }

    /// While PDFKit draws, the captures differ: the first one empty, or with fewer lines, and the next one with more.
    @MainActor
    func testAPageThatIsDrawingKeepsTheScreenshotWaiting() throws {
        let empty = try XCTUnwrap(ScreenPart(of: capture(textLines: 0), in: page), "The page is on the capture")
        let some = try XCTUnwrap(ScreenPart(of: capture(textLines: 8), in: page), "The page is on the capture")
        let all = try XCTUnwrap(ScreenPart(of: capture(textLines: 30), in: page), "The page is on the capture")
        XCTAssertFalse(ScreenPart.isDrawnPage(empty, then: all), "A page drawn between the captures is still drawing")
        XCTAssertFalse(ScreenPart.isDrawnPage(some, then: all), "A page that gained lines is still drawing")
    }

    /// PDFKit can draw a part of the page, then stop for longer than the half second between two captures before it
    /// draws the rest: both captures show the same lines at the top, with ink, and the rest of the page empty.
    @MainActor
    func testAPageDrawnInPartThatStandsStillKeepsTheScreenshotWaiting() throws {
        let top = try XCTUnwrap(ScreenPart(of: capture(textLines: 8), in: page), "The page is on the capture")
        let again = try XCTUnwrap(ScreenPart(of: capture(textLines: 8), in: page), "The page is on the capture")
        XCTAssertGreaterThanOrEqual(top.ink, ScreenPart.leastInk, "The part drawn holds ink")
        XCTAssertEqual(top.inkOfBands.last, 0, "The page's lowest quarter is not drawn")
        XCTAssertFalse(ScreenPart.isDrawnPage(top, then: again), "A page drawn at its top only is still drawing")
    }

    /// A drawn page holds the ink of its text from its top to its bottom, the same on both captures: the screenshot is
    /// taken.
    @MainActor
    func testADrawnPageLetsTheScreenshotBeTaken() throws {
        let drawn = try XCTUnwrap(ScreenPart(of: capture(textLines: 30), in: page), "The page is on the capture")
        let again = try XCTUnwrap(ScreenPart(of: capture(textLines: 30), in: page), "The page is on the capture")
        XCTAssertGreaterThanOrEqual(drawn.ink, ScreenPart.leastInk, "A page with text holds ink")
        XCTAssertTrue(ScreenPart.isDrawnPage(drawn, then: again), "A drawn page that stands still is drawn")
    }

    /// The small page of the export sheet (#699) draws a CV's text in thin strokes: few of its pixels are as dark as
    /// mid gray, most are the light gray of a glyph's edge. A drawn small page holds that gray from its top to its
    /// bottom, the same on both captures: the screenshot is taken.
    @MainActor
    func testASmallPageWithThinTextIsDrawn() throws {
        // The gray of a thin glyph's edge on the small page: lighter than mid gray, darker than the page's white
        let edge: CGFloat = 0.6
        let drawn = try XCTUnwrap(ScreenPart(of: capture(textLines: 30, gray: edge), in: page), "The page is captured")
        let again = try XCTUnwrap(ScreenPart(of: capture(textLines: 30, gray: edge), in: page), "The page is captured")
        XCTAssertGreaterThanOrEqual(drawn.inkOfBands.min() ?? 0, ScreenPart.leastInk, "Each quarter holds the thin text")
        XCTAssertTrue(ScreenPart.isDrawnPage(drawn, then: again), "A small page drawn in thin text is drawn")
    }

    /// A part of the screen with no whole pixel on it is none, rather than a part with no ink.
    @MainActor
    func testAPartOffTheScreenIsNone() throws {
        let image = try capture(textLines: 30)
        XCTAssertNil(ScreenPart(of: image, in: CGRect(x: 2000, y: 0, width: 100, height: 100)), "Right of the screen")
        XCTAssertNil(ScreenPart(of: image, in: CGRect(x: 10, y: 10, width: 0.4, height: 100)), "Less than a pixel wide")
        XCTAssertNil(ScreenPart(of: image, in: CGRect(x: 10, y: 10, width: 100, height: 0)), "No height")
    }

    /// The text area is inside the page, above its corner button, and under the bar where the page's top lies under it.
    @MainActor
    func testTheTextAreaIsThePageAboveItsCornerButton() {
        // A page of 360 by 509 points from (40, 100), its button 44 points square and 8 in from its lower right corner,
        // and the line that counts the pages centred under it
        let page = CGRect(x: 40, y: 100, width: 360, height: 360 / ExportPreviewPage.shape)
        let corner = CGRect(x: page.maxX - 8 - 44, y: page.maxY - 8 - 44, width: 44, height: 44)
        let pageCount = CGRect(x: page.midX - 30, y: page.maxY + 16, width: 60, height: 18)

        let area = ExportPreviewPage.textArea(corner: corner, pageCount: pageCount, barBottom: 60)
        XCTAssertEqual(area.minX, page.minX, accuracy: 0.001, "The area starts at the page's leading edge")
        XCTAssertEqual(area.maxX, page.maxX, accuracy: 0.001, "The area ends at the page's trailing edge")
        XCTAssertEqual(area.minY, page.minY, accuracy: 0.001, "The area starts at the page's top")
        XCTAssertEqual(area.maxY, corner.minY, accuracy: 0.001, "The area ends above the corner button")

        let underTheBar = ExportPreviewPage.textArea(corner: corner, pageCount: pageCount, barBottom: 130)
        XCTAssertEqual(underTheBar.minY, 130, accuracy: 0.001, "The area leaves out the bar over the page's top")
        XCTAssertEqual(underTheBar.maxY, corner.minY, accuracy: 0.001, "The area still ends above the corner button")
    }

    /// The share sheet opens with a blank page and the file's name in mid gray: the screenshot waits, also when only
    /// one of the two has come, and is taken once both show the file and stand still.
    @MainActor
    func testAShareSheetThatHasNotReadItsFileKeepsTheScreenshotWaiting() throws {
        let gray = try XCTUnwrap(ScreenPart(of: capture(textLines: 1, gray: 0.54), in: page), "The gray is captured")
        let dark = try XCTUnwrap(ScreenPart(of: capture(textLines: 1, gray: 0.1), in: page), "The ink is captured")
        XCTAssertFalse(ShareSheetHeader.isFilled([gray, gray], then: [gray, gray]), "The sheet is still loading")
        XCTAssertFalse(ShareSheetHeader.isFilled([dark, gray], then: [dark, gray]), "The name is still loading")
        XCTAssertFalse(ShareSheetHeader.isFilled([gray, dark], then: [gray, dark]), "The page is still loading")
        XCTAssertFalse(ShareSheetHeader.isFilled([gray, gray], then: [dark, dark]), "The file came in between")
        XCTAssertFalse(ShareSheetHeader.isFilled([dark], then: [dark]), "A part of the header is off the screen")
        XCTAssertTrue(ShareSheetHeader.isFilled([dark, dark], then: [dark, dark]), "The sheet shows the file")
    }

    /// The header is the top of the sheet: the small page at its leading edge, and the name in the rest of the width.
    @MainActor
    func testTheShareSheetsHeaderIsItsTop() {
        let header = ShareSheetHeader(of: CGRect(x: 10, y: 320, width: 420, height: 360))
        XCTAssertEqual(header.page, CGRect(x: 10, y: 320, width: 80, height: 104), "The page is at the leading edge")
        XCTAssertEqual(header.name, CGRect(x: 90, y: 320, width: 340, height: 104), "The name has the rest")
    }

    // MARK: Helpers

    /// A made-up capture of the export sheet: the preview's gray, its white page, and `textLines` lines of text in
    /// `gray` from the page's top, as PDFKit draws them.
    private func capture(textLines: Int, gray: CGFloat = 0.1) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: screen.width,
            height: screen.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), "A bitmap for the capture")
        // Draws from the top left corner, as the screen's points
        context.translateBy(x: 0, y: CGFloat(screen.height))
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(gray: 0.93, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: screen.width, height: screen.height))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(page)
        context.setFillColor(gray: gray, alpha: 1)
        for line in 0 ..< textLines {
            context.fill(CGRect(x: page.minX + 90, y: page.minY + 90 + CGFloat(line) * 48, width: 700, height: 14))
        }
        return try XCTUnwrap(context.makeImage(), "The capture")
    }
}
