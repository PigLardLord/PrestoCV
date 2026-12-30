import Testing
import PrestoCVApplication
import PrestoCVDomain
@testable import PrestoCVPresentation

@MainActor
@Suite("Editor bar title")
struct CVListBarTitleTests {

    /// What the bar reads while the detail holds `start`, its editor open.
    private func title(_ start: EditorStart, by editors: Editing, list: CVListViewModel) async -> String {
        let editor = editors.editor(start)
        await editor.load()
        return list.barTitle(of: start, editor: editor)
    }

    @Test("a CV with no name reads with the bar's word for a new CV while it is a draft, also once it is stored")
    func newCVUsesTheBarWord() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let list = await world.loadedList()
        let editor = editors.editor(.blank)
        await editor.load()

        #expect(list.barTitle(of: nil, editor: editor) == Browsing.barNewCV)
        #expect(list.barTitle(of: .blank, editor: editor) == Browsing.barNewCV)

        editor.type(\.fullName, "Mara Ellison")
        await editor.saveNow()
        await list.load()
        #expect(list.rows.map(\.label) == ["Mara Ellison"])
        #expect(list.barTitle(of: .blank, editor: editor) == Browsing.barNewCV)
    }

    @Test("a new CV given a name reads with it at once, before and after it is stored, and with each later name")
    func newCVReadsWithTheNameItIsGiven() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let list = await world.loadedList()
        let editor = editors.editor(.blank)
        await editor.load()

        editor.type(\.title, "Backend")
        #expect(list.barTitle(of: .blank, editor: editor) == "Backend")

        // A name alone is not enough for the store
        editor.type(\.fullName, "Mara Ellison")
        await editor.saveNow()
        await list.load()
        #expect(list.rows.map(\.label) == ["Backend"])
        #expect(list.barTitle(of: .blank, editor: editor) == "Backend")

        editor.type(\.title, "Platform")
        #expect(list.barTitle(of: .blank, editor: editor) == "Platform")

        editor.type(\.title, "  ")
        #expect(list.barTitle(of: .blank, editor: editor) == Browsing.barNewCV)
    }

    @Test("a new CV stored under a name another CV has reads with the number the list gives it")
    func newCVIsNumberedOnceListed() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        _ = try await world.stored(title: "Backend")
        let list = await world.loadedList()
        let editor = editors.editor(.blank)
        await editor.load()
        editor.type(\.title, "Backend")
        editor.type(\.fullName, "Mara Ellison")
        await editor.saveNow()
        await list.load()

        let own = try #require(editor.storedReference)
        let label = try #require(list.rows.first { $0.reference == own }?.label)
        #expect(list.barTitle(of: .blank, editor: editor) == label)
    }

    @Test("a stored CV reads with the name typed, before the store has it")
    func storedCVReadsWithTheNameTyped() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let start = EditorStart.stored(world.reference(try await world.stored(title: "Backend")))
        let list = await world.loadedList()
        let editor = editors.editor(start)

        #expect(list.barTitle(of: start, editor: editor) == "Backend", "while the CV is read")
        await editor.load()
        editor.type(\.title, "Platform")
        #expect(list.rows.map(\.label) == ["Backend"])
        #expect(list.barTitle(of: start, editor: editor) == "Platform")
    }

    @Test("a CV renamed on its row while it is open reads with the row's name, also after a save, until it is typed")
    func renamedOnItsRow() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let start = EditorStart.stored(world.reference(try await world.stored(title: "Backend")))
        let list = await world.loadedList()
        let editor = editors.editor(start)
        await editor.load()
        editor.type(\.title, "Payments")
        await editor.saveNow()
        #expect(list.rows.map(\.label) == ["Backend"])
        #expect(list.barTitle(of: start, editor: editor) == "Payments", "The list has not read the store again")
        await list.load()

        await list.rename(try #require(editor.storedReference), to: "Platform")
        #expect(list.barTitle(of: start, editor: editor) == "Platform")

        editor.type(\.title, "Mobile")
        #expect(list.barTitle(of: start, editor: editor) == "Mobile")
    }

    @Test("a new CV renamed on its row while it is open reads with the row's name")
    func newCVRenamedOnItsRow() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let list = await world.loadedList()
        let editor = editors.editor(.blank)
        await editor.load()
        editor.type(\.fullName, "Mara Ellison")
        await editor.saveNow()
        await list.load()

        await list.rename(try #require(editor.storedReference), to: "Platform")
        #expect(list.barTitle(of: .blank, editor: editor) == "Platform")
    }

    @Test("a CV with no name reads with the bar's word, and the list keeps its own")
    func untitledUsesTheBarWord() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let cv = try await world.stored(title: "", fullName: "")
        let list = await world.loadedList()

        #expect(await title(.stored(world.reference(cv)), by: editors, list: list) == Browsing.barUntitled)
        #expect(list.rows.first?.label == Browsing.untitled)
    }

    @Test("two CVs with no name are numbered in the bar as the list numbers them, with the bar's word")
    func untitledNumbersLikeTheList() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let first = try await world.stored(title: "", fullName: "")
        let second = try await world.stored(title: "", fullName: "")
        let list = await world.loadedList()

        let cvs = [first, second].map(world.reference)
        var bar: [String] = []
        for cv in cvs { bar.append(await title(.stored(cv), by: editors, list: list)) }
        let listed = list.rows.reduce(into: [CVReference: String]()) { $0[$1.reference] = $1.label }

        #expect(Set(bar).count == 2)
        #expect(bar == cvs.map {
            (listed[$0] ?? "").replacingOccurrences(of: Browsing.untitled, with: Browsing.barUntitled)
        })
        #expect(bar.allSatisfy { $0.hasPrefix(Browsing.barUntitled) })
    }

    @Test("a stored CV the list does not hold reads with the editor's own title")
    func unlistedFallsBack() async throws {
        let editors = Editing()
        let world = Browsing(editing: editors.editing)
        let list = await world.loadedList()
        let cv = try await world.stored(title: "Backend")

        #expect(await title(.stored(world.reference(cv)), by: editors, list: list) == "Backend")
    }
}
