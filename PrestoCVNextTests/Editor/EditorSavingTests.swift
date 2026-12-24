#if os(iOS)
import PrestoCVPresentation
import Testing
import UIKit

/// What becomes of the text typed in the editor: stored, refused by a store that fails, or caught by a change made in
/// another window. Each outcome is read where the person reads it, on the screen, and in the store's own copy.
@MainActor
@Suite("Editor: the text typed is stored, or the screen says why not and keeps it", .keyboardToItself)
struct EditorSavingTests {
    private let titleField = String(localized: "editor.field.title")
    private let saved = String(localized: "editor.status.saved")
    private let retry = String(localized: "editor.action.retry")
    private let copyTitle = String(localized: "list.copy.title \("Site Foreman Lead")")

    @Test("A title typed is saved by itself and names the CV in the bar, in the list and in the store")
    func typedTitleIsStored() async throws {
        try await ShellInProcess.show([.foreman, .surveyor], arguments: ["-PrestoCVNextAutosavePause", "1"]) { app in
            let editor = try await app.openFirst()
            try await app.screen.openDetails(of: editor)
            #expect(app.screen.text(in: titleField) == "Site Foreman")
            #expect(app.screen.text(in: String(localized: "editor.field.email")) == "dario.venn@example.com")

            try app.screen.type("Site Foreman Lead", into: titleField)
            try await app.screen.wait("The text is not stored yet") { editor.saveStatus == .pending }
            try await app.screen.waitToRead(String(localized: "editor.status.pending"))
            try await app.screen.waitToRead(saved)

            try await app.screen.leaveDetails(of: editor)
            #expect(app.shell.deselect() == .left)
            try await app.screen.wait(for: "Site Foreman Lead")
            #expect(try await app.stored("Site Foreman Lead").content.fullName == "Dario Venn")
        }
    }

