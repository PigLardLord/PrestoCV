import UIKit
import XCTest

/// The ways to start of the first run are rows, each with a tile, a title and a line under it (#695, HIG: Layout): never
/// under the smallest tap target at any text size, and growing with the text. Apple's large buttons of the app are
/// measured by `ActionButtonTests` and `NoticeEmphasisUITests`.
final class ButtonSizeUITests: RuntimeIssueFailingTestCase {
    private let ways = ["start.import", "start.examples", "start.blank"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheWaysToStartAreTallEnoughToTapAtTheDefaultSize() throws {
        let app = try launch(at: .large)
        for way in ways {
            let height = button(way, in: app).frame.height
            XCTAssertGreaterThanOrEqual(height, LargeButton.tapTarget, "\(way) is at least 44 points tall: \(height)")
        }
        keep("The first run at the default text size", app.screenshot())
    }

    @MainActor
    func testTheWaysToStartAreTallEnoughToTapAtTheSmallestSize() throws {
        let app = try launch(at: .extraSmall)
        for way in ways {
            let height = button(way, in: app).frame.height
            XCTAssertGreaterThanOrEqual(height, LargeButton.tapTarget, "\(way) is at least 44 points tall at the smallest size: \(height)")
        }
    }

    @MainActor
    func testTheWaysToStartAreTallEnoughToTapAndGrowAtTheLargestSize() throws {
        let app = try launch(at: .accessibilityExtraExtraExtraLarge)
        for way in ways {
            let height = button(way, in: app).frame.height
            XCTAssertGreaterThanOrEqual(height, LargeButton.tapTarget, "\(way) is at least 44 points tall at the largest size: \(height)")
            XCTAssertGreaterThan(
                height, LargeButton.height.upperBound, "\(way) grows with the text at the largest size: \(height)")
        }
        keep("The first run at the largest text size", app.screenshot())
    }

    // MARK: Launching

    /// An empty store, so that the first run shows, in English at the given text size.
    @MainActor
    private func launch(at size: UIContentSizeCategory) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-UIPreferredContentSizeCategoryName", size.rawValue,
        ]
        app.launch()
        return app
    }

    @MainActor
    private func button(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 30), "The first run offers \(identifier)")
        return button
    }

    private func keep(_ name: String, _ screenshot: XCUIScreenshot) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
