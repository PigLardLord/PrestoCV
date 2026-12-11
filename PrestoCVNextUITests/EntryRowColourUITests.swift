import UIKit
import XCTest

/// Teal marks only what acts (#622). The row of a job, a study or a language shows the CV's own text, so it reads as text:
/// its title in the primary colour, its line in grey and its arrow in a lighter grey, and the level of a language in grey. The
/// test reads the colours the screen shows, not the code that asks for them: inside a button of a form a hierarchical style
/// takes the button's tint, and only the rendered pixels say what the person sees.
final class EntryRowColourUITests: RuntimeIssueFailingTestCase {

    /// The most a text of the CV may be coloured, in a share of the full range between its channels: the greys of the system
    /// have none (a hair of blue at most), and the accent in either mode has more than half.
    private static let greyChroma = 0.12

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Rows

    /// The simulator on a Mac draws a UI test's screen light whatever the setting, so dark mode is drawn by
    /// `EntryRowColourTests`, in a window of its own.
    @MainActor
    func testRowsReadAsText() throws {
        let app = try launch()
        try checkRows(in: app)
    }

    /// The first row of a job, of a study and of a language: its title, its line and its arrow carry no accent.
    @MainActor
    private func checkRows(in app: XCUIApplication) throws {
        for section in ["experiences", "education"] {
            guard app.opensOnAPage(section) else {
                throw XCTSkip("The rows of \(section) that open a page show only at a compact width: a regular width "
                              + "edits the section in place")
            }
            let row = app.buttons.matching(identifier: "editor.entry.\(section)").firstMatch
            app.scrollForm(until: row, named: "The first row of \(section)")
            guard let picture = Picture(of: row, in: app) else { return }
            let width = Double(picture.width)
            let height = Double(picture.height)
            // The title is in the upper half, the line in the lower half, the arrow at the trailing edge
            let regions: [(name: String, area: CGRect)] = [
                ("title", CGRect(x: 0, y: 0, width: width * 0.8, height: height * 0.5)),
                ("line", CGRect(x: 0, y: height * 0.5, width: width * 0.8, height: height * 0.5)),
                ("arrow", CGRect(x: width * 0.88, y: 0, width: width * 0.12, height: height)),
            ]
            for region in regions {
                let ink = picture.ink(in: region.area)
                XCTAssertLessThan(
                    ink.chroma, Self.greyChroma,
                    "\(section): the \(region.name) of the row shows \(ink)"
                )
            }
            keep("\(section) row", app.screenshot())
        }
    }

    // MARK: Level

    /// The level of a language shows in grey and opens its menu: on the language's page at a compact width, in the
    /// form at a regular width, which edits the language in place with the same menu.
    @MainActor
    func testLevelOfALanguageIsGreyAndOpensItsMenu() throws {
        let app = try launch()
        if app.opensOnAPage("languages") {
            let row = app.buttons.matching(identifier: "editor.entry.languages").firstMatch
            app.scrollForm(until: row, named: "The first row of languages")
            row.tap()
            XCTAssertTrue(app.entryPage.waitForExistence(timeout: 30), "The row opens its page")
        }
        let menu = app.buttons.matching(identifier: "editor.field.languageProficiency").firstMatch
        app.scrollForm(until: menu, named: "The level of the language")
        guard let picture = Picture(of: menu, in: app) else { return }
        let width = Double(picture.width)
        // The value is on the trailing side, before the arrows of the menu
        let ink = picture.ink(in: CGRect(x: width * 0.5, y: 0, width: width * 0.4, height: Double(picture.height)))
        XCTAssertLessThan(ink.chroma, Self.greyChroma, "The level of a language shows \(ink)")
        keep("language page", app.screenshot())
        menu.tap()
        XCTAssertTrue(app.buttons["Not set"].waitForExistence(timeout: 30), "The level still opens its menu")
    }

    // MARK: Launching

