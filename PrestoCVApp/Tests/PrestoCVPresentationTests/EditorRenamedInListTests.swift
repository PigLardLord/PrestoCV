import Testing
import PrestoCVApplication
import PrestoCVDomain
@testable import PrestoCVPresentation

/// A CV open in the editor and renamed on its row in the list beside it.
@MainActor
@Suite("Editor of a CV renamed in the list")
struct EditorRenamedInListTests {
    private let editors = Editing()
    private let world: Browsing

    init() { world = Browsing(editing: editors.editing) }

    /// The list, and beside it the editor open on a stored CV called "Backend".
    private func openBackend() async throws -> (list: CVListViewModel, editor: EditorViewModel, row: CVReference) {
        let cv = try await world.stored(title: "Backend")
        let list = await world.loadedList()
        let editor = await editors.editor(on: cv)
        world.openEditors.all = [editor]
        return (list, editor, world.reference(cv))
    }

    private func stored(_ row: CVReference) async throws -> CV { try await editors.editing.inStore(row.id) }

    @Test("with nothing unsaved, the title field takes the new name, and the next edit is saved and keeps it")
    func nothingUnsaved() async throws {
        let (list, editor, row) = try await openBackend()

        await list.rename(row, to: "Platform")
        #expect(editor.content.title == "Platform")
        #expect(editor.saveStatus == .saved)
        #expect(editors.editing.writeCount == 0, "The rename is stored already")

        editor.type(\.summary, "Builds services")
        await editor.saveNow()
        #expect(editor.saveStatus == .saved)
        let kept = try await stored(row)
        #expect(kept.title == "Platform")
        #expect(kept.personal.summary == "Builds services")
    }

    @Test("another field typed and not stored yet is kept and stored under the new name")
    func anotherFieldUnsaved() async throws {
        let (list, editor, row) = try await openBackend()
        editor.type(\.summary, "Builds services")

        await list.rename(row, to: "Platform")
        #expect(editor.content.title == "Platform")
        #expect(editor.content.summary == "Builds services")
        #expect(editor.saveStatus == .saved)
        let kept = try await stored(row)
        #expect(kept.title == "Platform")
        #expect(kept.personal.summary == "Builds services")
    }

    @Test("a field that cannot be read yet stays as typed")
    func unreadableFieldStays() async throws {
        let (list, editor, row) = try await openBackend()
        editor.type(\.email, "mara@")

        await list.rename(row, to: "Platform")
        #expect(editor.content.title == "Platform")
        #expect(editor.content.email == "mara@")
    }

    @Test("a ready line ticked and not stored yet stays ticked, and is stored under the new name")
    func readyLineUnsaved() async throws {
        let page = try await Page()
        let world = Browsing(editing: page.world.editing)
        let list = await world.loadedList()
        world.openEditors.all = [page.editor]
        await page.page.tick(try page.id("d1"))
        let ticked = page.standings

        await list.rename(world.reference(page.stored), to: "Platform")
        #expect(page.editor.content.title == "Platform")
        #expect(page.standings == ticked)
        let kept = try await page.inStore()
        #expect(kept.title == "Platform")
        #expect(kept.draft == page.editor.shownCV?.draft)
        #expect(kept.sections.latestJobDescription?.contains("Preparazione dei pasti.") == true)
    }

    @Test("a write the rename overtook is made again under the new name, and leaving the editor waits for it")
    func writeInFlight() async throws {
        let (list, editor, row) = try await openBackend()
        await editors.editing.gate.close()
        // The list stores no editor here: only the way out of the editor does
        await world.storedGate.close()
        editor.type(\.summary, "Builds services")
        let leaving = Task { await editor.saveNow() }
        await waitUntil("the write at the store's door") { editors.editing.writeCount == 1 }

        let renaming = Task { await list.rename(row, to: "Platform") }
        await waitUntil("the list to have the new name") { list.rows.map(\.label) == ["Platform"] }
        await editors.editing.gate.open()
        await leaving.value
        #expect(editor.content.title == "Platform")
        #expect(editor.saveStatus == .saved)
        let kept = try await stored(row)
        #expect(kept.title == "Platform")
        #expect(kept.personal.summary == "Builds services")

        await world.storedGate.open()
        await renaming.value
    }

