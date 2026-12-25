#if os(iOS)
@testable import PrestoCV
import Testing

/// The fields of the details, one line each, on the page the card opens: Return leads through them in their order.
@MainActor
@Suite("Editor details: Return moves on to the next field", .keyboardToItself)
struct EditorDetailsTests {
    private let fullName = String(localized: "editor.field.fullName")
    private let professionalTitle = String(localized: "editor.field.professionalTitle")

    @Test("Return in the full name moves the cursor to the professional title")
    func returnMovesOn() async throws {
        try await ShellInProcess.show([.foreman], in: .longForm) { app in
            let editor = try await app.openFirst()
            try await app.screen.openDetails(of: editor)
            try app.screen.type("Dario Oak", into: fullName)
            try await app.screen.wait("The name is kept") { editor.content.fullName == "Dario Oak" }
            try app.screen.pressReturn(in: fullName)
            try await app.screen.wait("The cursor moves on") { app.screen.hasTheCursor(professionalTitle) }
            #expect(editor.content.fullName == "Dario Oak")
        }
    }

    /// At this size the field wraps, and Return arrives as a line break in its text.
    @Test("At the largest text Return moves the cursor on and leaves no line break in the name")
    func returnAtTheLargestText() async throws {
        try await ShellInProcess.show([.foreman], in: .longFormAtTheLargestText) { app in
            let editor = try await app.openFirst()
            try await app.screen.openDetails(of: editor)
            try app.screen.type("Dario Oak", into: fullName)
            try await app.screen.wait("The name is kept") { editor.content.fullName == "Dario Oak" }
            try app.screen.typeReturn(into: fullName)
            try await app.screen.wait("The cursor moves on") { app.screen.hasTheCursor(professionalTitle) }
            #expect(editor.content.fullName == "Dario Oak")
            #expect(app.screen.text(in: fullName) == "Dario Oak")
        }
    }

    @Test("The Rename action opens the page of the details with the cursor in the title")
    func renameGoesToTheTitle() async throws {
        try await ShellInProcess.show([.foreman], in: .longForm) { app in
            let title = String(localized: "editor.field.title")
            let editor = try await app.openFirst()
            #expect(app.screen.text(in: title) == nil)
            editor.perform(.rename)
            try await app.screen.wait("The cursor goes to the title") { app.screen.hasTheCursor(title) }
            #expect(editor.showsAPage)
            #expect(editor.fieldToFocus == nil)
        }
    }

    /// Both fields are left in one turn, so that one announcement holds both.
    @Test("Of two fields that cannot be read, VoiceOver tells the first with the status and the second by its note")
    func twoProblemsAreTold() async throws {
        try await ShellInProcess.show([.foreman], in: .longForm) { app in
            let editor = try await app.openFirst()
            editor.content.email = "no address"
            editor.content.website = "no site"
            editor.fieldWasLeft(.email)
            editor.fieldWasLeft(.website)
            let announcement = try #require(editor.announcement)
            let told = announcement.sentences(in: .current).map { String(localized: $0) }
            #expect(announcement.status == .unreadable(.email))
            #expect(told.count > 1)
            #expect(told.first == String(localized: "editor.status.unreadable"))
            #expect(told.last == String(localized: "editor.note.website"))
            #expect(!told.contains(String(localized: "editor.note.email")))
            try await app.screen.wait("The view tells it") { editor.announcement == nil }
        }
    }
}
#endif
