#if os(iOS)
import Testing

/// The fields of the details, one line each: Return leads through them in the order of the form.
@MainActor
@Suite("Editor details: Return moves on to the next field", .keyboardToItself)
struct EditorDetailsTests {
    private let fullName = String(localized: "editor.field.fullName")
    private let professionalTitle = String(localized: "editor.field.professionalTitle")

    @Test("Return in the full name moves the cursor to the professional title")
    func returnMovesOn() async throws {
        try await ShellInProcess.show([.foreman], in: .longForm) { app in
            let editor = try await app.openFirst()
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
            try app.screen.type("Dario Oak", into: fullName)
            try await app.screen.wait("The name is kept") { editor.content.fullName == "Dario Oak" }
            try app.screen.typeReturn(into: fullName)
            try await app.screen.wait("The cursor moves on") { app.screen.hasTheCursor(professionalTitle) }
            #expect(editor.content.fullName == "Dario Oak")
            #expect(app.screen.text(in: fullName) == "Dario Oak")
        }
    }
}
#endif
