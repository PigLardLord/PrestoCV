import XCTest

/// The launch seed the tests build in code gives the app CVs it opens: the complete CV of each screenshot language
/// shows as a row of the list, and no file is counted as one the store could not open. `EditorLanguagesTests` reads
/// every section of these CVs in the editor, inside the app's process.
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
    /// films and books (555-0100 to 555-0199 in North America, Hamburg's 040 66969 000 to 999 in Germany, the root 02
    /// 61 91 in France), or all zeros where the country keeps no such range (Italy, Mexico, Spain, Brazil, Portugal).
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
    /// time since its save (#694), and no notice. Four CVs at a time, so that all their rows are on the screen.
    @MainActor
    func testTheAppOpensTheCVOfEveryLanguage() throws {
        let cvs = screenshotCVs()
        for start in stride(from: 0, to: cvs.count, by: 4) {
            try checkTheListShows(Array(cvs[start..<min(start + 4, cvs.count)]))
        }
    }

    /// Launches the app on a store of its own that holds `cvs`, and checks their rows.
    @MainActor
    private func checkTheListShows(_ cvs: [SeedCV]) throws {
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
