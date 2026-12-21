import XCTest

/// The launch seed the tests build in code gives the app CVs it opens: the complete CV of each screenshot language
/// shows as a row of the list, no file is counted as one the store could not open, and the editor shows every section
/// of each CV with the values the CV was built with.
final class LaunchSeedUITests: RuntimeIssueFailingTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The CV of each screenshot language, the first saved a day ago and each next one a day before the one above it.
    private func screenshotCVs() -> [SeedCV] {
        ScreenshotLanguage.allCases.enumerated().map { index, language in
            language.cv(saved: Date.now.addingTimeInterval(-Double(index + 1) * 24 * 60 * 60))
        }
    }

    /// Whether a phone number of a CV in `language` can reach nobody: in the range its country's regulator keeps for
    /// films and books (555-0100 to 555-0199 in North America, Hamburg's 040 66969 000 to 999 in Germany, the root
    /// 02 61 91 in France), or all zeros where the country keeps no such range (Italy, Mexico, Brazil).
    private func reachesNobody(_ phone: String, language: String) -> Bool {
        let digits = phone.filter(\.isASCII).filter(\.isNumber)
        switch language {
        case "en": return digits.count == 10 && digits.dropFirst(3).hasPrefix("55501")
        case "de": return digits.count == 11 && digits.hasPrefix("04066969")
        case "fr": return digits.count == 10 && digits.hasPrefix("026191")
        default: return !digits.isEmpty && digits.allSatisfy { $0 == "0" }
        }
    }

    // MARK: Through the app

    /// The list shows a row for every CV, most recently saved first, with its label, person and role, its design and the
    /// time since its save (#694), and no notice.
    @MainActor
    func testTheAppOpensTheCVOfEveryLanguage() throws {
        let cvs = screenshotCVs()
        let seed = try LaunchSeed.arguments(cvs)
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ] + seed
        app.launch()

        let rows = app.descendants(matching: .any).matching(identifier: "shell.row")
        let notice = app.descendants(matching: .any).matching(identifier: "list.notice").firstMatch
        let count = app.staticTexts["list.notice.count"]
        XCTAssertTrue(
            rows.firstMatch.waitForExistence(timeout: 30),
            "The list shows the seeded CVs; it shows none, and \(notice.exists ? count.label : "no notice")"
        )
        XCTAssertFalse(notice.exists, "The store opens every seeded file, yet the notice says: \(count.label)")
        XCTAssertEqual(rows.count, cvs.count, "One row for each seeded CV, all of them on the screen")
        for (row, cv) in zip(rows.allElementsBoundByIndex, cvs) {
            let label = "\(cv.title), \(cv.personal.fullName) · \(cv.personal.professionalTitle), "
            XCTAssertTrue(row.label.hasPrefix(label), "The row in this place reads \(label)…: \(row.label)")
            XCTAssertTrue(row.label.contains(" · saved "), "The row says its design and its save: \(row.label)")
        }
    }

    // MARK: Through the editor

    /// One launch for each person, with that CV alone: its editor reads, from every section it shows, a value of the CV's
    /// own data. A section the app dropped or read differently fails on a value, not on a count. Each person has a test of
    /// their own: a launch takes about two minutes, and the six launches in one test ran past a test's ten-minute allowance.
    @MainActor
    func testTheEditorShowsEverySectionOfTheEnglishCV() throws {
        try checkEditor(of: ScreenshotLanguage.english.cv(saved: .now))
    }

    @MainActor
    func testTheEditorShowsEverySectionOfTheGermanCV() throws {
        try checkEditor(of: ScreenshotLanguage.german.cv(saved: .now))
    }

    @MainActor
    func testTheEditorShowsEverySectionOfTheItalianCV() throws {
        try checkEditor(of: ScreenshotLanguage.italian.cv(saved: .now))
    }

    @MainActor
    func testTheEditorShowsEverySectionOfTheSpanishCV() throws {
        try checkEditor(of: ScreenshotLanguage.spanish.cv(saved: .now))
    }

    @MainActor
    func testTheEditorShowsEverySectionOfTheFrenchCV() throws {
        try checkEditor(of: ScreenshotLanguage.french.cv(saved: .now))
    }

    @MainActor
    func testTheEditorShowsEverySectionOfThePortugueseCV() throws {
        try checkEditor(of: ScreenshotLanguage.portuguese.cv(saved: .now))
    }

    /// Each screenshot language has its own test of the editor above, so that a language added later is checked too.
    @MainActor
    func testEveryLanguageHasItsTestOfTheEditor() {
        // A test's name holds its class and method, as "-[LaunchSeedUITests testX]": the method is its last word.
        let methods = Self.defaultTestSuite.tests.compactMap { test in
            test.name.split(whereSeparator: { " .[]()-".contains($0) }).last.map(String.init)
        }
        for language in ScreenshotLanguage.allCases {
            let method = "testTheEditorShowsEverySectionOfThe\(String(describing: language).capitalized)CV"
            XCTAssertTrue(methods.contains(method), "\(method) checks the CV of \(language), among \(methods)")
        }
    }

    @MainActor
    private func checkEditor(of cv: SeedCV) throws {
        let seed = try LaunchSeed.arguments([cv])
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ] + seed
        app.launch()
        defer { app.terminate() }

        let row = app.descendants(matching: .any).matching(identifier: "shell.row")
            .matching(NSPredicate(format: "label BEGINSWITH %@", cv.title + ", ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows \(cv.title)")
        row.tap()
        XCTAssertTrue(input("editor.field.title", in: app).waitForExistence(timeout: 30), "\(cv.title) opens")

        let person = cv.personal
        for (id, value) in [
            ("editor.field.title", cv.title), ("editor.field.fullName", person.fullName),
            ("editor.field.professionalTitle", person.professionalTitle), ("editor.field.email", person.email),
            ("editor.field.phone", person.phone), ("editor.field.location", person.location),
            ("editor.field.website", person.website), ("editor.field.summary", person.summary),
        ] {
            assertField(id, reads: value, of: cv, in: app)
        }

        let job = try XCTUnwrap(cv.experiences.first, "\(cv.title) has a job")
        assertEntry(
            "experiences", of: cv, in: app,
            fields: [
                ("editor.field.experienceRole", job.role), ("editor.field.experienceCompany", job.company),
                ("editor.field.experienceLocation", job.location),
            ],
            row: [job.role, job.company, job.location, String(job.start.year)]
        )
        let study = try XCTUnwrap(cv.education.first, "\(cv.title) has a study")
        let studyYears = [study.start.year, study.end?.year].compactMap { $0 }.map(String.init)
        assertEntry(
            "education", of: cv, in: app,
            fields: [("editor.field.educationDegree", study.degree), ("editor.field.educationSchool", study.school)],
            row: [study.degree, study.school] + studyYears
        )
        let skill = try XCTUnwrap(cv.skills.first, "\(cv.title) has a skill")
        assertChip("editor.chip.skill", reads: skill.name, of: cv, in: app)
        let language = try XCTUnwrap(cv.languages.first, "\(cv.title) has a language")
        assertEntry(
            "languages", of: cv, in: app, fields: [("editor.field.language", language.language)],
            row: [language.language]
        )
        let certification = try XCTUnwrap(cv.certifications.first, "\(cv.title) has a certification")
        assertEntry(
            "certifications", of: cv, in: app,
            fields: [
                ("editor.field.certificationName", certification.name),
                ("editor.field.certificationIssuer", certification.issuer),
                ("editor.field.certificationLink", certification.link),
            ],
            row: [certification.name, certification.issuer, String(certification.issued.year)]
        )
        let profile = try XCTUnwrap(cv.profiles.first, "\(cv.title) has a profile")
        assertEntry(
            "profiles", of: cv, in: app,
            fields: [("editor.field.profilePlatform", profile.platform), ("editor.field.profileLink", profile.link)],
            row: [profile.platform, profile.link]
        )
        let interest = try XCTUnwrap(cv.interests.first, "\(cv.title) has an interest")
        assertChip("editor.chip.interest", reads: interest, of: cv, in: app)
    }

    /// The text input with this identifier, of either kind: a field that wraps may show as a text view.
    @MainActor
    private func input(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let kinds = NSPredicate(
            format: "elementType == %lu OR elementType == %lu",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)
        return app.descendants(matching: .any).matching(identifier: identifier).matching(kinds).firstMatch
    }

    /// Scrolls the form to the first field with this identifier and checks that it holds `expected`.
    @MainActor
    private func assertField(
        _ identifier: String, reads expected: String, of cv: SeedCV, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let field = input(identifier, in: app)
        app.scrollForm(until: field, named: "\(identifier) of \(cv.title)", file: file, line: line)
        XCTAssertEqual(
            field.value as? String, expected, "\(cv.title): \(identifier) reads its value", file: file, line: line
        )
    }

    /// Checks that the first chip of a section (#697) reads `expected`: a chip's name is what VoiceOver reads of it.
    @MainActor
    private func assertChip(
        _ identifier: String, reads expected: String, of cv: SeedCV, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let chip = app.buttons.matching(identifier: identifier).firstMatch
        app.scrollForm(until: chip, named: "\(identifier) of \(cv.title)", file: file, line: line)
        XCTAssertEqual(chip.label, expected, "\(cv.title): \(identifier) reads its value", file: file, line: line)
    }

    /// Checks the first row of a section: where its rows open on a page, the line of the row names every text of
    /// `row`, then its page opens, each of its fields holds its value and back returns to the form; where the rows show
    /// their fields in place, each field holds its value.
    @MainActor
    private func assertEntry(
        _ section: String, of cv: SeedCV, in app: XCUIApplication, fields: [(id: String, value: String)],
        row texts: [String], file: StaticString = #filePath, line: UInt = #line
    ) {
        guard app.opensOnAPage(section) else {
            for field in fields {
                assertField(field.id, reads: field.value, of: cv, in: app, file: file, line: line)
            }
            return
        }
        let row = app.buttons.matching(identifier: "editor.entry.\(section)").firstMatch
        app.scrollForm(until: row, named: "The first row of \(section) of \(cv.title)", file: file, line: line)
        for text in texts {
            XCTAssertTrue(
                row.label.contains(text), "\(cv.title): the row of \(section) names \(text): \(row.label)",
                file: file, line: line
            )
        }
        row.tap()
        XCTAssertTrue(
            app.entryPage.waitForExistence(timeout: 30), "The row of \(section) opens its page", file: file, line: line
        )
        for field in fields {
            assertField(field.id, reads: field.value, of: cv, in: app, file: file, line: line)
        }
        app.leaveEntryPage(file: file, line: line)
    }

    // MARK: The files

    /// Each file is stored under its own CV's name and fills every section the editor shows, with made-up contacts
    /// only: an address and links at example.com and a phone number that reaches nobody; a period with no end goes on
    /// until now.
    func testEveryFileIsCompleteAndMadeUp() throws {
        let cvs = screenshotCVs()
        let arguments = try LaunchSeed.arguments(cvs)
        XCTAssertEqual(arguments.first, "-PrestoCVNextSeed")
        XCTAssertEqual(arguments.count, 2, "The switch and the seed")
        let seed = try XCTUnwrap(Data(base64Encoded: arguments[1]), "The seed is base 64")
        let files = try JSONDecoder().decode([String: String].self, from: seed)
        XCTAssertEqual(files.count, cvs.count, "One file for each CV")

        for cv in cvs {
            let name = "\(cv.id.uuidString).cv.json"
            let text = try XCTUnwrap(files[name], "The file is named after its CV: \(cv.title)")
            let file = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            XCTAssertEqual(file["id"] as? String, cv.id.uuidString, "The store reads a file only under its CV's name")
            XCTAssertEqual(file["schemaVersion"] as? Int, 1)
            XCTAssertEqual(file["createdAt"] as? String, file["updatedAt"] as? String, "Made and saved at once")

            let sections = ["experiences", "education", "skills", "languages", "certifications", "profiles"]
            for section in sections + ["interests"] {
                let entries = try XCTUnwrap(file[section] as? [Any], "\(cv.title) has a \(section) list")
                XCTAssertFalse(entries.isEmpty, "\(cv.title) fills \(section)")
            }

            let personal = try XCTUnwrap(file["personal"] as? [String: String], "\(cv.title) has a person")
            for field in ["fullName", "professionalTitle", "email", "phone", "location", "website", "summary"] {
                XCTAssertFalse(personal[field, default: ""].isEmpty, "\(cv.title) fills \(field)")
            }
            let phone = personal["phone", default: ""]
            XCTAssertEqual(phone, cv.personal.phone, "\(cv.title) gives its person's phone number")
            XCTAssertTrue(
                reachesNobody(phone, language: cv.language),
                "\(cv.title) gives a phone number that reaches nobody: \(phone)"
            )
            XCTAssertTrue(personal["email", default: ""].hasSuffix("@example.com"), "\(cv.title): \(personal)")

            var links = [personal["website", default: ""]]
            for section in ["certifications", "profiles"] {
                let entries = try XCTUnwrap(file[section] as? [[String: Any]])
                links += entries.map { $0["link"] as? String ?? "" }
            }
            for link in links {
                XCTAssertTrue(link.hasPrefix("https://example.com/"), "\(cv.title) links only to example.com: \(link)")
            }

            for section in ["experiences", "education"] {
                for entry in try XCTUnwrap(file[section] as? [[String: Any]]) {
                    XCTAssertNotNil(entry["start"], "\(cv.title): every \(section) entry has a start")
                    XCTAssertEqual(
                        entry["current"] as? Bool, entry["end"] == nil,
                        "\(cv.title): a period goes on until now exactly when it has no end, \(entry)"
                    )
                }
            }
        }
    }
}