    @Test("a look the store refused because of the rename still shows its conflict")
    func lookInFlight() async throws {
        let (list, editor, row) = try await openBackend()
        await editors.editing.gate.close()
        let look = EditorLook(design: "modern", palette: "forest", fonts: "serif")
        let restyling = Task { await editor.changeLook(to: look, parts: [.design]) }
        await waitUntil("the look at the store's door") { await editors.editing.gate.waiting == 1 }

        let renaming = Task { await list.rename(row, to: "Platform") }
        await waitUntil("the list to have the new name") { list.rows.map(\.label) == ["Platform"] }
        await editors.editing.gate.open()
        await restyling.value
        await renaming.value
        #expect(editor.saveStatus == .conflict)
    }

    @Test("a rename made while a look is being stored is taken once that has ended")
    func waitsForTheLook() async throws {
        let (list, editor, row) = try await openBackend()
        await editors.editing.gate.close()
        editors.editing.restyleErrors.withLock { $0 = [CancellationError()] }
        let look = EditorLook(design: "modern", palette: "forest", fonts: "serif")
        let restyling = Task { await editor.changeLook(to: look, parts: [.design]) }
        await waitUntil("the look at the store's door") { await editors.editing.gate.waiting == 1 }

        let renaming = Task { await list.rename(row, to: "Platform") }
        await waitUntil("the list to have the new name") { list.rows.map(\.label) == ["Platform"] }
        #expect(editor.content.title == "Backend")
        await editors.editing.gate.open()
        await restyling.value
        await renaming.value
        #expect(editor.content.title == "Platform")
        #expect(editor.saveStatus == .saved)
    }

    @Test("a title typed here is not overwritten: the editor shows the conflict, and the store keeps the row's name")
    func titleTypedHere() async throws {
        let (list, editor, row) = try await openBackend()
        editor.type(\.title, "Mobile")

        await list.rename(row, to: "Platform")
        #expect(editor.content.title == "Mobile")
        #expect(editor.saveStatus == .conflict)
        #expect(try await stored(row).title == "Platform")
    }

    @Test("the same title typed here and in the list is no conflict")
    func sameTitleTypedHere() async throws {
        let (list, editor, row) = try await openBackend()
        editor.type(\.title, "Platform")

        await list.rename(row, to: "Platform")
        #expect(editor.content.title == "Platform")
        #expect(editor.saveStatus == .saved)
    }

    @Test("a change of the CV made in another window is not taken with the name: the next edit shows the conflict")
    func changedInAnotherWindowToo() async throws {
        let (list, editor, row) = try await openBackend()
        try await editors.editing.otherWindowSaves(try await stored(row), fullName: "Mara E.")
        await list.load()

        await list.rename(row, to: "Platform")
        editor.type(\.summary, "Builds services")
        await editor.saveNow()
        #expect(editor.saveStatus == .conflict)
        #expect(try await stored(row).personal.fullName == "Mara E.")
    }

    @Test("a CV that began as a draft takes the new name, and its next edit is saved")
    func beganAsADraft() async throws {
        let list = await world.loadedList()
        let editor = editors.editor(.blank)
        await editor.load()
        world.openEditors.all = [editor]
        editor.type(\.fullName, "Mara Ellison")
        await editor.saveNow()
        await list.load()
        let row = try #require(editor.storedReference)

        await list.rename(row, to: "Platform")
        #expect(editor.content.title == "Platform")

        editor.type(\.summary, "Builds services")
        await editor.saveNow()
        #expect(editor.saveStatus == .saved)
        let kept = try await stored(row)
        #expect(kept.title == "Platform")
        #expect(kept.personal.summary == "Builds services")
    }

    @Test("two renames in a row leave the last name, with an edit between them stored")
    func twoRenames() async throws {
        let (list, editor, row) = try await openBackend()

        await list.rename(row, to: "Platform")
        editor.type(\.summary, "Builds services")
        await editor.saveNow()
        await list.load()
        await list.rename(row, to: "Payments")
        await list.rename(row, to: "Mobile")
        #expect(editor.content.title == "Mobile")

        editor.type(\.location, "Turin")
        await editor.saveNow()
        #expect(editor.saveStatus == .saved)
        let kept = try await stored(row)
        #expect(kept.title == "Mobile")
        #expect(kept.personal.summary == "Builds services")
        #expect(kept.personal.location == "Turin")
    }

    @Test("the editor of another CV is left as it is")
    func anotherCV() async throws {
        let (list, editor, _) = try await openBackend()
        let other = try await world.stored(title: "Teaching")
        await list.load()

        await list.rename(world.reference(other), to: "Platform")
        #expect(editor.content.title == "Backend")
    }
}

private extension CVSections {
    var latestJobDescription: String? { experiences.first { $0.id == latestJob }?.description }
}
