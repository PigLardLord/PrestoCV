import UIKit
import XCTest

/// The screen walk: the app's screens one after the other, each shot in light and in dark, on an iPhone and an iPad, at
/// the usual text size and at an accessibility size, so that a change of the look can be compared screen by screen with
/// a walk of the commit before it (docs/ci.md, "The screen walk").
///
/// Each stop asks a watcher on the Mac to shoot the simulator with `simctl`, in light and then in dark: XCUITest's own
/// captures stay light. The test and the watcher meet in a folder that `Tools/ScreenWalk/walk.sh` makes and hands over
/// in the environment (`SCREEN_WALK_DIR`), with a folder for each device in it. At a stop the test deletes the stop's
/// `done-` file left by an earlier walk, adds the stop to `stops-<device>.txt`, writes `ready-<stop>-<device>` holding
/// the simulator's identifier, and waits for `done-<stop>-<device>`. Without an answer within `watcherWait` it attaches
/// XCUITest's capture, records a failure and goes on. `SCREEN_WALK_TEXT_SIZE` is `usual` or `large`; at the large size
/// every stop's name ends in `-ax`.
///
/// It runs only through `Tools/ScreenWalk/walk.sh`, which runs the `ScreenWalk` test plan: the `PrestoCV` plan skips
/// it, and a run without the folder skips every test. Every person, employer, school and address is invented, those of
/// the fixtures (`ScreenshotLanguage`, `XCUIApplication.storedCV`) and of the CVs below.
final class ScreenWalkUITests: RuntimeIssueFailingTestCase {

    // MARK: The walk's settings

    /// The variable that names the folder shared with the watcher. The runner passes it as
    /// `TEST_RUNNER_SCREEN_WALK_DIR`, and xcodebuild hands it to the test without its prefix.
    private static let folderVariable = "SCREEN_WALK_DIR"

    /// The variable that names the text size, `usual` or `large`
    private static let textSizeVariable = "SCREEN_WALK_TEXT_SIZE"

    /// The large text size: the smallest accessibility size, where a row puts its parts one under the other and a sheet
    /// opens at its full height
    private static let largeTextSize = "UICTContentSizeCategoryAccessibilityM"

    /// How long a stop waits for the watcher's answer: a shot in light and one in dark take a few seconds, and a stop
    /// that waits longer has lost its watcher
    private static let watcherWait: TimeInterval = 90

    /// How often a stop looks for the watcher's answer
    private static let answerPoll: TimeInterval = 0.25

    /// What the runner hands the walk in the environment.
    private struct Settings {
        /// The folder of this device, in the folder the runner made
        let folder: URL
        /// "iphone" or "ipad", from the simulator the test runs on
        let device: String
        /// What the name of every stop ends with: "-ax" at the large text size
        let suffix: String
        /// The text size the app is launched at; nil is the system's default
        let textSize: String?

        /// Reads the settings from `environment`. Without the folder the walk was not started by its runner, and every
        /// test skips rather than wait at each stop for a watcher that is not there.
        static func read(_ environment: [String: String]) throws -> Settings {
            guard let path = environment[folderVariable], !path.isEmpty else {
                throw XCTSkip(
                    "The screen walk runs only through Tools/ScreenWalk/walk.sh, which hands it a folder in "
                        + "\(folderVariable): see docs/ci.md, section \"The screen walk\"")
            }
            let model = environment["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
            let device = model.hasPrefix("iPad") ? "ipad" : "iphone"
            let folder = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent(device, isDirectory: true)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
                throw SettingsError(
                    errorDescription: "\(folder.path) is not a folder: Tools/ScreenWalk/walk.sh makes it")
            }
            switch environment[textSizeVariable] ?? "usual" {
            case "usual":
                return Settings(folder: folder, device: device, suffix: "", textSize: nil)
            case "large":
                return Settings(folder: folder, device: device, suffix: "-ax", textSize: largeTextSize)
            case let size:
                throw SettingsError(errorDescription: "\(textSizeVariable) is \(size), not usual or large")
            }
        }
    }

    /// Why the walk's settings cannot be read
    private struct SettingsError: LocalizedError {
        let errorDescription: String?
    }

    /// The settings of this run, read once
    private static let settings = Result { try Settings.read(ProcessInfo.processInfo.environment) }

    /// The settings, once read: nil only where setUp has skipped or failed the test
    private static var walk: Settings? {
        guard case .success(let settings) = settings else { return nil }
        return settings
    }

