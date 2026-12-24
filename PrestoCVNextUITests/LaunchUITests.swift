import XCTest

/// The app's first launch in dark mode, in landscape and in German.
final class LaunchUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: One launch in dark mode, one in landscape (#416) and one in German
    // The other languages are checked in process, by ShellViewTests.languages and BarTitleTests.

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    /// Launches on an empty store in a language of the phone and waits for the first run's welcome, as the catalog of
    /// that language writes it.
    @MainActor
    private func launchFirstRun(
        language: String = "en", locale: String = "en_US", welcome: String = "Welcome to PrestoCV"
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-PrestoCVNextEmptyStorage",
        ]
        app.launch()
        let title = app.descendants(matching: .any).matching(identifier: "firstRun.title").firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30), "The first run should show its welcome")
        XCTAssertEqual(title.label, welcome)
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

    /// The phone's language reaches the texts of the app: no in-process test can see it.
    @MainActor
    func testLaunchesInGerman() {
        let app = launchFirstRun(language: "de", locale: "de_DE", welcome: "Willkommen bei PrestoCV")
        XCTAssertTrue(app.buttons["start.import"].label.contains("Lebenslauf einfügen oder importieren"))
    }
}
