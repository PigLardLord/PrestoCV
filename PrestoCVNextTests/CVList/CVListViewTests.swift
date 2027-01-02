#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The list as the person uses it: which form each CV takes, and what duplicating, renaming and deleting one does to
/// the rows on screen and to the store, a store that refuses included.
@MainActor
@Suite("CV list: every action on a row reaches the store, and a refusal is said on the list", .keyboardToItself)
struct CVListViewTests {
    private let rename = String(localized: "list.action.rename")
    private let delete = String(localized: "list.action.delete")
    private let duplicate = String(localized: "list.action.duplicate")
    private let copy = String(localized: "list.copy.title \("Site Foreman")")

    @Test("On a phone the latest CV stands on a card with its actions, the others under a header; an iPad has rows alone")
    func latestAndOthers() async throws {
        try await ShellInProcess.show([.surveyor, .foreman]) { app in
            let onCard = ListDevice.current == .phone
            try await app.screen.wait(for: "Land Surveyor")
            #expect(app.screen.shows("Site Foreman"))
            #expect(app.screen.shows(String(localized: "list.latest.header")) == onCard)
            #expect(app.screen.shows(String(localized: "list.others.header")) == onCard)
            #expect(app.screen.shows(String(localized: "list.action.duplicate.label \("Site Foreman")")) == onCard)
            #expect(!app.screen.shows(String(localized: "list.action.duplicate.label \("Land Surveyor")")))
            #expect(app.screen.element("Site Foreman")?.accessibilityLabel?.contains("Dario Venn") == true)
        }
    }

    @Test("The CVs stand from the latest saved, each with its person, its role, its design and when it was saved")
    func rowsInOrder() async throws {
        let person = "Ines Calloway"
        let cvs = [
            SeededCV(id: Self.identity(1), title: "Cost Estimator", name: person, role: "Surveyor", savedOn: 1),
            SeededCV(id: Self.identity(2), title: "Site Manager", name: person, role: "Supervisor", savedOn: 5),
            SeededCV(id: Self.identity(3), title: "Project Planner", name: person, role: "Scheduler", savedOn: 3),
        ]
        try await ShellInProcess.show(cvs) { app in
            let design = String(localized: "design.modern")
            // At launch each design is checked before it is offered, and until then a row names the default one.
            // Each check renders its design, so a busy Mac needs more than the usual five seconds.
            @MainActor func rows() -> [String] { app.screen.names.filter { $0.contains(person) } }
            try await app.screen.wait("Every row names its own design", seconds: 30) {
                rows().count == cvs.count && rows().allSatisfy { $0.contains(design) }
            }
            let ago = RelativeDateTimeFormatter()
            ago.dateTimeStyle = .numeric
            ago.formattingContext = .middleOfSentence
            let expected = try [
                ("Site Manager", "Supervisor", 5), ("Project Planner", "Scheduler", 3),
                ("Cost Estimator", "Surveyor", 1),
            ].map { title, role, day in
                let date = try Date("2026-01-0\(day)T00:00:00Z", strategy: .iso8601)
                let saved = String(
                    localized: "list.row.lookSaved \(design) \(ago.localizedString(for: date, relativeTo: .now))")
                return "\(title), \(person) · \(role), \(saved)"
            }
            #expect(rows() == expected)
        }
    }

    @Test("Titles that differ only by case are numbered on their rows, the same after the list is read again")
    func alikeTitles() async throws {
        let cvs = [
            SeededCV(id: Self.identity(1), title: "Site Manager", savedOn: 1),
            SeededCV(id: Self.identity(2), title: "site manager", savedOn: 3),
            SeededCV(id: Self.identity(3), title: "SITE MANAGER", savedOn: 2),
        ]
        let second = String(localized: "shell.numbered \("site manager") \(2)")
        let third = String(localized: "shell.numbered \("SITE MANAGER") \(3)")
        try await ShellInProcess.show(cvs) { app in
            @MainActor func titles() -> [String] {
                app.screen.names.filter { $0.contains("Dario Venn") }.map { String($0.prefix { $0 != "," }) }
            }
            try await app.screen.wait(for: second)
            #expect(titles() == [second, third, "Site Manager"])
            await app.list.load()
            try await app.screen.stays("The numbers stay") { titles() == [second, third, "Site Manager"] }
        }
    }