    private var isPad: Bool { Self.walk?.device == "ipad" }

    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = true
        // Ends a test that hangs: the ScreenWalk plan turns test timeouts on
        executionTimeAllowance = 1800
        _ = try Self.settings.get()
    }

    // MARK: 1. First run, the ways to start, the import

    @MainActor
    func test01FirstRunTheWaysToStartAndTheImport() throws {
        let pasted = ScreenshotLanguage.english.pastedCV
        let app = try launch(extra: ["-PrestoCVNextHoldImport", "-PrestoCVNextPasteboard", base64(pasted)])
        guard need(app.element("firstRun.title"), "The first run"),
              need(app.buttons["start.examples"], "The examples")
        else { return }
        shot("01a-firstrun")

        app.buttons["start.examples"].tap()
        if need(app.buttons.matching(identifier: "examples.row").firstMatch, "The examples sheet") {
            shot("01b-examples-sheet")
            app.buttons["examples.cancel"].tap()
            _ = app.buttons["examples.cancel"].waitForNonExistence(timeout: 30)
        }

        // The import, whose read is held so that its layer stays
        app.buttons["start.import"].tap()
        guard need(app.importBox, "The import") else { return }
        _ = app.importPaste.waitForExistence(timeout: 15)
        shot("06a-import-empty")
        app.pasteInImport(pasted)
        shot("06b-import-pasted")
        app.importButton.tap()
        let cancel = app.buttons["import.cancel"]
        if need(cancel, "The layer of the read") {
            shot("06c-import-reading")
            cancel.tap()
            _ = cancel.waitForNonExistence(timeout: 30)
        }

        // A blank CV: from the first run on an iPhone (Back leaves the import), from the empty list on an iPad
        if !isPad, app.backButton.waitForExistence(timeout: 10) {
            app.backButton.tap()
        }
        let blank = app.buttons.matching(identifier: "start.blank").firstMatch
        guard need(blank, "Start from a blank CV") else { return }
        blank.tap()
        guard need(app.editorCard, "The blank CV's editor") else { return }
        shot("01d-blank-editor")
        app.buttons["editor.export"].tap()
        let close = app.buttons["export.close"]
        if need(close, "The export sheet of the blank CV") {
            _ = app.element("export.missing.blocker.name").waitForExistence(timeout: 30)
            shot("05k-export-blank-blocker")
            close.tap()
        }
    }

    /// The first run when the examples cannot be read: a line in their place.
    @MainActor
    func test01bFirstRunWithoutExamples() throws {
        let app = try launch(extra: ["-PrestoCVNextNoSamples"])
        guard need(app.element("start.examples.issue"), "The line about the examples") else { return }
        shot("01e-firstrun-no-examples")
    }

    // MARK: 2. The list

    @MainActor
    func test02TheListItsActionsAndSettings() throws {
        let cvs = ScreenshotLanguage.english.listCVs(now: .now)
        let app = try launch(cvs)
        // The CV saved last, at the top: on a phone at the large text size its card fills the screen, and the list does
        // not build the rows below the fold until it moves to them
        guard need(app.listRow(titled: cvs[0].title), "The list") else { return }
        if isPad { _ = need(app.element("shell.detail.empty"), "The detail with no CV open") }
        shot("02a-list")

        // The row's menu first: on an iPad a swipe left does not close a row's open leading actions, and the long press
        // that follows only closes them
        let third = app.listRow(titled: cvs[2].title)
        revealRow(third, in: app)
        third.press(forDuration: 1.2)
        if need(app.buttons["Rename"], "The row's menu") {
            shot("02d-list-menu")
            app.buttons["Rename"].tap()
            let alert = app.alerts.firstMatch
            if need(alert, "The rename alert") {
                _ = app.keyboards.firstMatch.waitForExistence(timeout: 10)
                shot("02e-list-rename-alert")
                alert.buttons["Cancel"].tap()
                _ = alert.waitForNonExistence(timeout: 30)
            }
        }

        let second = app.listRow(titled: cvs[1].title)
        revealRow(second, in: app)
        second.swipeLeft()
        if need(app.buttons["Delete"], "The row's trailing swipe") {
            shot("02b-list-swipe-trailing")
            second.swipeRight()
            _ = app.buttons["Delete"].waitForNonExistence(timeout: 10)
        }
        second.swipeRight()
        if need(app.buttons["Duplicate"], "The row's leading swipe") {
            shot("02c-list-swipe-leading")
            second.swipeLeft()
            if !app.buttons["Duplicate"].waitForNonExistence(timeout: 5) {
                // A tap on the list's empty part, under the rows, closes the actions
                app.element("shell.sidebar.list").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
                _ = app.buttons["Duplicate"].waitForNonExistence(timeout: 10)
            }
        }
        pause(1)

        let last = app.listRow(titled: cvs[3].title)
        revealRow(last, in: app)
        last.swipeLeft()
        if need(app.buttons["Delete"], "Delete in the swipe") {
            app.buttons["Delete"].tap()
            let question = app.staticTexts["Delete “\(cvs[3].title)”?"]
            if need(question, "The delete question") {
                shot("02f-list-delete-question")
                app.cancelDialog(showing: question)
            }
        }
        if app.buttons["Delete"].exists { last.swipeRight() }

        // 1. The ways to start, from "+"
        app.buttons["shell.add"].tap()
        let sheet = app.element("start.sheet")
        if need(sheet, "The ways to start from +") {
            shot("01c-newcv-sheet")
            app.buttons["start.cancel"].tap()
            _ = sheet.waitForNonExistence(timeout: 30)
        }

        // 7. Settings, as the App Store build shows it
        app.buttons["settings.open"].tap()
        let done = app.buttons["settings.done"]
        if need(done, "Settings") {
            shot("07a-settings")
            if moved({ app.swipeUp(velocity: .slow) }) { shot("07b-settings-lower") }
            done.tap()
        }
    }

    /// Two CVs, then the one CV with its page, then a store that was used and holds no CV any more (#694).
    @MainActor
    func test02bTheEmptyList() throws {
        let identity = "3D5A1F20-6C4B-4E2A-8B19-7F0E6D5C4B3A"
        let older = "4E6B2031-7D5C-4F3B-9C2A-801F7E6D5C4B"
        let json = XCUIApplication.storedCV(identity: identity, title: "Site Foreman", person: "Dario Venn")
        let olderJSON = XCUIApplication.storedCV(
            identity: older, title: "Site Supervisor", person: "Dario Venn", updated: "2025-11-02T00:00:00Z"
        )
        let seed = try XCUIApplication.seed(["\(identity).cv.json": json, "\(older).cv.json": olderJSON])
        let app = try launch(extra: ["-PrestoCVNextSeed", seed])
        let row = app.listRow(titled: "Site Foreman")
        guard need(row, "The CV saved last") else { return }
        shot("02l-list-two-cvs")

        let other = app.listRow(titled: "Site Supervisor")
        other.swipeLeft()
        guard need(app.buttons["Delete"], "Delete in the swipe of the other CV") else { return }
        app.buttons["Delete"].tap()
        guard need(app.buttons["Delete CV"], "The delete question of the other CV") else { return }
        app.buttons["Delete CV"].tap()
        _ = other.waitForNonExistence(timeout: 30)
        if need(row, "The one CV") { shot("02k-list-one-cv") }

        row.swipeLeft()
        guard need(app.buttons["Delete"], "Delete in the swipe") else { return }
        app.buttons["Delete"].tap()
        guard need(app.buttons["Delete CV"], "The delete question") else { return }
        app.buttons["Delete CV"].tap()
        if need(app.element("shell.sidebar.empty"), "The empty list") { shot("02g-list-empty") }
    }

    /// Files of the store that are not CVs: a notice over the list.
    @MainActor
    func test02cTheUnreadableNotice() throws {
        let identity = "2B000000-0000-4000-8000-000000000002"
        let json = XCUIApplication.storedCV(identity: identity, title: "Site Manager", person: "Ines Calloway")
        let files = [
            "\(identity).cv.json": json,
            "4E000000-0000-4000-8000-000000000001.cv.json": "not a CV",
            "4E000000-0000-4000-8000-000000000002.cv.json": "not a CV",
        ]
        let app = try launch(extra: ["-PrestoCVNextSeed", try XCUIApplication.seed(files)])
        if need(app.element("list.notice"), "The notice of the files not opened") { shot("02i-list-unreadable-notice") }
    }

    /// An editor left with text the store refused: the list's notice, then the editor's notice.
    @MainActor
    func test02dTheKeptEditorAndTheFailedSave() throws {
        let foreman = (identity: "8D3A8E3A-3DAE-4E3D-9F77-3B5D4EAD9C03", title: "Site Foreman")
        let surveyor = (identity: "9E4B9F4B-4EBF-4F4E-8088-4C6E5FBEAD04", title: "Quantity Surveyor")
        var files: [String: String] = [:]
        for cv in [foreman, surveyor] {
            files["\(cv.identity).cv.json"] = XCUIApplication.storedCV(identity: cv.identity, title: cv.title)
        }
        let app = try launch(extra: [
            "-PrestoCVNextSeed", try XCUIApplication.seed(files),
            "-PrestoCVNextFailWrites", "1000000", "-PrestoCVNextAutosavePause", "60",
        ])
        app.openCV(titled: foreman.title)
        let summary = app.textInput("editor.field.summary")
        app.scrollForm(until: summary, named: "The summary")
        summary.append("I run building sites.")
        if isPad {
            app.listRow(titled: surveyor.title).tap()
        } else {
            app.backButton.tap()
        }
        let open = app.element("list.kept.open")
        guard need(open, "The list's notice of the kept editor") else { return }
        shot("02h-list-kept-notice")
        open.tap()
        if need(app.element("editor.notice"), "The editor's notice") {
            _ = app.staticTexts["editor.status"].waitForExistence(timeout: 30)
            shot("03q-editor-notice-failed")
        }
    }

    /// Two renames that fail (the fixture holds one until a second one comes, then fails both): the list's notices.
    @MainActor
    func test02eTheFailedRenames() throws {
        let manager = (identity: "2C000000-0000-4000-8000-000000000001", title: "Site Manager", new: "Works Planner")
        let estimator = (identity: "2C000000-0000-4000-8000-000000000002", title: "Cost Estimator", new: "Bid Manager")
        var files: [String: String] = [:]
        for cv in [manager, estimator] {
            files["\(cv.identity).cv.json"] = XCUIApplication.storedCV(
                identity: cv.identity, title: cv.title, person: "Ines Calloway")
        }
        let app = try launch(extra: [
            "-PrestoCVNextSeed", try XCUIApplication.seed(files), "-PrestoCVNextFailRenamesInPairs",
        ])
        for cv in [manager, estimator] {
            let row = app.listRow(titled: cv.title)
            guard need(row, "The row of \(cv.title)") else { return }
            row.press(forDuration: 1.2)
            guard need(app.buttons["Rename"], "The menu of \(cv.title)") else { return }
            app.buttons["Rename"].tap()
            let alert = app.alerts.firstMatch
            guard need(alert, "The rename alert") else { return }
            let field = alert.textFields.firstMatch
            if !app.keyboards.firstMatch.waitForExistence(timeout: 5) { field.tap() }
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + cv.new)
            alert.buttons["Rename"].tap()
            _ = alert.waitForNonExistence(timeout: 30)
        }
        let hide = app.buttons.matching(identifier: "list.rowFailure.hide").firstMatch
        if need(hide, "The notices of the failed renames") {
            shot("02j-list-rename-failed")
        }
    }

    // MARK: 3. The editor

    @MainActor
    func test03TheEditor() throws {
        let cvs = ScreenshotLanguage.english.listCVs(now: .now)
        let app = try launch(cvs)
        app.openCV(titled: cvs[0].title)
        _ = app.staticTexts["editor.status"].waitForExistence(timeout: 30)
        shot("03a-editor-top")

        // About a screen at a time, to the bottom, each page from an element's own frame
        for page in 1...16 {
            guard moved({ pageOn(app.openForm, in: app) }) else { break }
            shot(String(format: "03b-editor-scroll-%02d", page))
        }

        // The rows' edit mode, from the menu's Reorder, at the bottom and higher up
        app.moreActions.tap()
        let reorder = app.buttons.matching(NSPredicate(format: "label == %@", "Reorder")).firstMatch
        if need(reorder, "The menu's Reorder") {
            reorder.tap()
            let done = app.editModeDone
            if need(done, "Done of edit mode") {
                pause(1)
                shot("03c-editor-editrows-bottom")
                _ = moved({ pageUp(app.openForm) })
                _ = moved({ pageUp(app.openForm) })
                shot("03d-editor-editrows-higher")
                done.tap()
                pause(1)
            }
        }

        // The level of a skill
        let level = app.buttons.matching(identifier: "editor.field.skillLevel").firstMatch
        let chip = app.buttons.matching(identifier: "editor.chip.skill").firstMatch
        app.scrollForm(until: chip, named: "The first skill", forward: false)
        chip.tap()
        shootMenu(level, identifier: "editor.field.skillLevel", as: "03e-editor-skill-level-menu", in: app)
        app.closeChip()

        // A field with the keyboard and its Done bar, from a field brought to rest at a fixed height
        let summary = app.textInput("editor.field.summary")
        bringToRest(summary, named: "The summary", forward: false, in: app)
        summary.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.7)).tap()
        if need(app.keyboards.firstMatch, "The keyboard") {
            shot("03f-editor-keyboard")
        }
        let done = app.buttons["keyboard.done"]
        if done.exists, done.isHittable {
            done.tap()
            _ = done.waitUntilOutOfReach()
        }

        // A row's menu, on an iPhone where a job is a line that opens its page
        if !isPad {
            let job = app.buttons.matching(identifier: "editor.entry.experiences").firstMatch
            app.scrollForm(until: job, named: "The first job")
            job.press(forDuration: 1.2)
            let remove = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete ")).firstMatch
            if need(remove, "The menu of a job") {
                shot("03g-editor-row-menu")
                dismissMenu(in: app)
            }
        }

        // The page of the personal details, which the card at the top of the form opens (#696)
        let card = app.editorCard
        app.scrollForm(until: card, named: "The card", forward: false)
        card.tap()
        if need(app.detailsPage, "The page of the personal details") {
            shot("03h-editor-details")
        }
    }

    // MARK: 4. The pages of the entries

    @MainActor
    func test04TheEntryPages() throws {
        let cvs = ScreenshotLanguage.english.listCVs(now: .now)
        let app = try launch(cvs)
        app.openCV(titled: cvs[0].title)
        let proficiency = app.buttons.matching(identifier: "editor.field.languageProficiency").firstMatch
        guard !isPad else {
            // An iPad shows the entries in the form: the language's level menu is there, opened from a button brought
            // to rest at a fixed height, so that the menu opens at the same place in every walk
            bringToRest(proficiency, named: "The level of a language", in: app)
            shootMenu(proficiency, identifier: "editor.field.languageProficiency", as: "04g-entry-language-level-menu",
                      in: app)
            return
        }

        let job = app.buttons.matching(identifier: "editor.entry.experiences").firstMatch
        app.scrollForm(until: job, named: "The first job")
        job.tap()
        guard need(app.entryPage, "The job's page") else { return }
        shot("04a-entry-experience")
        if moved({ pageDown(app.openForm) }) { shot("04b-entry-experience-lower") }

        let month = app.buttons.matching(identifier: "editor.field.experiencePeriod.start").firstMatch
        app.scrollForm(until: month, named: "The start month", forward: false)
        month.tap()
        if need(app.buttons["No month"], "The month menu") {
            shot("04c-entry-month-menu")
            app.buttons["No month"].tap()
            _ = app.buttons["No month"].waitForNonExistence(timeout: 10)
        }

        let delete = app.buttons["editor.entry.delete"]
        app.scrollForm(until: delete, named: "Delete the job")
        delete.tap()
        let question = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete “")).firstMatch
        if need(question, "The question before the job goes") {
            shot("04d-entry-delete-question")
            app.cancelDialog(showing: question)
        }
        app.leaveEntryPage()

        let study = app.buttons.matching(identifier: "editor.entry.education").firstMatch
        app.scrollForm(until: study, named: "The study")
        study.tap()
        if need(app.entryPage, "The study's page") {
            shot("04e-entry-education")
            app.leaveEntryPage()
        }

        let language = app.buttons.matching(identifier: "editor.entry.languages").firstMatch
        app.scrollForm(until: language, named: "The first language")
        language.tap()
        if need(app.entryPage, "The language's page") {
            shot("04f-entry-language")
            shootMenu(proficiency, identifier: "editor.field.languageProficiency", as: "04g-entry-language-level-menu",
                      in: app)
            app.leaveEntryPage()
        }
    }

    // MARK: 5. The export

    @MainActor
    func test05TheExport() throws {
        let cvs = ScreenshotLanguage.english.listCVs(now: .now)
        let app = try launch(cvs)
        app.openCV(titled: cvs[0].title)
        guard openExport(in: app) else { return }
        shot("05a-export")
        // Down the sheet, each page from an element's own frame: on a wide screen, down the column beside the page
        let sheet = app.scrollViews.containing(.staticText, identifier: "export.headings").firstMatch
        for part in 1...4 {
            guard sheet.exists, moved({ pageOn(sheet, in: app) }) else { break }
            shot(String(format: "05b-export-lower-%02d", part))
        }

        // The look under the preview, in one card: the designs, the colours, the fonts (#699)
        let fonts = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "look.fonts.")).firstMatch
        reveal(fonts, in: app, scrolling: sheet)
        if need(fonts, "The fonts of the look") {
            shot("05c-export-look")
        }

        // All the designs, on a page of the sheet's own stack, and back (#699)
        let seeAll = app.buttons["look.seeAll"]
        reveal(seeAll, in: app, scrolling: sheet)
        if need(seeAll, "See all of the designs") {
            seeAll.tap()
            if need(app.buttons["look.all.design.modern"], "The page of all the designs") {
                pause(1)
                shot("05d-export-all-designs")
                // The page's own bar, by its title: the editor's bar under the sheet has a Back too
                app.navigationBars["All templates"].buttons["BackButton"].tap()
                _ = seeAll.waitForExistence(timeout: 10)
            }
        }

        // The language of the headings
        let change = app.buttons["export.headings.change"]
        reveal(change, in: app, scrolling: sheet)
        if need(change, "Change of the headings' language") {
            change.tap()
            pause(1.5)
            shot("05e-export-headings-menu")
            dismissMenu(in: app)
        }

        // The PDF on the whole screen
        let corner = app.buttons["export.preview.open"]
        reveal(corner, in: app, scrolling: sheet)
        if need(corner, "The corner button of the pages") {
            corner.tap()
            let fullDone = app.buttons["export.full.done"]
            if need(fullDone, "The PDF on the whole screen") {
                pause(2)
                shot("05f-export-full-pdf")
                fullDone.tap()
                _ = fullDone.waitForNonExistence(timeout: 30)
            }
        }

        // The system's share sheet
        app.buttons["export.share"].tap()
        if need(app.otherElements["ActivityListView"], "The system's share sheet") {
            pause(1)
            shot("05g-system-share-sheet")
        }
    }

    /// The lines under the PDF after a share that failed and one that went through, from the share sheet's stand-in.
    @MainActor
    func test05bTheShareLines() throws {
        let complete = ScreenshotLanguage.english.cv(saved: .now.addingTimeInterval(-86_400))
        let app = try launch([complete], extra: ["-PrestoCVNextShareStandIn"])
        app.openCV(titled: complete.title)
        guard openExport(in: app) else { return }
        let sheet = app.scrollViews.containing(.staticText, identifier: "export.headings").firstMatch

        answerShare("share.standIn.fail", in: app)
        let failed = app.element("export.share.failed")
        if need(failed, "The line of the failed share") {
            reveal(failed, in: app, scrolling: sheet)
            shot("05h-export-share-failed")
        }
        answerShare("share.standIn.save", in: app)
        let saved = app.element("export.confirmation")
        if need(saved, "The line of the saved PDF") {
            reveal(saved, in: app, scrolling: sheet)
            shot("05i-export-share-saved")
        }
    }

    /// A CV without e-mail address or phone: the export says what it lacks.
    @MainActor
    func test05cTheMissingDetails() throws {
        let identity = "7C2E5A10-3B4D-4E8F-9A60-1D2C3B4A5E6F"
        let personal = #"{"fullName":"Dario Venn","professionalTitle":"Foreman","location":"Leeds","#
            + #""summary":"Foreman with six years on building sites. I keep the crew moving and the site safe."}"#
        let jobs = #"[{"role":"Foreman","company":"Venn Build","location":"Leeds","#
            + #""description":"Run the night shift of a crew of 14.","start":{"year":2020},"current":true}]"#
        let json = XCUIApplication.storedCV(
            identity: identity, title: "Foreman – Venn Build", sections: ["personal": personal, "experiences": jobs])
        let app = try launch(extra: ["-PrestoCVNextSeed", try XCUIApplication.seed(["\(identity).cv.json": json])])
        app.openCV(titled: "Foreman – Venn Build")
        guard openExport(in: app, inkToTheBottom: false) else { return }
        let sheet = app.scrollViews.containing(.staticText, identifier: "export.headings").firstMatch
        let missing = app.element("export.missing.warning.phone")
        if need(missing, "The line of the missing phone") {
            reveal(missing, in: app, scrolling: sheet)
            shot("05j-export-missing-details")
        }
    }

    // MARK: 6. The import

    /// A pasted CV with things to check and lines that fit no field: the draft's notice and the review's sheet.
    @MainActor
    func test06TheImportAndItsReview() throws {
        let text = """
            Ines Calloway
            Analyst
            Leeds

            Experience
            Analyst, Example Engines, 2019 – 2024
            Wrote the reporting tools for the plant.

            Languages
            French, fluent

            Hobbies: chess, sailing
            """
        let app = try launch(extra: ["-PrestoCVNextPasteboard", base64(text)])
        guard need(app.buttons["start.import"], "The first run") else { return }
        app.buttons["start.import"].tap()
        guard need(app.importBox, "The import") else { return }
        app.pasteInImport(text)
        app.importButton.tap()
        guard need(app.element("import.review.notice"), "The draft's notice", timeout: 60) else { return }
        shot("06d-import-draft")
        app.buttons["import.review.notice.review"].tap()
        let done = app.buttons["import.review.done"]
        guard need(done, "The review's sheet") else { return }
        shot("06e-import-review-sheet")
        if moved({ app.swipeUp(velocity: .slow) }) { shot("06f-import-review-sheet-lower") }
        done.tap()
    }

    /// A text longer than a CV: the alert.
    @MainActor
    func test06bTheImportProblem() throws {
        let text = String(repeating: "Analyst at Example Engines\n", count: 4_000)
        let app = try launch(extra: ["-PrestoCVNextPasteboard", base64(text)])
        guard need(app.buttons["start.import"], "The first run") else { return }
        app.buttons["start.import"].tap()
        guard need(app.importBox, "The import") else { return }
        app.pasteInImport(text)
        app.importButton.tap()
        let alert = app.alerts.firstMatch
        if need(alert, "The import's alert") {
            shot("06g-import-alert-too-long")
            alert.buttons["OK"].tap()
        }
    }

    /// Where a camera scans: the first run offers the scan, and the import has its row under "Choose a PDF". The
    /// simulator has no camera, so both show only with the camera's stand-in (`-PrestoCVNextScanPages`), which no other
    /// step of the walk uses. With a text on the clipboard the import shows its three ways in at once.
    @MainActor
    func test06cTheScanChoiceAndTheScanRow() throws {
        let text = "Ines Calloway\nAnalyst\nLeeds"
        let app = try launch(extra: ["-PrestoCVNextScanPages", "europass", "-PrestoCVNextPasteboard", base64(text)])
        guard need(app.buttons["start.import"], "The first run"), need(app.buttons["start.scan"], "The scan choice")
        else { return }
        shot("01f-firstrun-scan")
        app.buttons["start.import"].tap()
        guard need(app.importBox, "The import"), need(app.buttons["import.scan.button"], "The scan row") else { return }
        _ = app.importPaste.waitForExistence(timeout: 15)
        shot("06i-import-scan-row")
        if moved({ app.swipeUp(velocity: .slow) }) { shot("06j-import-scan-row-lower") }
    }

    /// The import's row for LinkedIn's data archive, under the PDF's, and the steps it opens in a sheet. The picker's
    /// stand-in (`-PrestoCVNextArchive`) is launched as the app's own tests launch it; the walk never opens the picker.
    @MainActor
    func test06dTheLinkedInGuide() throws {
        let app = try launch(extra: ["-PrestoCVNextArchive", "linkedin"])
        guard need(app.buttons["start.import"], "The first run") else { return }
        app.buttons["start.import"].tap()
        guard need(app.importBox, "The import") else { return }
        let row = app.buttons["import.linkedin.button"]
        guard need(row, "The LinkedIn row") else { return }
        app.scrollImport(until: row, named: "Choose LinkedIn’s archive")
        guard row.canBeTapped(in: app) else { return }
        shot("06k-import-linkedin-row")
        row.tap()
        guard need(app.buttons["import.linkedin.cancel"], "The LinkedIn steps"),
              need(app.staticTexts["import.linkedin.step1"], "The first step") else { return }
        shot("06l-linkedin-guide")
        if moved({ app.swipeUp(velocity: .slow) }) { shot("06m-linkedin-guide-lower") }
        app.buttons["import.linkedin.cancel"].tap()
    }

    /// The sheet of Contact Support from a failed import: with an account in Mail, the switch off and on; then with no
    /// account in Mail, the address to copy and the share. The failure is a scan that read nothing, from the camera's
    /// stand-in (`-PrestoCVNextScanPages blank`): the walk has no PDF to paste.
    @MainActor
    func test06eTheImportSupportSheet() throws {
        guard let app = try openSupportSheet(mail: "standIn") else { return }
        let attach = app.switches["import.support.attach"]
        guard need(attach, "The attach switch") else { return }
        shot("06n-import-support")
        attach.switches.firstMatch.tap()
        _ = XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: attach)],
            timeout: 15)
        shot("06o-import-support-attach")
        app.buttons["import.support.cancel"].tap()

        guard let none = try openSupportSheet(mail: "none") else { return }
        guard need(none.element("import.support.noMail"), "The words for no account in Mail"),
              need(none.buttons["import.support.copyAddress"], "Copy the address") else { return }
        shot("06p-import-support-nomail")
        // At the largest text sizes the share row is below the screen, and the form has not made it yet.
        let share = none.buttons["import.support.share"]
        if !share.exists, moved({ none.swipeUp(velocity: .slow) }) { shot("06q-import-support-nomail-lower") }
        guard need(share, "Share the support file") else { return }
        none.buttons["import.support.cancel"].tap()
    }

    // MARK: 7. Settings

    /// Settings of a TestFlight install, its Diagnostics, the licences and the tip jar.
    @MainActor
    func test07SettingsDiagnosticsLicencesAndTips() throws {
        let identity = "5B1C9E44-7A2D-4F60-8E13-2D9A6C0B7F35"
        let json = XCUIApplication.storedCV(identity: identity, title: "Site Electrician", person: "Tomas Verlaine")
        let app = try launch(
            extra: [
                "-PrestoCVNextSeed", try XCUIApplication.seed(["\(identity).cv.json": json]), "-PrestoCVNextTraceRuns",
                "-PrestoCVNextTips", "offers",
            ],
            distribution: "sandbox")
        guard need(app.buttons["settings.open"], "The gear") else { return }
        app.buttons["settings.open"].tap()
        guard need(app.buttons["settings.done"], "Settings") else { return }

        let diagnostics = app.element("settings.diagnostics")
        for _ in 0..<3 where !diagnostics.canBeTapped(in: app) { app.swipeUp(velocity: .slow) }
        // Diagnostics is the form's last row: one more swipe brings the form to its end, so the stop does not depend on
        // where a slow swipe comes to rest (two walks of one commit stopped 25 px apart at the largest text, iPad).
        app.swipeUp(velocity: .slow)
        shot("07c-settings-testflight")
        if diagnostics.canBeTapped(in: app) {
            diagnostics.tap()
            let runs = app.descendants(matching: .any).matching(identifier: "diagnostics.run")
            if need(runs.firstMatch, "The runs of the diagnostics") {
                shot("07d-diagnostics")
                if runs.count > 1 {
                    runs.element(boundBy: 1).tap()
                    pause(1)
                    shot("07e-diagnostics-other-run")
                }
            }
            app.backButton.tap()
        }

        let licences = app.element("settings.licences")
        for _ in 0..<3 where !licences.canBeTapped(in: app) { app.swipeDown(velocity: .slow) }
        if need(licences, "Licences") {
            licences.tap()
            let row = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.licences.row.")).firstMatch
            if need(row, "The licences") {
                shot("07f-licences")
                row.tap()
                pause(1.5)
                shot("07g-licence-detail")
                app.backButton.tap()
            }
            app.backButton.tap()
        }

        let tips = app.element("settings.tips")
        bring(tips, under: app.buttons["settings.done"], missing: .above, in: app)
        if need(tips, "The tip jar's row") {
            // An iPad's sheet is short: at the largest text its lower edge cuts the row until the form moves a little
            let form = app.collectionViews.containing(.any, identifier: "settings.tips").firstMatch
            let cut = tips.frame.maxY - form.frame.maxY
            if cut > 0 {
                let middle = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -cut - 30)),
                             withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            pause(1)
            shot("07o-settings-tips-row")
            XCTAssertGreaterThanOrEqual(tips.frame.minY, app.buttons["settings.done"].frame.maxY,
                                        "The tip jar's row lies whole under the bar")
            XCTAssertLessThanOrEqual(tips.frame.maxY, form.frame.maxY, "The sheet's lower edge does not cut the row")
            tips.tap()
            if need(app.element("settings.tips.intro"), "The tips") {
                pause(1)
                shot("07h-tipjar")
                // At the largest text the page's opening fills an iPhone, and the form builds a row as it comes near
                let small = app.buttons["settings.tips.row.small"]
                bring(small, under: app.backButton, missing: .below, in: app)
                guard need(small, "The smallest tip") else { return }
                small.tap()
                pause(1.5)
                // The thanks stand above the rows, right under the opening
                let thanks = app.element("settings.tips.thanks")
                bring(thanks, under: app.backButton, missing: .above, in: app)
                if need(thanks, "The thanks") { shot("07i-tipjar-thanks") }
            }
        }
    }

    /// The tip jar when the store cannot be reached.
    @MainActor
    func test07bTheTipJarUnavailable() throws {
        let identity = "5B1C9E44-7A2D-4F60-8E13-2D9A6C0B7F35"
        let json = XCUIApplication.storedCV(identity: identity, title: "Site Electrician", person: "Tomas Verlaine")
        let app = try launch(extra: [
            "-PrestoCVNextSeed", try XCUIApplication.seed(["\(identity).cv.json": json]),
            "-PrestoCVNextTips", "unreachable",
        ])
        guard need(app.buttons["settings.open"], "The gear") else { return }
        app.buttons["settings.open"].tap()
        let tips = app.element("settings.tips")
        guard need(tips, "The tip jar's row") else { return }
        tips.tap()
        if need(app.buttons["settings.tips.retry"], "The notice of the store out of reach") {
            shot("07j-tipjar-unavailable")
        }
    }

    /// Contact support after a failed import, so that its record has something to clear: with no account in Mail (the
    /// address to copy, the file to share), then with one.
    @MainActor
    func test07cTheSupportPage() throws {
        let identity = "5B1C9E44-7A2D-4F60-8E13-2D9A6C0B7F35"
        let json = XCUIApplication.storedCV(identity: identity, title: "Site Electrician", person: "Tomas Verlaine")
        let text = String(repeating: "Analyst at Example Engines\n", count: 4_000)
        for mail in ["none", "standIn"] {
            let app = try launch(extra: [
                "-PrestoCVNextSeed", try XCUIApplication.seed(["\(identity).cv.json": json]),
                "-PrestoCVNextPasteboard", base64(text), "-PrestoCVNextMail", mail, "-PrestoCVNextShareStandIn",
            ])
            guard need(app.buttons["shell.add"], "The list's Add") else { continue }
            app.buttons["shell.add"].tap()
            guard need(app.buttons["start.import"], "The ways to start") else { continue }
            app.buttons["start.import"].tap()
            guard need(app.importBox, "The import") else { continue }
            app.pasteInImport(text)
            app.importButton.tap()
            let alert = app.alerts.firstMatch
            guard need(alert, "The import's alert") else { continue }
            alert.buttons.firstMatch.tap()
            if app.isCompactWidth { app.backButton.tap() }

            guard need(app.buttons["settings.open"], "The gear") else { continue }
            app.buttons["settings.open"].tap()
            let contact = app.buttons["settings.contactSupport"]
            guard need(contact, "Contact support's row") else { continue }
            for _ in 0..<3 where !contact.canBeTapped(in: app) { app.swipeUp(velocity: .slow) }
            contact.tap()
            guard need(app.element("support.explain"), "Contact support") else { continue }
            if mail == "standIn" {
                shot("07n-support-mail")
                continue
            }
            shot("07k-support-no-mail")
            let copy = app.buttons["support.copyAddress"]
            if copy.exists, copy.canBeTapped(in: app) {
                copy.tap()
                pause(1)
                shot("07l-support-copied")
            }
            if moved({ app.swipeUp(velocity: .slow) }) { shot("07m-support-lower") }
        }
    }

    // MARK: 8. Errors and the rest

    /// A launch that cannot assemble the app: a folder of the fixture outside the temporary folder.
    @MainActor
    func test08TheLaunchThatFails() throws {
        let app = try launch(folder: "../outside")
        if need(app.element("root.failed.launchFixturesRejected"), "The error screen") { shot("08a-launch-failed") }
    }

    /// The released app's CV imported with changes: the report's sheet, its question, and the list's mark.
    @MainActor
    func test08bTheLegacyReport() throws {
        let identity = "5A000000-0000-4000-8000-000000000001"
        let backend = #"{"id":"\#(identity)","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-02T00:00:00Z","#
            + #""name":"Backend","personalInfo":{"name":"Ines Calloway","email":"not an address"},"#
            + #""look":{"palette":"ocean"}}"#
        let files = try JSONEncoder().encode(["cv_\(identity).json": backend]).base64EncodedString()
        let app = try launch(extra: ["-PrestoCVNextLegacySeed", files], folder: "walk-legacy-" + UUID().uuidString)
        guard need(app.element("legacyImport.row"), "The report's sheet") else { return }
        shot("08b-legacy-report")
        let remove = app.buttons["legacyImport.remove"]
        remove.tap()
        let question = app.staticTexts["Remove the old copies?"]
        if need(question, "The question before the removal") {
            shot("08c-legacy-remove-question")
            app.cancelDialog(showing: question)
        }
        app.buttons["legacyImport.notNow"].tap()
        let marked = app.descendants(matching: .any).matching(identifier: "shell.row")
            .matching(NSPredicate(format: "label CONTAINS %@", "Some details left out")).firstMatch
        if need(marked, "The list's mark") { shot("08d-list-incomplete-mark") }
    }

    /// A damaged file of the released app: the list's notice.
    @MainActor
    func test08cTheLegacyNotice() throws {
        let identity = "5A000000-0000-4000-8000-000000000002"
        let files = try JSONEncoder().encode(["cv_\(identity).json": "not a CV"]).base64EncodedString()
        let app = try launch(extra: ["-PrestoCVNextLegacySeed", files], folder: "walk-damaged-" + UUID().uuidString)
        if need(app.element("legacyImport.notice"), "The notice of the CVs not imported") {
            shot("08e-legacy-not-imported-notice")
        }
    }

    /// A PDF opened from another app: its draft; then the conflict notice of a stored CV, and the question when the PDF
    /// comes again while that text cannot be stored.
    @MainActor
    func test08dTheConflictAndTheOpenedPDF() throws {
        let identity = "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01"
        let json = XCUIApplication.storedCV(identity: identity, title: "Backend Engineer", person: "Mara Ellison")
        let app = try launch(extra: [
            "-PrestoCVNextSeed", try XCUIApplication.seed(["\(identity).cv.json": json]),
            "-PrestoCVNextOtherWindow", "conflict", "-PrestoCVNextOpenedFile", "linkedin",
        ])
        // The card at the top of the form reads the person's name first
        let name = app.editorCard
        guard need(name, "The draft of the opened PDF", timeout: 60) else { return }
        _ = XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label BEGINSWITH %@", "Emily Carter"), object: name)],
            timeout: 60)
        shot("06h-import-opened-pdf-draft")

        if !isPad {
            guard need(app.backButton, "Back") else { return }
            app.backButton.tap()
        }
        let row = app.listRow(titled: "Backend Engineer")
        guard need(row, "The stored CV") else { return }
        row.tap()
        _ = XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label BEGINSWITH %@", "Mara Ellison"), object: name)],
            timeout: 30)
        _ = app.staticTexts["editor.status"].waitUntil(reads: "Saved on this device")
        // Typed in the summary, a field of the form, so that the notice shows above it
        let summary = app.textInput("editor.field.summary")
        app.scrollForm(until: summary, named: "The summary")
        summary.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.9)).tap()
        summary.typeText("I build payment systems.")
        guard need(app.element("editor.notice"), "The conflict notice") else { return }
        let done = app.buttons["keyboard.done"]
        if done.exists, done.isHittable {
            done.tap()
            _ = done.waitUntilOutOfReach()
        }
        shot("03r-editor-notice-conflict")

        XCUIDevice.shared.press(.home)
        app.activate()
        let question = app.staticTexts["Import the PDF?"]
        if need(question, "The question about the PDF") {
            shot("03s-opened-file-question")
            let keep = app.buttons.matching(NSPredicate(format: "label == %@", "Keep editing")).firstMatch
            if keep.exists { keep.tap() }
        }
    }

    // MARK: Shots

    /// Asks the watcher to shoot the screen as it stands, once it is still, and waits for its answer. A `done-` file of
    /// the stop left by an earlier walk is deleted first: it would answer the stop at once, with no picture taken.
    @MainActor
    private func shot(_ stop: String) {
        guard let walk = Self.walk else {
            XCTFail("The walk's settings were not read, so \(stop) is not shot")
            return
        }
        settle()
        let name = stop + walk.suffix
        let manager = FileManager.default
        let done = walk.folder.appendingPathComponent("done-\(name)-\(walk.device)")
        let ready = walk.folder.appendingPathComponent("ready-\(name)-\(walk.device)")
        let stops = walk.folder.appendingPathComponent("stops-\(walk.device).txt")
        do {
            if manager.fileExists(atPath: done.path) { try manager.removeItem(at: done) }
            try append(name, to: stops)
            let udid = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] ?? ""
            try Data(udid.utf8).write(to: ready, options: .atomic)
        } catch {
            XCTFail("The stop \(name) could not be handed to the watcher: \(error)")
            return
        }
        let deadline = Date().addingTimeInterval(Self.watcherWait)
        while !manager.fileExists(atPath: done.path), Date() < deadline {
            pause(Self.answerPoll)
        }
        if manager.fileExists(atPath: done.path) { return }
        do {
            try manager.removeItem(at: ready)
        } catch {
            XCTFail("The ready file of \(name), which no watcher answered, could not be deleted: \(error)")
        }
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTFail(
            "The watcher did not shoot \(name) within \(Int(Self.watcherWait)) s; XCUITest's own capture is attached")
    }

    /// Adds `line` and a line break to the end of the file at `url`, which it makes when it is not there.
    private func append(_ line: String, to url: URL) throws {
        var text = Data()
        if FileManager.default.fileExists(atPath: url.path) { text = try Data(contentsOf: url) }
        text.append(Data((line + "\n").utf8))
        try text.write(to: url, options: .atomic)
    }

    /// Waits until two captures half a second apart are the same, for at most `seconds`: a blinking caret never is.
    @MainActor
    private func settle(within seconds: TimeInterval = 8) {
        var last = XCUIScreen.main.screenshot().pngRepresentation
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            pause(0.5)
            let now = XCUIScreen.main.screenshot().pngRepresentation
            if now == last { return }
            last = now
        }
    }

    /// Whether the middle of the screen changed after `action`, once it is still again. The whole screen would not do:
    /// a drag at the bottom of a form leaves the scroll indicator up for a second, so every drag there looked like a
    /// move (a walk shot the editor's last screen nine times). The screen before is taken still too, and the two are
    /// compared small and with a tolerance: the glass bar of the look sheet shimmers by a few levels between captures,
    /// and an exact compare shot its last screen twice. A real move changes far more: 6 % of the look sheet's middle,
    /// 30 % of the editor's.
    @MainActor
    private func moved(_ action: () -> Void) -> Bool {
        settle()
        let before = middleOfTheScreen()
        action()
        settle()
        let after = middleOfTheScreen()
        guard !before.isEmpty, before.count == after.count else { return before != after }
        var changed = 0
        for index in stride(from: 0, to: before.count, by: 4) {
            let red = abs(Int(before[index]) - Int(after[index]))
            let green = abs(Int(before[index + 1]) - Int(after[index + 1]))
            let blue = abs(Int(before[index + 2]) - Int(after[index + 2]))
            if max(red, green, blue) > 24 { changed += 1 }
        }
        return changed * 200 > before.count / 4
    }

    /// The pixels of the screen without the status and navigation bars at the top, the home indicator's band at the
    /// bottom and the scroll indicator at the right edge, drawn at 150 by 250 to average out a pixel or two of noise.
    @MainActor
    private func middleOfTheScreen() -> [UInt8] {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return [] }
        let part = CGRect(
            x: 0, y: image.height * 12 / 100, width: image.width * 94 / 100, height: image.height * 82 / 100)
        let width = 150, height = 250
        guard let crop = image.cropping(to: part),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return [] }
        context.interpolationQuality = .medium
        context.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let pixels = context.data else { return [] }
        return Array(UnsafeBufferPointer(start: pixels.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
    }

    @MainActor
    private func pause(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "A pause")], timeout: seconds)
    }

    // MARK: Launching

    /// Launches with the camera's stand-in, Mail's answer (`standIn` or `none`) and the share's stand-in, scans a page
    /// that reads nothing and opens the sheet of Contact Support from the alert; nil, with a failure, where a step
    /// does not show.
    @MainActor
    private func openSupportSheet(mail: String) throws -> XCUIApplication? {
        let app = try launch(extra: [
            "-PrestoCVNextScanPages", "blank", "-PrestoCVNextMail", mail, "-PrestoCVNextShareStandIn",
        ])
        guard need(app.buttons["start.import"], "The first run") else { return nil }
        app.buttons["start.import"].tap()
        guard need(app.importBox, "The import") else { return nil }
        let scan = app.buttons["import.scan.button"]
        guard need(scan, "The scan row") else { return nil }
        app.scrollImport(until: scan, named: "Scan a CV")
        scan.tap()
        let save = app.buttons["scan.standIn.save"]
        guard need(save, "The camera's stand-in") else { return nil }
        save.tap()
        let alert = app.alerts.firstMatch
        guard need(alert, "The import's alert", timeout: 60) else { return nil }
        let contact = alert.buttons["Contact Support"]
        guard need(contact, "Contact Support in the alert") else { return nil }
        contact.tap()
        guard need(app.buttons["import.support.cancel"], "The support sheet") else { return nil }
        return app
    }

    /// Launches the app in English, upright, at the walk's text size, with the bundled designs accepted without their
    /// renders: on a store folder of its own, empty or seeded with `cvs`, or on the fixture's folder named `folder`.
    @MainActor
    private func launch(
        _ cvs: [SeedCV] = [], extra: [String] = [], distribution: String = "production", folder: String? = nil
    ) throws -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextDistribution", distribution,
        ]
        if let folder {
            app.launchArguments += ["-PrestoCVNextStorage", folder, "-PrestoCVNextReadyDesigns"]
        } else {
            app.launchArguments += ["-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns"]
        }
        if !cvs.isEmpty { app.launchArguments += try LaunchSeed.arguments(cvs) }
        if let size = Self.walk?.textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launchArguments += extra
        app.launch()
        return app
    }

    private func base64(_ text: String) -> String {
        Data(text.utf8).base64EncodedString()
    }

    // MARK: Elements

    /// Whether the element shows within `timeout`; records a failure when it does not.
    @MainActor
    private func need(
        _ element: XCUIElement, _ what: String, timeout: TimeInterval = 30, file: StaticString = #filePath,
        line: UInt = #line
    ) -> Bool {
        if element.waitForExistence(timeout: timeout) { return true }
        XCTFail("\(what) did not show", file: file, line: line)
        return false
    }

    /// One screen height down `area` (the open form, or the page of a row while one is open), by fixed shares of its
    /// height, held at the end so it does not glide.
    @MainActor
    private func pageDown(_ area: XCUIElement) {
        let low = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        let high = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        low.press(forDuration: 0.05, thenDragTo: high, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    @MainActor
    private func pageUp(_ area: XCUIElement) {
        let low = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        let high = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        high.press(forDuration: 0.05, thenDragTo: low, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// Swipes the open form, towards `row`, until the row's top is under `button`, a button of the bar over the form,
    /// and its middle on the screen. A row whose middle lies on the screen but behind the bar takes no tap, though
    /// `isHittable` says yes. A row the form has not built is looked for on the side `missing` names.
    @MainActor
    private func bring(_ row: XCUIElement, under button: XCUIElement, missing: ScreenPlace, in app: XCUIApplication) {
        for _ in 0..<4 {
            let place = row.place(in: app)
            let isBehindTheBar = place != .missing && row.frame.minY < button.frame.maxY
            if place == .inside, !isBehindTheBar { return }
            if isBehindTheBar || (place == .missing && missing == .above) {
                app.swipeDown(velocity: .slow)
            } else {
                app.swipeUp(velocity: .slow)
            }
        }
    }

    /// Swipes `area` until the element can be tapped, towards it.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrolling area: XCUIElement) {
        guard area.exists else { return }
        for _ in 0..<5 {
            if element.exists, element.canBeTapped(in: app) { return }
            let middle = app.windows.firstMatch.frame.midY
            if element.exists, !element.frame.isEmpty, element.frame.midY < middle {
                area.swipeDown(velocity: .slow)
            } else {
                area.swipeUp(velocity: .slow)
            }
        }
    }

    /// Brings a row of the CV list where it can be tapped. The list builds only the rows on the screen, so a row that
    /// does not exist may lie above or below: the list goes back to its top first, then down to the row.
    @MainActor
    private func revealRow(_ row: XCUIElement, in app: XCUIApplication) {
        let list = app.element("shell.sidebar.list")
        for _ in 0..<4 where !row.exists {
            list.swipeDown(velocity: .slow)
        }
        reveal(row, in: app, scrolling: list)
    }

    /// Opens the menu of a picker, shoots it, and closes it on the choice it holds, so nothing changes.
    @MainActor
    private func shootMenu(_ menu: XCUIElement, identifier: String, as name: String, in app: XCUIApplication) {
        guard need(menu, "The menu of \(name)") else { return }
        let value = (menu.value as? String) ?? ""
        let current = value.isEmpty ? (menu.label.components(separatedBy: ", ").last ?? "") : value
        menu.tap()
        guard need(app.buttons["Not set"], "The open menu of \(name)") else { return }
        shot(name)
        let item = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", current, identifier))
            .firstMatch
        if !current.isEmpty, item.exists {
            item.tap()
        } else {
            dismissMenu(in: app)
        }
        _ = app.buttons["Not set"].waitForNonExistence(timeout: 30)
    }

    /// Closes a menu with a tap in the bar at the top, beside it (a tap on the status bar would scroll the form up).
    @MainActor
    private func dismissMenu(in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        pause(1)
    }

    // MARK: Pages from an element's own frame

    /// Where an element brought to rest lies: its top at this share of the room for a tap, from the room's top.
    private static let restingShare: CGFloat = 0.2

    /// The shortest drag that surely moves a form: the system waits for a few points of a finger's move before it
    /// scrolls, so a shorter drag may move nothing.
    private static let shortestDrag: CGFloat = 80

    /// Moves `area` on by most of its room for a tap, from an element's own frame: the lowest element of the area that
    /// has an identifier and lies whole in the room is dragged until its top rests at `restingShare` of the room. A
    /// drag by fixed shares of the screen adds its own play to the drags before it, so on an iPad the same stop of two
    /// walks of one commit showed the form or the export sheet a few points apart; from an element's frame, a page
    /// depends only on where that element lies. Where no element fits, it drags by fixed shares.
    @MainActor
    private func pageOn(_ area: XCUIElement, in app: XCUIApplication) {
        let room = app.tapRoom(in: area)
        guard !room.isNull, !room.isEmpty else { return }
        let top = restingTop(of: room)
        guard let anchor = lowestElement(of: area, within: room, below: top + Self.shortestDrag) else {
            pageDown(area)
            return
        }
        drag(anchor, toTop: top, in: app)
    }

    /// Brings `element` into the room for a tap of the open form, then drags it from its own frame until its top rests
    /// at `restingShare` of the room: `scrollForm` stops wherever the element first comes into reach, which differed
    /// from one walk to the next. An element that lies near that height is first dragged well below it, since a short
    /// drag may move nothing.
    @MainActor
    private func bringToRest(
        _ element: XCUIElement, named name: String, forward: Bool = true, in app: XCUIApplication
    ) {
        app.scrollForm(until: element, named: name, forward: forward)
        let room = app.tapRoom(in: app.openForm)
        guard element.exists, !room.isNull, !room.isEmpty else { return }
        let top = restingTop(of: room)
        if abs(element.frame.minY - top) < Self.shortestDrag {
            drag(element.frame, toTop: min(top + 2 * Self.shortestDrag, room.maxY - element.frame.height), in: app)
        }
        guard element.exists else { return }
        drag(element.frame, toTop: top, in: app)
    }

    private func restingTop(of room: CGRect) -> CGFloat {
        room.minY + room.height * Self.restingShare
    }

    /// The frame of the lowest element of `area`, read from one snapshot of its tree, that has an identifier, lies
    /// whole in `room`, is at most half its height (not a part that holds others) and has its top below `line`; nil
    /// when none has. Of two at one height, the one further right.
    @MainActor
    private func lowestElement(of area: XCUIElement, within room: CGRect, below line: CGFloat) -> CGRect? {
        let tree: any XCUIElementSnapshot
        do {
            tree = try area.snapshot()
        } catch {
            return nil
        }
        var frames: [CGRect] = []
        var waiting = tree.children
        while let element = waiting.popLast() {
            waiting += element.children
            let frame = element.frame
            if !element.identifier.isEmpty, !frame.isEmpty, room.contains(frame), frame.height <= room.height / 2,
               frame.minY > line {
                frames.append(frame)
            }
        }
        return frames.max { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
    }

    /// Drags from the middle of `frame` straight up or down until the frame's top lies at `top`, held at the end so
    /// that nothing glides on.
    @MainActor
    private func drag(_ frame: CGRect, toTop top: CGFloat, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let corner = window.frame.origin
        let start = origin.withOffset(CGVector(dx: frame.midX - corner.x, dy: frame.midY - corner.y))
        let end = origin.withOffset(CGVector(dx: frame.midX - corner.x, dy: top + frame.height / 2 - corner.y))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    // MARK: Export

    /// Opens the export of the open CV and waits for its PDF, drawn in the preview (as the store screenshots do).
    /// `inkToTheBottom`: whether the CV fills the page; `ScreenPart.isDrawnPage` asks for ink in every band of the
    /// page, so a short CV is only waited for until its preview stops changing.
    @MainActor
    private func openExport(in app: XCUIApplication, inkToTheBottom: Bool = true) -> Bool {
        let export = app.buttons["editor.export"]
        guard need(export, "Export") else { return false }
        export.tap()
        let pages = app.staticTexts["export.pages"]
        guard need(pages, "The page count", timeout: 60) else { return false }
        let share = app.buttons["export.share"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: share)
        guard XCTWaiter().wait(for: [enabled], timeout: 120) == .completed else {
            XCTFail("The PDF is not ready to share")
            return false
        }
        let corner = app.buttons["export.preview.open"]
        guard need(corner, "The preview's pages", timeout: 60) else { return false }
        let barBottom = app.buttons["export.close"].frame.maxY
        let text = ExportPreviewPage.textArea(corner: corner.frame, pageCount: pages.frame, barBottom: barBottom)
        guard inkToTheBottom else {
            settle(within: 20)
            return true
        }
        if !waitUntilDrawn(text, of: app, timeout: 60) { XCTFail("The preview did not draw the page") }
        return true
    }

    /// Opens the stand-in of the share sheet and answers it.
    @MainActor
    private func answerShare(_ answer: String, in app: XCUIApplication) {
        app.buttons["export.share"].tap()
        let button = app.buttons[answer]
        guard need(button, "The stand-in's \(answer)") else { return }
        button.tap()
        _ = app.element("share.standIn.fileName").waitForNonExistence(timeout: 30)
    }

    /// Waits until the page inside `points` is drawn (`ScreenPart.isDrawnPage`), as the store screenshots do.
    @MainActor
    private func waitUntilDrawn(_ points: CGRect, of app: XCUIApplication, timeout: TimeInterval) -> Bool {
        var last = ScreenPart.onScreen(points, of: app)
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            pause(0.5)
            let now = ScreenPart.onScreen(points, of: app)
            if let before = last, let now, ScreenPart.isDrawnPage(before, then: now) { return true }
            last = now
        } while Date.now < deadline
        return false
    }
}
