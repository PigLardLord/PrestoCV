import UIKit
import XCTest

/// The screenshots of the App Store listing of the new app: six screens in each language of the app, Spain and
/// Portugal apart from Latin America and Brazil, with the made-up people of `ScreenshotLanguage`, attached to the test
/// results at the full resolution of the simulator. The screens are, in their order: the list of CVs (on an iPad, with
/// the complete CV open beside it), the editor of a complete CV, the import of a pasted CV, the ways to start a CV,
/// the export sheet and the system's share sheet.
///
/// It is in no test plan that CI runs: `Tools/Release/store-screenshots.sh` runs it through the `StoreScreenshots`
/// test plan, on a simulator erased for each language and with a fixed status bar, and hands it the app's texts. Each
/// attachment is named after the language and the screen, as in `de-03` or `es-ES-03`. Nothing waits for a fixed time:
/// each screen is taken once the element it shows has come to rest, and the export sheet once its page's text is on
/// the screen.
final class StoreScreenshotsUITests: RuntimeIssueFailingTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Ends a test that hangs. Xcode enforces it only because the StoreScreenshots plan turns test timeouts on,
        // and rounds it up to a whole minute. The waits of a passing run add up to under 800 seconds at the very most
        // (each one can take its whole timeout and pass), and the two launches of the app to some more: a slow
        // language passes.
        executionTimeAllowance = 1800
    }

    @MainActor func testEnglish() throws { try captureTheScreens(of: .english) }
    @MainActor func testGerman() throws { try captureTheScreens(of: .german) }
    @MainActor func testItalian() throws { try captureTheScreens(of: .italian) }
    @MainActor func testSpanish() throws { try captureTheScreens(of: .spanish) }
    @MainActor func testSpanishOfSpain() throws { try captureTheScreens(of: .spanishOfSpain) }
    @MainActor func testFrench() throws { try captureTheScreens(of: .french) }
    @MainActor func testPortuguese() throws { try captureTheScreens(of: .portuguese) }
    @MainActor func testPortugueseOfPortugal() throws { try captureTheScreens(of: .portugueseOfPortugal) }

    @MainActor
    private func captureTheScreens(of language: ScreenshotLanguage) throws {
        let texts = try AppStrings()
        XCUIDevice.shared.orientation = .portrait
        let cvs = language.listCVs(now: .now)
        try captureTheListTheWaysToStartAndTheImport(of: language, with: cvs, texts: texts)
        try captureTheEditorAndTheExport(of: language, with: cvs, texts: texts)
    }

    // MARK: Screens

    /// 1. The list: the complete CV and three copies adapted to other jobs, all on the device; on an iPad, with the
    /// complete CV open beside the list; then 4. the ways to start a CV, from "+"; then 3. the import, with a CV pasted
    /// in and Import ready.
    @MainActor
    private func captureTheListTheWaysToStartAndTheImport(
        of language: ScreenshotLanguage, with cvs: [SeedCV], texts: AppStrings
    ) throws {
        let app = try launch(language, with: cvs, clipboard: language.pastedCV)
        defer { app.terminate() }

        let rows = app.descendants(matching: .any).matching(identifier: "shell.row")
        let oldest = try XCTUnwrap(cvs.last, "The list has CVs")
        let last = rows.matching(beginning("label", with: oldest.title)).firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 30), "The list shows \(oldest.title)")
        XCTAssertEqual(rows.count, cvs.count, "One row for each CV, and no other")
        for (row, cv) in zip(rows.allElementsBoundByIndex, cvs) {
            XCTAssertTrue(row.label.startsWithText(cv.title), "The row in this place is \(cv.title): \(row.label)")
        }
        let complete = cvs[0]
        // The row's last line is its look and when it was saved: without the two, what is left is the word for saved
        let saved = try texts.format("list.row.lookSaved %@ %@", with: ["", ""])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let first = rows.element(boundBy: 0)
        for part in [complete.personal.fullName, complete.personal.professionalTitle, saved] {
            XCTAssertTrue(first.label.mentions(part), "The row of the complete CV says \(part): \(first.label)")
        }
        // An iPad shows the open CV beside the list: with none open, half of the screenshot would only say that no CV
        // is open. The complete CV opens there, and the list stays in view beside it
        if app.windows.firstMatch.horizontalSizeClass == .regular {
            first.tap()
            let card = app.editorCard
            XCTAssertTrue(card.waitForExistence(timeout: 30), "The editor of \(complete.title) opens beside the list")
            waitUntilStill(card)
            XCTAssertTrue(last.isHittable, "The list stays in view beside the editor")
        }
        let nothingOpen = app.descendants(matching: .any)["shell.detail.empty"]
        XCTAssertFalse(nothingOpen.exists, "No pane of the screenshot says that no CV is open")
        attachScreenshot(1, of: language, showing: last)

        let add = app.buttons["shell.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 30), "The list offers a new CV")
        add.tap()
        let examples = app.buttons["start.examples"]
        let issue = app.descendants(matching: .any).matching(identifier: "start.examples.issue").firstMatch
        XCTAssertTrue(
            examples.waitForExistence(timeout: 30),
            "The ways to start offer the examples; \(issue.exists ? issue.label : "nothing says why they do not")"
        )
        let coach = app.buttons["start.coach"]
        let ways = ["start.coach": coach, "start.import": app.buttons["start.import"], "start.examples": examples,
                    "start.blank": app.buttons["start.blank"]]
        for (key, way) in ways.sorted(by: { $0.key < $1.key }) {
            let text = try texts.text(key)
            XCTAssertTrue(way.exists, "The ways to start offer \(key)")
            XCTAssertTrue(way.label.mentions(text), "\(key) says \"\(text)\": \(way.label)")
        }
        waitUntilStill(coach)
        XCTAssertTrue(coach.canBeTapped(in: app), "The first way, the questions, is in view")
        attachScreenshot(4, of: language, showing: coach)

        app.buttons["start.import"].tap()
        let box = app.textViews["import.text"]
        XCTAssertTrue(box.waitForExistence(timeout: 30), "The import opens")
        let boxTitle = try texts.text("import.text.title")
        XCTAssertTrue(box.label.isSameText(as: boxTitle), "The box is \"\(boxTitle)\": \(box.label)")
        // The app put the CV on the clipboard itself at launch, as its own copy: a text the test put there would be
        // another app's, and the system would show a notice of that paste over the screenshot
        let paste = app.buttons["import.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 30), "The import offers the system's paste button")
        paste.tap()
        let firstLine = String(language.pastedCV.prefix { $0 != "\n" })
        let pasted = expectation(for: beginning("value", with: firstLine), evaluatedWith: box)
        XCTAssertEqual(XCTWaiter().wait(for: [pasted], timeout: 30), .completed, "The CV is pasted in the box")
        let importButton = app.buttons["import.button"]
        XCTAssertTrue(wait(until: importButton, isEnabled: true, timeout: 30), "Import is on once the CV is pasted")
        let importText = try texts.text("import.button")
        XCTAssertTrue(
            importButton.label.isSameText(as: importText), "Import says \"\(importText)\": \(importButton.label)"
        )
        XCTAssertTrue(box.canBeTapped(in: app), "The box with the pasted CV is in view")
        attachScreenshot(3, of: language, showing: box)
    }

    /// 2. The editor of the complete CV; then 5. its export sheet, with the PDF ready; then 6. the system's share sheet
    /// with the PDF, as a person sees it: not the stand-in of the share tests.
    @MainActor
    private func captureTheEditorAndTheExport(
        of language: ScreenshotLanguage, with cvs: [SeedCV], texts: AppStrings
    ) throws {
        let app = try launch(language, with: cvs, clipboard: nil)
        defer { app.terminate() }

        let complete = cvs[0]
        let row = app.descendants(matching: .any).matching(identifier: "shell.row")
            .matching(beginning("label", with: complete.title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows \(complete.title)")
        row.tap()
        let card = app.editorCard
        XCTAssertTrue(card.waitForExistence(timeout: 30), "The editor of \(complete.title) opens")
        // The card of the person stands at the top of the form (#696): it names the person of the CV
        let name = complete.personal.fullName
        XCTAssertTrue(card.label.mentions(name), "The editor holds \(complete.title): \(card.label)")
        attachScreenshot(2, of: language, showing: card)

        let export = app.buttons["editor.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 30), "The editor offers the export")
        export.tap()
        let pages = app.staticTexts["export.pages"]
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The export sheet counts the PDF's pages")
        let share = app.buttons["export.share"]
        XCTAssertTrue(wait(until: share, isEnabled: true, timeout: 120), "The PDF is ready to share")
        let shareText = try texts.text("export.share")
        XCTAssertTrue(share.label.isSameText(as: shareText), "Share says \"\(shareText)\": \(share.label)")
        // The preview opens the PDF a moment after the PDF is ready, and shows its corner button once it has laid the
        // pages out. PDFKit draws them a moment later and says nothing when it has, so the screenshot waits for the
        // page's text on the screen itself: before that, it would show an empty page
        let corner = app.buttons["export.preview.open"]
        XCTAssertTrue(corner.waitForExistence(timeout: 60), "The preview lays the PDF's pages out")
        let barBottom = app.buttons["export.close"].frame.maxY
        let text = ExportPreviewPage.textArea(corner: corner.frame, pageCount: pages.frame, barBottom: barBottom)
        XCTAssertTrue(waitUntilDrawn(text, of: app, timeout: 60), "The preview draws the PDF's first page")
        // The made-up person gives every detail the export asks for, the phone number too: the sheet asks for nothing
        let asking = NSPredicate(format: "identifier BEGINSWITH %@", "export.missing.")
        let asks = app.descendants(matching: .any).matching(asking)
        XCTAssertEqual(asks.count, 0, "The sheet asks for nothing: \(asks.allElementsBoundByIndex.map(\.identifier))")
        attachScreenshot(5, of: language, showing: pages)

        share.tap()
        let shareSheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 30), "Share opens the system's share sheet")
        // The sheet opens with a blank page and the file's name in gray, and shows the PDF's first page and its name a
        // moment later: before that, the screenshot would show a sheet that is still loading
        waitUntilStill(shareSheet)
        let header = ShareSheetHeader(of: shareSheet.frame)
        XCTAssertTrue(
            waitUntilFilled(header, of: app, timeout: 60), "The share sheet shows the PDF: \(shareSheet.frame)")
        attachScreenshot(6, of: language, showing: shareSheet)
    }

    // MARK: Launching

    /// Starts the app in the language, on a store of its own holding `cvs`, as the App Store build runs it: with the
    /// distribution of a store build, and with the system's share sheet. With `clipboard`, the app puts that text on
    /// the clipboard as its own copy once it shows.
    @MainActor
    private func launch(
        _ language: ScreenshotLanguage, with cvs: [SeedCV], clipboard: String?
    ) throws -> XCUIApplication {
        let seed = try LaunchSeed.arguments(cvs)
        let copied = clipboard.map { ["-PrestoCVNextPasteboard", Data($0.utf8).base64EncodedString()] } ?? []
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(\(language.phoneLanguage))", "-AppleLocale", language.region,
            "-PrestoCVNextDistribution", "production", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ] + seed + copied
        app.launch()
        return app
    }

    // MARK: Elements and waiting

    /// The input of a field of the form: a text field, or a text view when the field takes several lines.
    private func input(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let kinds = NSPredicate(
            format: "elementType == %lu OR elementType == %lu",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)
        return app.descendants(matching: .any).matching(identifier: identifier).matching(kinds).firstMatch
    }

    /// Matches an element whose `attribute` ("label", "value") begins with `text`, in either of its Unicode forms: the
    /// texts of the app may reach the test with their accents decomposed ("n" and a combining tilde for "ñ"), and a
    /// plain comparison tells the two forms apart.
    private func beginning(_ attribute: String, with text: String) -> NSPredicate {
        NSPredicate(
            format: "\(attribute) BEGINSWITH %@ OR \(attribute) BEGINSWITH %@",
            text.precomposedStringWithCanonicalMapping, text.decomposedStringWithCanonicalMapping)
    }

    @MainActor
    private func wait(until element: XCUIElement, isEnabled: Bool, timeout: TimeInterval) -> Bool {
        let condition = expectation(
            for: NSPredicate(format: "isEnabled == %@", NSNumber(value: isEnabled)), evaluatedWith: element)
        return XCTWaiter().wait(for: [condition], timeout: timeout) == .completed
    }

    /// Waits until the element has stopped moving: it is there, and its frame is the same on two reads a tenth of a
    /// second apart. A sheet slides up and a pushed screen slides in: a screenshot taken before the end shows them
    /// half way.
    @MainActor
    private func waitUntilStill(_ element: XCUIElement, timeout: TimeInterval = 30) {
        var last = CGRect.null
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            let frame = element.exists ? element.frame : .null
            if !frame.isEmpty, frame == last { return }
            last = frame
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "A tenth of a second")], timeout: 0.1)
        } while Date.now < deadline
        XCTFail("\(element) comes to rest within \(Int(timeout)) seconds")
    }

    /// Waits until the page inside `points` is drawn: two captures of it half a second apart hold the ink of its text
    /// in each quarter from its top to its bottom, and are the same (`ScreenPart.isDrawnPage`). Says whether it was
    /// within `timeout` seconds.
    @MainActor
    private func waitUntilDrawn(_ points: CGRect, of app: XCUIApplication, timeout: TimeInterval) -> Bool {
        var last = ScreenPart.onScreen(points, of: app)
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Half a second")], timeout: 0.5)
            let now = ScreenPart.onScreen(points, of: app)
            if let before = last, let now, ScreenPart.isDrawnPage(before, then: now) { return true }
            last = now
        } while Date.now < deadline
        return false
    }

    /// Waits until the share sheet's header shows the file: two captures of it half a second apart hold the dark ink of
    /// the file's page and of its name, and are the same (`ShareSheetHeader.isFilled`). Says whether it was within
    /// `timeout` seconds.
    @MainActor
    private func waitUntilFilled(_ header: ShareSheetHeader, of app: XCUIApplication, timeout: TimeInterval) -> Bool {
        var last = header.onScreen(of: app)
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Half a second")], timeout: 0.5)
            let now = header.onScreen(of: app)
            if ShareSheetHeader.isFilled(last, then: now) { return true }
            last = now
        } while Date.now < deadline
        return false
    }

    /// Attaches the whole screen, named after the language and the screen, once the element it shows has come to rest.
    @MainActor
    private func attachScreenshot(_ screen: Int, of language: ScreenshotLanguage, showing element: XCUIElement) {
        waitUntilStill(element)
        let attachment = XCTAttachment(
            uniformTypeIdentifier: "public.png",
            name: String(format: "%@-%02d", language.code, screen),
            payload: XCUIScreen.main.screenshot().pngRepresentation,
            userInfo: nil
        )
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension String {
    /// Whether `part` is in the text, in either of its Unicode forms (see `beginning(_:with:)`).
    func mentions(_ part: String) -> Bool {
        precomposedStringWithCanonicalMapping.contains(part.precomposedStringWithCanonicalMapping)
    }

    /// Whether the text begins with `start`, whichever of its Unicode forms each is in.
    func startsWithText(_ start: String) -> Bool {
        precomposedStringWithCanonicalMapping.hasPrefix(start.precomposedStringWithCanonicalMapping)
    }

    /// Whether the two texts are the same, whichever of its Unicode forms each is in.
    func isSameText(as other: String) -> Bool {
        precomposedStringWithCanonicalMapping == other.precomposedStringWithCanonicalMapping
    }
}