    @Test("A CV that reached the store while the app was away is in the list once the app is back")
    func readOnReturn() async throws {
        try await ShellInProcess.show([.foreman], storage: "return-\(UUID().uuidString)") { app in
            try await app.screen.wait(for: "Site Foreman")
            app.scene.phase = .background
            try app.putInTheStore(.surveyor)
            try await app.screen.stays("Away, the list is not read") { !app.screen.shows("Land Surveyor") }
            app.scene.phase = .active
            try await app.screen.wait(for: "Land Surveyor")
            #expect(app.list.rows.count == 2)
        }
    }

    @Test("The only CV has no header, and its Edit opens the editor",
          .enabled("The list of an iPad has rows and no card") { await ListDevice.current == .phone })
    func onlyCVIsEdited() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            let edit = String(localized: "list.action.edit.label \("Site Foreman")")
            try await app.screen.wait(for: edit)
            #expect(!app.screen.shows(String(localized: "list.latest.header")))
            #expect(!app.screen.shows(String(localized: "list.others.header")))
            #expect(app.screen.shows(String(localized: "list.action.export.label \("Site Foreman")")))
            try app.screen.tap(edit)
            let editor = try await app.openEditor()
            #expect(editor.content.title == "Site Foreman")
        }
    }

    @Test("Duplicate on the card adds a copy with the same content and leaves the original",
          .enabled("The list of an iPad has rows and no card") { await ListDevice.current == .phone })
    func duplicates() async throws {
        try await ShellInProcess.show([.foreman, .surveyor]) { app in
            let button = String(localized: "list.action.duplicate.label \("Site Foreman")")
            try await app.screen.wait(for: button)
            try app.screen.tap(button)
            try await app.screen.wait(for: copy)
            #expect(Set(app.list.rows.map(\.title)) == ["Site Foreman", copy, "Land Surveyor"])
            #expect(try await app.stored(copy).content.email == "dario.venn@example.com")
        }
    }

    @Test("Rename starts from the title in use: Cancel leaves it, and the new title is stored")
    func renames() async throws {
        try await ShellInProcess.show([.foreman, .surveyor]) { app in
            try await app.screen.wait(for: "Land Surveyor")
            try app.screen.perform(rename, on: "Land Surveyor")
            try await app.screen.waitToBeAsked(String(localized: "list.rename.title"))
            let abandoned = try #require(app.screen.question?.textFields?.first)
            #expect(abandoned.text == "Land Surveyor")
            abandoned.text = "Quantity Surveyor"
            abandoned.sendActions(for: .editingChanged)
            try await app.screen.answer(String(localized: "list.cancel"))
            try await app.screen.stays("The title stays") {
                app.list.rows.map(\.title) == ["Site Foreman", "Land Surveyor"]
            }
            #expect(try await app.stored("Land Surveyor").content.fullName == "Orla Penhaligon")

            try app.screen.perform(rename, on: "Land Surveyor")
            try await app.screen.waitToBeAsked(String(localized: "list.rename.title"))
            let field = try #require(app.screen.question?.textFields?.first)
            #expect(field.text == "Land Surveyor", "The title given up is not offered again")
            field.text = "Site Surveyor"
            field.sendActions(for: .editingChanged)
            try await app.screen.answer(rename)
            try await app.screen.wait(for: "Site Surveyor")
            #expect(!app.screen.shows("Land Surveyor"))
            #expect(try await app.stored("Site Surveyor").content.fullName == "Orla Penhaligon")
        }
    }

    @Test("Delete asks with the CV's name: Cancel keeps it, Delete takes only it from the store")
    func deletes() async throws {
        let question = String(localized: "list.delete.title \("Land Surveyor")")
        try await ShellInProcess.show([.foreman, .surveyor]) { app in
            try await app.screen.wait(for: "Land Surveyor")
            try app.screen.perform(delete, on: "Land Surveyor")
            try await app.screen.waitToBeAsked(question)
            #expect(app.screen.question?.message == String(localized: "list.delete.message"))
            try await app.screen.answer(String(localized: "list.cancel"))
            try await app.waitForList(["Site Foreman", "Land Surveyor"])

            try app.screen.perform(delete, on: "Land Surveyor")
            try await app.screen.waitToBeAsked(question)
            try await app.screen.answer(String(localized: "list.delete.confirm"))
            try await app.screen.wait("The row goes") { !app.screen.shows("Land Surveyor") }
            try await app.waitForList(["Site Foreman"])
        }
    }

    @Test("Deleting the only CV leaves the list empty, with every way to start another")
    func deletingTheLastOne() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try app.screen.perform(delete, on: "Site Foreman")
            try await app.screen.waitToBeAsked(String(localized: "list.delete.title \("Site Foreman")"))
            try await app.screen.answer(String(localized: "list.delete.confirm"))
            try await app.screen.wait(for: String(localized: "start.blank"))
            #expect(!app.screen.shows("Site Foreman"))
            #expect(app.list.rows.isEmpty)
        }
    }

    @Test("A list left with no CV reads the store and then rests")
    func emptyListRests() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try app.screen.perform(delete, on: "Site Foreman")
            try await app.screen.waitToBeAsked(String(localized: "list.delete.title \("Site Foreman")"))
            try await app.screen.answer(String(localized: "list.delete.confirm"))
            try await app.screen.wait(for: String(localized: "start.blank"))
            #expect(try await changesAtRest(of: { _ = app.list.status }) == 0)
        }
    }

    @Test("The list behind the import of a first CV reads the store and then rests")
    func listBehindTheImportRests() async throws {
        try await ShellInProcess.show([]) { app in
            let start = String(localized: "start.import")
            try await app.screen.wait(for: start)
            try app.screen.tap(start)
            try await app.screen.wait(for: String(localized: "import.pdf.button"))
            #expect(try await changesAtRest(of: { _ = app.list.status }) == 0)
        }
    }

    @Test("The list behind the editor of a first, blank CV reads the store and then rests")
    func listBehindABlankCVRests() async throws {
        try await ShellInProcess.show([]) { app in
            let start = String(localized: "start.blank")
            try await app.screen.wait(for: start)
            try app.screen.tap(start)
            _ = try await app.openEditor()
            #expect(try await changesAtRest(of: { _ = app.list.status }) == 0)
        }
    }

    @Test("A rename the store refuses is said with the CV's name, keeps the old title, and Hide takes the line away")
    func refusedRename() async throws {
        try await ShellInProcess.show([.foreman, .surveyor], arguments: ["-PrestoCVNextFailWrites", "1"]) { app in
            try await app.screen.wait(for: "Land Surveyor")
            let surveyor = try #require(app.list.rows.first { $0.title == "Land Surveyor" })
            await app.list.rename(surveyor.reference, to: "Site Surveyor")
            try await app.screen.waitToRead(String(localized: "list.status.failed"))
            #expect(app.screen.shows("Land Surveyor"))
            let hide = String(localized: "list.rowFailure.hide \("Land Surveyor")")
            try app.screen.tap(hide)
            try await app.screen.wait("The line goes") { !app.screen.reads(String(localized: "list.status.failed")) }
        }
    }

    @Test("Two renames that fail together are said in a notice each, hidden one by one with a button that names its CV")
    func twoRefusedRenames() async throws {
        let failed = String(localized: "list.status.failed")
        let foreman = String(localized: "list.rowFailure.hide \("Site Foreman")")
        let surveyor = String(localized: "list.rowFailure.hide \("Land Surveyor")")
        try await ShellInProcess.show([.foreman, .surveyor], arguments: ["-PrestoCVNextFailRenamesInPairs"]) { app in
            @MainActor func said() -> Int { app.screen.names.count(where: { $0.contains(failed) }) }
            try await app.screen.wait(for: "Land Surveyor")
            for title in ["Site Foreman", "Land Surveyor"] {
                try app.screen.perform(rename, on: title)
                try await app.screen.waitToBeAsked(String(localized: "list.rename.title"))
                let field = try #require(app.screen.question?.textFields?.first)
                field.text = "Works Planner"
                field.sendActions(for: .editingChanged)
                try await app.screen.answer(rename)
            }
            try await app.screen.wait("Both failures are said") { said() == 2 }
            #expect(app.screen.shows(foreman) && app.screen.shows(surveyor))

            try app.screen.tap(foreman)
            try await app.screen.wait("One notice goes") { !app.screen.shows(foreman) }
            #expect(app.screen.shows(surveyor) && said() == 1, "The other CV's notice stays")

            try app.screen.tap(surveyor)
            try await app.screen.wait("Nothing is left to say") { !app.screen.shows(surveyor) && said() == 0 }
        }
    }

    @Test("After the import of old CVs, the one that lost details is marked, and the files left out are said")
    func oldCVs() async throws {
        let old = #"{"id":"5A000000-0000-4000-8000-000000000001","createdAt":"2026-01-01T00:00:00Z","#
            + #""updatedAt":"2026-01-01T00:00:00Z","name":"Land Surveyor","#
            + #""personalInfo":{"name":"Orla Penhaligon","email":"not an address"}}"#
        let map = [
            "cv_5A000000-0000-4000-8000-000000000001.json": old,
            "cv_5A000000-0000-4000-8000-000000000002.json": "not a CV",
        ]
        let seed = try JSONSerialization.data(withJSONObject: map).base64EncodedString()
        let mark = String(localized: "list.row.incomplete")
        try await ShellInProcess.show([.foreman], arguments: ["-PrestoCVNextLegacySeed", seed]) { app in
            let notNow = String(localized: "legacyImport.notNow")
            try await app.screen.wait(for: notNow)
            try app.screen.tap(notNow)
            try await app.screen.waitToRead(mark)
            let marked = app.screen.names.filter { $0.contains(mark) }
            #expect(marked.count == 1 && marked.first?.hasPrefix("Land Surveyor") == true, "\(marked)")
            #expect(app.screen.reads(String(localized: "legacyImport.failed.damaged \(1)")))
        }
    }

    @Test("A file that cannot be read is counted beside the CVs that can, and Hide takes the notice away")
    func corruptFileBesideACV() async throws {
        let corrupt = ["9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD04.cv.json": "not a CV"]
        let notice = String(localized: "list.notice \(1)")
        try await ShellInProcess.show([.foreman], files: corrupt) { app in
            try await app.screen.waitToRead(notice)
            #expect(app.screen.reads(String(localized: "list.notice.corrupt")))
            #expect(app.screen.shows("Site Foreman"))
            try app.screen.tap(String(localized: "list.hide"))
            try await app.screen.wait("The notice goes") { !app.screen.reads(notice) }
            #expect(app.screen.shows("Site Foreman"))
        }
    }

    @Test("A store with only a file that cannot be read shows the empty list and the notice, not the first run")
    func onlyACorruptFile() async throws {
        let corrupt = ["9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD04.cv.json": "not a CV"]
        try await ShellInProcess.show([], files: corrupt) { app in
            try await app.screen.waitToRead(String(localized: "list.notice \(1)"))
            #expect(app.screen.reads(String(localized: "shell.empty.message")))
            #expect(app.screen.shows(String(localized: "start.blank")))
            #expect(!app.screen.reads(String(localized: "firstRun.message")))
        }
    }

    @Test("The notice counts every file that did not open and says once why for each reason")
    func filesThatDidNotOpen() async throws {
        let files = [
            "9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD04.cv.json": "not a CV",
            "9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD05.cv.json": #"{"schemaVersion": 99}"#,
            "9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD06.cv.json": #"{"schemaVersion": 99}"#,
        ]
        try await ShellInProcess.show([.foreman], files: files) { app in
            try await app.screen.waitToRead(String(localized: "list.notice \(3)"))
            #expect(app.screen.reads(String(localized: "list.notice.corrupt")))
            #expect(app.screen.reads(String(localized: "list.notice.upgradeRequired")))
            let namesAFile = [".json", "9E4C9F41", "/"].contains { app.screen.reads($0) }
            #expect(!namesAFile, "The notice names no file")
            for other in ["list.notice.unreadable", "list.notice.tooLarge", "list.notice.quarantineFailed"] {
                #expect(!app.screen.reads(String(localized: String.LocalizationValue(other))), "\(other) is not said")
            }
        }
    }

    @Test("The notice says it at the largest text too")
    func corruptFileAtTheLargestText() async throws {
        let corrupt = ["9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD04.cv.json": "not a CV"]
        try await ShellInProcess.show([.foreman], files: corrupt, in: .phoneAtTheLargestText) { app in
            let notice = String(localized: "list.notice \(1)")
            try await app.screen.waitToRead(notice)
            #expect(app.screen.reads(String(localized: "list.notice.corrupt")))
            try app.screen.tap(String(localized: "list.hide"))
            try await app.screen.wait("The notice goes") { !app.screen.reads(notice) }
        }
    }

    @Test("A store that cannot be read says so, and Try Again shows the CVs once it can")
    func storeThatCannotBeRead() async throws {
        let name = "closed-\(UUID().uuidString)"
        let folder = ShellInProcess.storeFolder(of: name)
        try await ShellInProcess.show([.foreman], storage: name) { app in
            let failed = String(localized: "list.failed")
            try await app.screen.wait(for: "Site Foreman")
            #expect(!app.screen.reads(failed))
            try await withPermissions(0o000, folder) {
                await app.list.load()
                try await app.screen.waitToRead(failed)
            }
            try app.screen.tap(String(localized: "list.retry"))
            try await app.screen.wait("The notice goes") { !app.screen.reads(failed) }
            #expect(app.screen.shows("Site Foreman"))
        }
    }

    @Test("A list that cannot be read after a change says it may be old, and Try Again reads it again")
    func listReadBeforeTheChange() async throws {
        let name = "stale-\(UUID().uuidString)"
        let folder = ShellInProcess.storeFolder(of: name)
        try await ShellInProcess.show([.foreman], storage: name) { app in
            let stale = String(localized: "list.stale")
            try await app.screen.wait(for: "Site Foreman")
            #expect(!app.screen.reads(stale))
            let foreman = try #require(app.list.rows.first)
            // Its files can be read and written by name, and not listed
            try await withPermissions(0o300, folder) {
                await app.list.rename(foreman.reference, to: "Works Manager")
                try await app.screen.waitToRead(stale)
            }
            // The renamed row shows before the list is read again: only a new read finds this other CV
            let surveyor = folder.appending(path: "\(SeededCV.surveyor.id).cv.json")
            try Data(SeededCV.surveyor.file().utf8).write(to: surveyor)
            #expect(!app.screen.shows("Land Surveyor"))
            try app.screen.tap(String(localized: "list.retry"))
            try await app.screen.wait(for: "Land Surveyor")
            try await app.screen.wait("The notice goes") { !app.screen.reads(stale) }
            #expect(app.screen.shows("Works Manager"))
        }
    }

    @Test("The notice tells a file the device cannot read, one too large and a damaged one it cannot set aside")
    func filesTheStoreCannotTake() async throws {
        let name = "refused-\(UUID().uuidString)"
        let folder = ShellInProcess.storeFolder(of: name)
        try await ShellInProcess.show([.foreman], storage: name) { app in
            try await app.screen.wait(for: "Site Foreman")
            let locked = folder.appending(path: "9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD04.cv.json")
            try Data("{}".utf8).write(to: locked)
            try permit(0o000, locked)
            await app.list.load()
            try await app.screen.waitToRead(String(localized: "list.notice.unreadable"))

            let large = folder.appending(path: "9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD05.cv.json")
            try Data(count: 6 * 1_024 * 1_024).write(to: large)
            await app.list.load()
            try await app.screen.waitToRead(String(localized: "list.notice.tooLarge"))

            let damaged = folder.appending(path: "9E4C9F41-4EBF-4F4E-A088-4C6E5FBEAD06.cv.json")
            try Data("not a CV".utf8).write(to: damaged)
            try permit(0o500, folder)
            await app.list.load()
            try permit(0o700, folder)
            try await app.screen.waitToRead(String(localized: "list.notice.quarantineFailed"))
            #expect(app.screen.reads(String(localized: "list.notice \(3)")))
            #expect(app.screen.shows("Site Foreman"))
        }
    }

    @Test("A rename of a CV that was changed or deleted elsewhere says which, and changes nothing", arguments: [
        false, true,
    ])
    func renameOvertaken(deleted: Bool) async throws {
        try await ShellInProcess.show([.foreman, .surveyor]) { app in
            try await app.screen.wait(for: "Land Surveyor")
            let stale = try #require(app.list.rows.first { $0.title == "Land Surveyor" }).reference
            let elsewhere = app.composition.screens.makeCVList(
                untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New CV",
                numbered: { title, number in "\(title) \(number)" })
            await elsewhere.load()
            let same = try #require(elsewhere.rows.first { $0.title == "Land Surveyor" }).reference
            if deleted {
                await elsewhere.delete(same)
            } else {
                await elsewhere.rename(same, to: "Quantity Surveyor")
            }
            await app.list.rename(stale, to: "Site Surveyor")
            let said = String(localized: deleted ? "list.status.gone" : "list.status.conflict")
            try await app.screen.waitToRead(said)
            #expect(!app.screen.reads(String(localized: deleted ? "list.status.conflict" : "list.status.gone")))
            try await app.waitForList(deleted ? ["Site Foreman"] : ["Site Foreman", "Quantity Surveyor"])
        }
    }

    @Test("Text that stayed unsaved says why and what to do", arguments: [
        (SaveStatus.failed, "Your latest changes could not be saved. Try again, or open the CV."),
        (.pending, "Your latest changes are not saved. Try again, or open the CV."),
        (.tooLarge, "Your latest changes are not saved: this CV is too large. Open it to shorten some parts."),
        (.textTooLong(.summary), "Your latest changes are not saved: the text in one field is too long. Open the CV to shorten it."),
        (.unreadable(.email), "The email address is not saved. Open the CV to correct it."),
        (.unreadable(.phone), "The phone number is not saved. Open the CV to correct it."),
        (.unreadable(.website), "The website address is not saved. Open the CV to correct it."),
        (.unreadable(.profileLink), "One field is not saved. Open the CV to correct it."),
    ])
    func keptWords(status: SaveStatus, expected: String) {
        #expect(english(status.keptWords) == expected)
    }

    @Test("Text that waits for a choice or a removal says which")
    func keptWordsOfAChoice() {
        let changed = "Your latest changes are not saved: this CV was changed elsewhere in the app. "
        #expect(english(SaveStatus.conflict.keptWords) == changed + "Open it to choose what to keep.")
        let deleted = "Your latest changes are not saved: this CV was deleted elsewhere in the app. "
        #expect(english(SaveStatus.deletedElsewhere.keptWords) == deleted + "Open it to keep your text as a copy.")
        let full = "Your latest changes are not saved: a section has too many entries. "
        #expect(english(SaveStatus.tooManyEntries(.skills).keptWords) == full + "Open the CV to remove some.")
        for status in [SaveStatus.saving, .saved, .notEnoughContent] {
            #expect(english(status.keptWords) == english(status.words))
        }
    }

    /// How often the value `read` reads changes in a second, after a second to settle: a screen that loads again and
    /// again shows on its status each time.
    private func changesAtRest(of read: @escaping @MainActor () -> Void) async throws -> Int {
        try await Task.sleep(for: .seconds(1))
        let changes = Changes(read)
        try await Task.sleep(for: .seconds(1))
        return changes.count
    }

    private static func identity(_ number: Int) -> String {
        "2B000000-0000-4000-8000-00000000000\(number)"
    }

    /// Runs the body with the folder closed as asked, and opens it again however the body ends.
    private func withPermissions(_ permissions: Int, _ folder: URL, _ body: () async throws -> Void) async throws {
        try permit(permissions, folder)
        defer {
            do {
                try permit(0o700, folder)
            } catch {
                Issue.record(error, "The store's folder stays closed")
            }
        }
        try await body()
    }

    private func permit(_ permissions: Int, _ file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path())
    }

    private func english(_ words: LocalizedStringResource) -> String {
        var words = words
        words.locale = Locale(identifier: "en")
        return String(localized: words)
    }
}

/// Counts the changes of what `read` reads, from the moment it is made.
@MainActor
private final class Changes {
    private(set) var count = 0
    private let read: @MainActor () -> Void

    init(_ read: @escaping @MainActor () -> Void) {
        self.read = read
        watch()
    }

    private func watch() {
        withObservationTracking {
            read()
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.count += 1
                self?.watch()
            }
        }
    }
}
#endif
