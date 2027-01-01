import Foundation
import Testing
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation

/// The ids of the entries of the form's jobs.
@MainActor
private func jobIDs(_ editor: EditorViewModel) -> [Int?] { editor.content.experiences.map(\.entryID?.number) }

/// `places` marked as imported.
private func imported(_ places: [ValuePlace]) -> [ValuePlace: ValueOrigin] {
    Dictionary(uniqueKeysWithValues: places.map { ($0, .imported) })
}

/// The CV the autosave took to the store last.
private func lastWritten(_ world: Editing) throws -> CV { try #require(world.editing.writes.withLock { $0.last }) }

@MainActor
@Suite("ADR 0045 · the editor keeps the id of each entry")
struct EditorEntryIdentityTests {
    /// A CV in the store with two imported jobs, numbered 1 and 2: the first with its role, company and location marked
    /// as imported, the second with its role.
    private func storedImport(_ world: Editing) async throws -> CV {
        var cv = CV(id: world.editing.ids.next(), personal: PersonalDetails(fullName: "Mara Ellison"),
                    sections: CVSections(experiences: [Experience(role: "Engineer", company: "Acme", location: "Turin"),
                                                       Experience(role: "Tutor", company: "Home")]))
        let s = cv.sections
        let marked = [s.place(.experienceRole, at: 0), s.place(.experienceCompany, at: 0),
                      s.place(.experienceLocation, at: 0), s.place(.experienceRole, at: 1)]
        try cv.setDraft(DraftBlock(origins: imported(marked), notPlaced: []))
        return try await world.editing.store.create(cv)
    }

    @Test("an edit of one field of an imported job keeps the marks of the job's other fields, in what the store gets (#535)")
    func editKeepsTheOtherMarks() async throws {
        let world = Editing()
        let stored = try await storedImport(world)
        let editor = await world.editor(on: stored)

        editor.content.experiences[0].role = "Senior Engineer"
        await world.passThePause(thenWrites: 1)

        let s = stored.sections
        let marks = imported([s.place(.experienceCompany, at: 0), s.place(.experienceLocation, at: 0),
                              s.place(.experienceRole, at: 1)])
        #expect(try lastWritten(world).draft?.origins == marks)
        await waitUntil("the write stored") { (try? await world.editing.inStore(stored.id).revision) == 2 }
        #expect(try await world.editing.inStore(stored.id).draft?.origins == marks)
    }

    @Test("a value changed and typed back before the write stays unmarked: the write carries no mark the form dropped")
    func valueTypedBackStaysUnmarked() async throws {
        let world = Editing()
        let stored = try await storedImport(world)
        let editor = await world.editor(on: stored)

        editor.content.experiences[0].role = "Senior Engineer"
        editor.content.experiences[0].role = "Engineer"
        editor.content.title = "Applications"
        await world.passThePause(thenWrites: 1)

        let s = stored.sections
        let marks = imported([s.place(.experienceCompany, at: 0), s.place(.experienceLocation, at: 0),
                              s.place(.experienceRole, at: 1)])
        #expect(try lastWritten(world).draft?.origins == marks)
    }

    @Test("a copy saved after a conflict carries no mark the person dropped, even on a value typed back since the save")
    func copyCarriesNoDroppedMark() async throws {
        let world = Editing()
        let stored = try await storedImport(world)
        let editor = await world.editor(on: stored)
        editor.content.experiences[0].role = "Lead"
        await editor.saveNow()
        editor.content.experiences[0].role = "Engineer"
        try await world.editing.otherWindowSaves(stored, fullName: "Tobias Renn")
        editor.type(\.fullName, "Mara Ellison-Renn")
        await editor.saveNow()
        #expect(editor.saveStatus == .conflict)

        await editor.saveAsCopy()

        let copy = try #require(world.editing.copies.withLock { $0.first })
        #expect(copy.sections.experiences.map(\.role) == ["Engineer", "Tutor"])
        let s = stored.sections
        let marks = imported([s.place(.experienceCompany, at: 0), s.place(.experienceLocation, at: 0),
                              s.place(.experienceRole, at: 1)])
        #expect(copy.draft?.origins == marks)
    }

    @Test("a new row gets an id no entry had, and keeps it while rows are added, moved and edited around it")
    func newRowKeepsItsID() async throws {
        let world = Editing()
        let editor = await world.editor(on: try await storedImport(world))
        #expect(jobIDs(editor) == [1, 2])

        editor.addRow(to: .experiences)
        editor.content.experiences[0].role = "Lead"
        editor.addRow(to: .experiences)
        editor.content.experiences[0].role = "Head"
        editor.moveRow(in: .experiences, id: editor.content.experiences[0].id, by: 1)

        #expect(editor.content.experiences.map(\.role) == ["Lead", "Head", "Engineer", "Tutor"])
        #expect(jobIDs(editor) == [3, 4, 1, 2])
        await world.passThePause(thenWrites: 1)
        #expect(try lastWritten(world).sections.experiences.map(\.id?.number) == [3, 4, 1, 2])
    }

    @Test("the id of a row the person removed is never given to a row added after it")
    func removedIDIsNotGivenAgain() async throws {
        let world = Editing()
        let editor = await world.editor(on: try await storedImport(world))
        editor.addRow(to: .experiences)
        #expect(jobIDs(editor) == [3, 1, 2])

        editor.removeRow(in: .experiences, id: editor.content.experiences[0].id)
        editor.addRow(to: .experiences)

        #expect(jobIDs(editor) == [4, 1, 2])
    }

    @Test("a copy of a row gets an id of its own and no mark; the row copied keeps its id and its marks")
    func copyGetsItsOwnID() async throws {
        let world = Editing()
        let stored = try await storedImport(world)
        let editor = await world.editor(on: stored)

        var content = editor.content
        content.experiences.append(content.experiences[0])
        editor.content = content

        #expect(jobIDs(editor) == [1, 2, 3])
        await world.passThePause(thenWrites: 1)
        let written = try lastWritten(world)
        #expect(written.sections.experiences.map(\.id?.number) == [1, 2, 3])
        #expect(written.draft == stored.draft)
    }

    @Test("a row whose language has no level the CV knows is left out of the CV, and comes back with its id once it has one")
    func rowLeftOutKeepsItsID() async throws {
        let world = Editing()
        let editor = await world.editor(on: try await storedImport(world))
        editor.addRow(to: .languages)
        editor.content.languages[0].language = "Italian"
        editor.content.languages[0].proficiency = "z9"
        editor.content.title = "Applications"
        await world.passThePause(thenWrites: 1)
        #expect(try lastWritten(world).sections.languages.isEmpty)
        #expect(editor.content.languages.map(\.entryID?.number) == [3])

        editor.content.languages[0].proficiency = "native"

        #expect(editor.content.languages.map(\.entryID?.number) == [3])
        await world.passThePause(thenWrites: 2)
        #expect(try lastWritten(world).sections.languages.map(\.id?.number) == [3])
    }
}