    /// The complete CV in English, opened on its form.
    @MainActor
    private func launch() throws -> XCUIApplication {
        let cv = ScreenshotLanguage.english.cv(saved: Date.now.addingTimeInterval(-60))
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ] + (try LaunchSeed.arguments([cv]))
        app.launch()
        let row = app.listRow(titled: cv.title)
        XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows \(cv.title)")
        row.tap()
        XCTAssertTrue(app.textFields["editor.field.title"].waitForExistence(timeout: 30), "The form of \(cv.title) opens")
        return app
    }

    private func keep(_ name: String, _ screenshot: XCUIScreenshot) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

// MARK: - Pixels

/// A colour as the screen shows it, each channel from 0 to 1.
struct InkColour: CustomStringConvertible {
    let red: Double
    let green: Double
    let blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(rgb key: UInt32) {
        self.init(red: Double(key >> 16 & 255) / 255, green: Double(key >> 8 & 255) / 255, blue: Double(key & 255) / 255)
    }

    /// How far apart its channels are: 0 for a grey, 0.85 for the accent of dark mode.
    var chroma: Double { max(red, green, blue) - min(red, green, blue) }

    /// The mean of its channels, from 0 (black) to 1 (white).
    var brightness: Double { (red + green + blue) / 3 }

    var description: String {
        String(format: "#%02X%02X%02X (chroma %.2f)", Int(red * 255), Int(green * 255), Int(blue * 255), chroma)
    }
}

/// The pixels of a screenshot, in sRGB.
struct Picture {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    /// The pixels of `element` as the screen shows them: the app's screenshot, cut to the element's frame. An element's own
    /// screenshot is drawn light whatever the appearance of the device.
    /// Nil, with an issue recorded, when the element's frame lies outside the screenshot.
    @MainActor
    init?(of element: XCUIElement, in app: XCUIApplication) {
        let image = app.screenshot().image
        let scale = image.scale
        let frame = element.frame
        let area = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        guard let cropped = image.cgImage?.cropping(to: area) else {
            XCTFail("The frame \(frame) of the element is outside the screenshot")
            return nil
        }
        self.init(UIImage(cgImage: cropped))
    }

    init(_ image: UIImage) {
        let cg = image.cgImage!
        let width = cg.width
        let height = cg.height
        self.width = width
        self.height = height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        data.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        bytes = data
    }

    /// The colour most of an area has.
    func background(in area: CGRect) -> InkColour {
        InkColour(rgb: mostCommon(in: area) ?? 0)
    }

    /// The colour of the text in an area: the pixel farthest from the background, which is the colour most of the area has.
    func ink(in area: CGRect) -> InkColour {
        let counts = histogram(in: area)
        guard let background = counts.max(by: { $0.value < $1.value })?.key else { return InkColour(red: 0, green: 0, blue: 0) }
        var best = background
        var distance = 0
        for key in counts.keys {
            let far = Self.distance(key, background)
            if far > distance { distance = far; best = key }
        }
        return Self.colour(best)
    }

    private func histogram(in area: CGRect) -> [UInt32: Int] {
        let x0 = max(0, Int(area.minX)), x1 = min(width, Int(area.maxX))
        let y0 = max(0, Int(area.minY)), y1 = min(height, Int(area.maxY))
        var counts: [UInt32: Int] = [:]
        for y in y0..<y1 {
            for x in x0..<x1 { counts[pixel(x, y), default: 0] += 1 }
        }
        return counts
    }

    private func mostCommon(in area: CGRect) -> UInt32? {
        histogram(in: area).max(by: { $0.value < $1.value })?.key
    }

    private func pixel(_ x: Int, _ y: Int) -> UInt32 {
        let at = (y * width + x) * 4
        return UInt32(bytes[at]) << 16 | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2])
    }

    private static func distance(_ a: UInt32, _ b: UInt32) -> Int {
        let (ar, ag, ab) = (Int(a >> 16 & 255), Int(a >> 8 & 255), Int(a & 255))
        let (br, bg, bb) = (Int(b >> 16 & 255), Int(b >> 8 & 255), Int(b & 255))
        return abs(ar - br) + abs(ag - bg) + abs(ab - bb)
    }

    private static func colour(_ key: UInt32) -> InkColour { InkColour(rgb: key) }
}
