import XCTest

/// The app's first launch in dark mode and in landscape.
final class LaunchUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: One launch in dark mode and one in landscape (#416)
    // The app in another language is GermanTitlesUITests and, in process, ShellViewTests.languages.

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    /// Launches on an empty store and waits for the first run's welcome, as the English catalog writes it.
    @MainActor
    private func launchFirstRun() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage"]
        app.launch()
        let title = app.descendants(matching: .any).matching(identifier: "firstRun.title").firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30), "The first run should show its welcome")
        XCTAssertEqual(title.label, "Welcome to PrestoCV")
        return app
    }

    /// The tests that run next get back the appearance the device had, also when this one stops on a failure.
    @MainActor
    func testLaunchesInDarkMode() throws {
        let before = XCUIDevice.shared.appearance
        addTeardownBlock { await MainActor.run { XCUIDevice.shared.appearance = before } }
        XCUIDevice.shared.appearance = .dark
        _ = launchFirstRun()
    }

    /// The first launch only finds out whether this screen has a landscape: the launch under test starts with the device
    /// already on its side. Skipped only where no app turns, as on the outer screen of the iPhone Duo.
    @MainActor
    func testLaunchesInLandscape() throws {
        let upright = launchFirstRun()
        guard try upright.turnsToLandscape() else {
            XCTFail("The first run should turn to landscape")
            return
        }
        upright.terminate()
        let app = launchFirstRun()
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, window.height, "The first run should start in landscape")
        XCTAssertTrue(app.buttons["start.blank"].exists, "The first run should offer its ways to start in landscape")
    }
}
