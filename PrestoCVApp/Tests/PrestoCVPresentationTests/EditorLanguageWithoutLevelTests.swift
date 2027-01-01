import Foundation
import Testing
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation

/// The editor keeps a language the person gave no level (ADR 0052): "Not set" is a choice, not an error, on every path
/// that stores the form.
@MainActor
@Suite("#1043 · the editor stores a language with no level")
struct EditorLanguageWithoutLevelTests {
    /// A CV in the store with two languages, English with no level.
    private func stored(_ world: Editing) async throws -> CV {
        try await world.editing.store.create(CV(
            id: world.editing.ids.next(), personal: PersonalDetails(fullName: "Mara Ellison"),
            sections: CVSections(languages: [LanguageSkill(language: "Italian", proficiency: .native),
                                             LanguageSkill(language: "English")])))
    }

    @Test("a language typed with no level is saved with its name, then with the level once one is picked")
    func typedWithoutLevel() async throws {
        let world = Editing()
        let cv = try await world.storedCV()
        let editor = await world.editor(on: cv)
        editor.addRow(to: .languages)
        editor.content.languages[0].language = "English"
        await world.passThePause(thenWrites: 1)
        await waitUntil("the name stored") { editor.saveStatus == .saved }

        #expect(editor.problems.isEmpty)
        let named = try await world.editing.inStore(cv.id).sections.languages
        #expect(named.map(\.language) == ["English"] && named.map(\.proficiency) == [nil])

        editor.content.languages[0].proficiency = "b2"
        await world.passThePause(thenWrites: 2)
        await waitUntil("the level stored") { editor.saveStatus == .saved }
        let levelled = try await world.editing.inStore(cv.id).sections.languages
        #expect(levelled.map(\.proficiency) == [.b2] && levelled.map(\.id) == named.map(\.id))
    }

    @Test("a level set back to none is saved as none, and the language stays with its id")
    func levelTakenAway() async throws {
        let world = Editing()
        let cv = try await stored(world)
        let editor = await world.editor(on: cv)
        editor.content.languages[0].proficiency = ""
        await world.passThePause(thenWrites: 1)
        await waitUntil("the change stored") { editor.saveStatus == .saved }

        let languages = try await world.editing.inStore(cv.id).sections.languages
        #expect(languages.map(\.language) == ["Italian", "English"] && languages.map(\.proficiency) == [nil, nil])
        #expect(languages.map(\.id) == cv.sections.languages.map(\.id))
    }

    @Test("an edit elsewhere in the form keeps the language as it was, and so does the CV given to the export")
    func otherEditsKeepIt() async throws {
        let world = Editing()
        let cv = try await stored(world)
        let editor = await world.editor(on: cv)
        #expect(editor.saveStatus == .saved && editor.problems.isEmpty)
        #expect(editor.exportSnapshot()?.cv.sections == cv.sections)

        editor.type(\.fullName, "Mara Ellison-Renn")
        await world.passThePause(thenWrites: 1)
        await waitUntil("the change stored") { editor.saveStatus == .saved }

        #expect(try await world.editing.inStore(cv.id).sections == cv.sections)
    }

    @Test("after a conflict the copy carries the language, and a reload shows it as the other window left it")
    func conflictKeepsIt() async throws {
        let world = Editing()
        let cv = try await stored(world)
        let editor = await world.editor(on: cv)
        try await world.editing.otherWindowSaves(cv, fullName: "Tobias Renn")
        editor.type(\.fullName, "Mara Ellison-Renn")
        await editor.saveNow()
        #expect(editor.saveStatus == .conflict)

        await editor.saveAsCopy()

        let stored = try await world.editing.store.list().cvs
        #expect(stored.count == 2)
        #expect(stored.allSatisfy { $0.sections == cv.sections })
        let reopened = await world.editor(on: cv)
        #expect(reopened.content.languages.map(\.language) == ["Italian", "English"])
        #expect(reopened.content.languages.map(\.proficiency) == ["native", ""])
    }
}