    @Test("Every personal detail typed reaches the store in its own field")
    func detailsAreStored() async throws {
        let typed = [
            ("editor.field.fullName", "Dario Venn Orsini"), ("editor.field.professionalTitle", "Foreman"),
            ("editor.field.email", "orsini@example.com"), ("editor.field.phone", "+49 30 1112223"),
            ("editor.field.location", "Leipzig"), ("editor.field.website", "https://example.com/orsini"),
        ].map { (String(localized: String.LocalizationValue($0.0)), $0.1) }
        try await ShellInProcess.show([.foreman]) { app in
            let editor = try await app.openFirst()
            try await app.screen.openDetails(of: editor)
            for (field, text) in typed { try app.screen.type(text, into: field) }
            try await app.screen.leaveDetails(of: editor)
            // The summary has its own section in the form
            try app.screen.type("Runs crews of twelve.", into: String(localized: "editor.field.summary"))
            await editor.saveNow()

            let content = try await app.stored("Site Foreman").content
            #expect([
                content.fullName, content.professionalTitle, content.email, content.phone, content.location,
                content.website,
            ] == typed.map { $0.1 })
            #expect(content.summary == "Runs crews of twelve.")
        }
    }

    @Test("An address that cannot be read is named under its field once the field is left, and goes once it is right")
    func unreadableEmailIsNoted() async throws {
        let email = String(localized: "editor.field.email")
        let note = String(localized: "editor.note.email")
        try await ShellInProcess.show([.foreman]) { app in
            let editor = try await app.openFirst()
            try await app.screen.openDetails(of: editor)
            try app.screen.type("dario.venn", into: email)
            try await app.screen.wait("The address is taken") { editor.content.email == "dario.venn" }
            try await app.screen.stays("No note while the field is typed in") { !app.screen.notes.contains(note) }
            try await app.screen.leaveTheField()
            try await app.screen.waitForNote(note)
            await editor.saveNow()
            try await app.screen.waitToRead(String(localized: "editor.status.unreadable"))

            try app.screen.type("dario@example.com", into: email)
            try await app.screen.leaveTheField()
            try await app.screen.wait("The note goes") { !app.screen.notes.contains(note) }
        }
    }

    @Test("A save that fails says so and keeps the text, and Try again stores it")
    func failedSaveIsTriedAgain() async throws {
        try await savingOnlyWhenAsked { app in
            try await app.refusingWrites {
                let editor = try await app.openFirst()
                try await app.screen.openDetails(of: editor)
                try app.screen.type("Site Foreman Lead", into: titleField)
                await editor.saveNow()
                try await app.screen.waitToRead(String(localized: "editor.status.failed"))
                #expect(app.screen.text(in: titleField) == "Site Foreman Lead")
                try await app.screen.leaveDetails(of: editor)
                try await app.screen.waitToRead(String(localized: "editor.notice.failed"))
            }

            try app.screen.tap(retry)
            try await app.screen.waitToRead(saved)
            #expect(!app.screen.shows(retry))
            #expect(try await app.stored("Site Foreman Lead").content.title == "Site Foreman Lead")
        }
    }

    @Test("Left before its save, a CV the store refuses stays on offer in the list, and Try again there stores it")
    func editorLeftUnsavedIsTriedAgainFromTheList() async throws {
        try await savingOnlyWhenAsked { app in
            try await app.refusingWrites { try await leaveUnsaved(app) }
            try app.screen.tap(String(localized: "list.kept.retry.label \("Site Foreman")"))
            try await app.screen.wait("Nothing is kept") { app.shell.keptEditors.isEmpty }
            try await app.screen.wait("The notice goes") { !app.screen.reads(String(localized: "list.kept.failed")) }
            #expect(try await app.stored("Site Foreman Lead").content.title == "Site Foreman Lead")
        }
    }

    @Test("Opened again from the list, a CV the store keeps refusing still holds the text typed and says why")
    func editorLeftUnsavedIsOpenedAgain() async throws {
        try await savingOnlyWhenAsked { app in
            try await app.refusingWrites {
                try await leaveUnsaved(app)
                try app.screen.tap(String(localized: "list.kept.open.label \("Site Foreman")"))
                let editor = try await app.openEditor()
                try await app.screen.openDetails(of: editor)
                #expect(app.screen.text(in: titleField) == "Site Foreman Lead")
                try await app.screen.leaveDetails(of: editor)
                try await app.screen.waitToRead(String(localized: "editor.notice.failed"))
            }
        }
    }

    @Test("A new CV the store refuses is kept above the list under the title typed, and Try again there stores it")
    func newCVLeftUnsavedIsTriedAgainFromTheList() async throws {
        try await savingOnlyWhenAsked { app in
            try await app.refusingWrites {
                #expect(app.shell.open(.blank) == .left)
                let editor = try await app.openEditor()
                try await app.screen.openDetails(of: editor)
                try app.screen.type("Night Supervisor", into: titleField)
                // A title alone is not a CV yet, and nothing is kept of it: a name makes it one.
                try app.screen.type("Dario Oak", into: String(localized: "editor.field.fullName"))
                try await app.screen.leaveDetails(of: editor)
                #expect(app.shell.deselect() == .left)
                try await app.screen.waitToRead(String(localized: "list.kept.failed"))
            }

            try app.screen.tap(String(localized: "list.kept.retry.label \("Night Supervisor")"))
            try await app.waitForList(["Site Foreman", "Night Supervisor"])
            try await app.screen.wait("The notice goes") { !app.screen.reads(String(localized: "list.kept.failed")) }
            #expect(try await app.stored("Night Supervisor").content.fullName == "Dario Oak")
        }
    }

    @Test("Changed in another window: Reload shows the stored version and drops the text typed here")
    func conflictReloads() async throws {
        try await blocked(by: "conflict", saying: "editor.status.conflict") { app in
            try await app.screen.waitToRead(String(localized: "editor.notice.conflict"))
            try app.screen.tap(String(localized: "editor.action.reload"))
            try await app.screen.waitToRead(saved)
            try await checkTitle("Site Foreman", in: app)
            try await app.waitForList(["Site Foreman"])
        }
    }

    @Test("Changed in another window: Save as a copy keeps both versions, and the editor goes on with the copy")
    func conflictIsKeptAsACopy() async throws {
        try await blocked(by: "conflict", saying: "editor.status.conflict") { app in
            try await checkButtons(["editor.action.reload", "editor.action.saveAsCopy"], on: app.screen)
            // Rows read before the copy was made would close its editor (issue 890).
            try await app.waitForList(["Site Foreman"])
            try app.screen.tap(String(localized: "editor.action.saveAsCopy"))
            try await app.screen.wait("The editor holds the copy") { app.shell.editor?.content.title == copyTitle }
            try await app.screen.waitToRead(saved)
            try await checkTitle(copyTitle, in: app)
            try await app.waitForList(["Site Foreman", copyTitle])
        }
    }

    @Test("Deleted in another window: Discard closes the editor and stores nothing")
    func deletedElsewhereIsDiscarded() async throws {
        try await blocked(by: "deleted", saying: "editor.status.deletedElsewhere") { app in
            try await app.screen.waitToRead(String(localized: "editor.notice.deletedElsewhere"))
            let card = try ScreenInProcess.card(of: #require(app.shell.editor))
            #expect(app.screen.shows(card))
            try app.screen.tap(String(localized: "editor.action.discard"))
            try await app.screen.wait("The editor closes") { app.shell.editor == nil }
            try await app.screen.wait("The form goes") { !app.screen.shows(card) }
            try await app.waitForList([])
        }
    }

    @Test("Deleted in another window: Save as a copy brings the text back as a CV")
    func deletedElsewhereIsKeptAsACopy() async throws {
        try await blocked(by: "deleted", saying: "editor.status.deletedElsewhere") { app in
            try await app.waitForList([])
            try await checkButtons(["editor.action.discard", "editor.action.saveAsCopy"], on: app.screen)
            try app.screen.tap(String(localized: "editor.action.saveAsCopy"))
            try await app.screen.wait("The editor holds the copy") { app.shell.editor?.content.title == copyTitle }
            try await app.screen.waitToRead(saved)
            try await checkTitle(copyTitle, in: app)
            #expect(try await app.stored(copyTitle).content.fullName == "Dario Venn")
            #expect(app.list.rows.count == 1)
        }
    }

    @Test("A text too long to store is named by its field, and shortened it is saved")
    func tooLongTextIsNamed() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            let editor = try await app.openFirst()
            editor.content.summary = String(repeating: "a", count: 10_001)
            await editor.saveNow()
            let summary = String(localized: "editor.field.summary")
            try await app.screen.waitToRead(String(localized: "editor.notice.textTooLong.named \(summary)"))
            try await app.screen.waitToRead(String(localized: "editor.status.textTooLong"))

            try app.screen.type("Runs crews of twelve.", into: summary)
            await editor.saveNow()
            try await app.screen.waitToRead(saved)
            #expect(try await app.stored("Site Foreman").content.summary == "Runs crews of twelve.")
        }
    }

    @Test("A CV that is no longer there says so when it is opened, and Close goes back to the list")
    func missingCVIsSaid() async throws {
        try await ShellInProcess.show([.foreman, .surveyor]) { app in
            try await app.screen.wait("The list shows both") { app.list.rows.count == 2 }
            let gone = try #require(app.list.rows.first).reference
            await app.list.delete(gone)
            try await app.waitForList(["Land Surveyor"])
            _ = app.shell.open(.stored(gone))
            try await app.screen.waitToRead(String(localized: "editor.missing.title"))
            #expect(app.screen.reads(String(localized: "editor.missing.message")))
            try app.screen.tap(String(localized: "editor.action.close"))
            try await app.screen.wait("The editor closes") { app.shell.editor == nil }
            try await app.screen.wait(for: "Land Surveyor")
        }
    }

    @Test("At the largest text a save that fails still says so, and Try again stores the text")
    func failedSaveAtTheLargestText() async throws {
        try await savingOnlyWhenAsked(in: .phoneAtTheLargestText) { app in
            try await app.refusingWrites {
                let editor = try await app.openFirst()
                try await app.screen.openDetails(of: editor)
                try app.screen.type("Site Foreman Lead", into: titleField)
                await editor.saveNow()
                try await app.screen.leaveDetails(of: editor)
                try await app.screen.waitToRead(String(localized: "editor.notice.failed"))
            }
            try app.screen.tap(retry)
            try await app.screen.waitToRead(saved)
            #expect(try await app.stored("Site Foreman Lead").content.title == "Site Foreman Lead")
        }
    }

    @Test("A CV whose file cannot be read says so, and Try again opens it once it can")
    func unreadableCVIsTriedAgain() async throws {
        let storage = "locked-\(UUID().uuidString)"
        try await ShellInProcess.show([.foreman], storage: storage) { app in
            try await app.waitForList(["Site Foreman"])
            let row = try #require(app.list.rows.first)
            let store = ShellInProcess.storeFolder(of: storage).path()
            let files = FileManager.default
            try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store)
            defer {
                do {
                    try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: store)
                } catch {
                    Issue.record(error)
                }
            }
            _ = app.shell.open(.stored(row.reference))
            try await app.screen.waitToRead(String(localized: "editor.failed.title"))
            #expect(app.screen.reads(String(localized: "editor.failed.message")))

            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: store)
            try app.screen.tap(retry)
            _ = try await app.openEditor()
            try await checkTitle("Site Foreman", in: app)
        }
    }

    /// The app with the foreman's CV on a store that can refuse writes, and a pause too long for a save to run by
    /// itself: only leaving the editor, Try again and the test save.
    private func savingOnlyWhenAsked(
        in shape: ScreenShape = .phone, _ body: (ShellInProcess) async throws -> Void
    ) async throws {
        try await ShellInProcess.show(
            [.foreman], storage: "refusing-\(UUID().uuidString)", arguments: ["-PrestoCVNextAutosavePause", "60"],
            in: shape, body)
    }

    /// Types a title in the foreman's CV and leaves the editor before its save, until the list says the changes are
    /// not saved.
    private func leaveUnsaved(_ app: ShellInProcess) async throws {
        let editor = try await app.openFirst()
        try await app.screen.openDetails(of: editor)
        try app.screen.type("Site Foreman Lead", into: titleField)
        try await app.screen.leaveDetails(of: editor)
        #expect(app.shell.deselect() == .left)
        try await app.screen.waitToRead(String(localized: "list.kept.failed"))
    }

    /// The title on the page of the details is `title`; the page is closed again.
    private func checkTitle(
        _ title: String, in app: ShellInProcess, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let editor = try #require(app.shell.editor, sourceLocation: sourceLocation)
        try await app.screen.openDetails(of: editor, sourceLocation: sourceLocation)
        #expect(app.screen.text(in: titleField) == title, sourceLocation: sourceLocation)
        try await app.screen.leaveDetails(of: editor, sourceLocation: sourceLocation)
    }

    /// The buttons of a notice are there and tall enough to tap.
    private func checkButtons(
        _ keys: [String.LocalizationValue], on screen: ScreenInProcess,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        for key in keys {
            let name = String(localized: key)
            try await screen.wait(for: name, sourceLocation: sourceLocation)
            // A frame comes as a float: 44 points read 43.99…
            #expect(
                screen.frame(of: name).height > 43.99, "\(name) is tall enough to tap: \(screen.frame(of: name))",
                sourceLocation: sourceLocation)
        }
    }

    /// Opens the foreman's CV, types at the end of its title, and runs `body` once the change another window made to
    /// the stored CV has stopped the save, with the text typed still on the page and the form in front again.
    private func blocked(
        by change: String, saying status: String.LocalizationValue, _ body: (ShellInProcess) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([.foreman], arguments: ["-PrestoCVNextOtherWindow", change]) { app in
            let editor = try await app.openFirst()
            try await app.screen.openDetails(of: editor)
            try app.screen.type("Site Foreman Lead", into: titleField)
            await editor.saveNow()
            try await app.screen.waitToRead(String(localized: status))
            #expect(app.screen.text(in: titleField) == "Site Foreman Lead")
            try await app.screen.leaveDetails(of: editor)
            try await body(app)
        }
    }
}
#endif
