import Testing
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// "Esporta PDF" on the card of the list opens the CV, then its export (#694): the sheet opens once the editor has read
/// the CV, one sheet at a time; an editor that cannot be left keeps the person in it and nothing is exported, and
/// anything opened meanwhile, or a CV that could not be read, drops the export that waited.
@MainActor
@Suite("Shell: open, then export")
struct ShellOpenThenExportTests {

    @Test("the CV opens, and its export sheet opens once the editor has read it")
    func opensThenExports() async throws {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let shell = world.shell(exports: exports)

        let verdict = shell.openThenExport(CVReference(id: cv.id))

        #expect(verdict == .left)
        #expect(shell.selection == CVReference(id: cv.id))
        #expect(shell.exportSheet == nil, "the editor has not read the CV yet")
        await shell.editor?.load()
        await waitUntil("the sheet opens") { shell.exportSheet != nil }
        #expect(exports.made == 1)
        #expect(shell.exportSheet?.status == .exporting, "the sheet's export starts, as Export in the editor starts it")
    }

    @Test("two taps before the editor has read the CV open one sheet")
    func twoTapsOneSheet() async throws {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let shell = world.shell(exports: exports)

        shell.openThenExport(CVReference(id: cv.id))
        let editor = try #require(shell.editor)
        shell.openThenExport(CVReference(id: cv.id))
        await editor.load()
        await waitUntil("the sheet opens") { shell.exportSheet != nil }
        await settle()

        #expect(shell.editor === editor, "the same CV keeps its editor")
        #expect(exports.made == 1, "one sheet was made")
    }

    @Test("the CV that is open already exports at once")
    func theOpenCVExportsAtOnce() async throws {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let shell = world.shell(exports: exports)
        shell.open(.stored(CVReference(id: cv.id)))
        await shell.editor?.load()

        shell.openThenExport(CVReference(id: cv.id))

        #expect(shell.exportSheet != nil)
        #expect(exports.made == 1)
    }

    @Test("while the open CV cannot be left, the other CV does not open and nothing is exported")
    func aBlockedEditorExportsNothing() async throws {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let other = try await world.editing.stored(title: "Teaching roles", fullName: "Tobias Renn", language: "en")
        let shell = world.shell(exports: exports)
        shell.open(.stored(CVReference(id: cv.id)))
        let editor = try #require(shell.editor)
        await editor.load()
        try await world.editing.otherWindowSaves(cv, fullName: "Tobias Renn")
        editor.type(\.fullName, "Mara Ellison-Renn")
        await editor.saveNow()
        #expect(editor.saveStatus == .conflict)

        let verdict = shell.openThenExport(CVReference(id: other.id))

        #expect(verdict == .stayed(.conflict))
        #expect(shell.editor === editor)
        await settle()
        #expect(shell.exportSheet == nil, "neither CV is exported")
        #expect(exports.made == 0)
    }

    @Test("a CV that could not be read drops the export: reading it again later opens no sheet")
    func aFailedReadDropsTheExport() async throws {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let shell = world.shell(exports: exports)
        world.editing.loadErrors.withLock { $0 = [.unavailable] }

        shell.openThenExport(CVReference(id: cv.id))
        let editor = try #require(shell.editor)
        await editor.load()
        #expect(editor.opening == .failed)
        await settle()
        // Try again, a while after the failure
        await editor.load()
        #expect(editor.opening == .open)
        await settle()

        #expect(shell.exportSheet == nil, "the person asked to read the CV again, not to export it")
        #expect(exports.made == 0)
    }

    @Test("a CV that is gone drops the export")
    func aMissingCVDropsTheExport() async throws {
        let world = Editing()
        let exports = ShellExports()
        let shell = world.shell(exports: exports)

        shell.openThenExport(CVReference(id: world.editing.ids.next()))
        let editor = try #require(shell.editor)
        await editor.load()
        await settle()

        #expect(editor.opening == .missing)
        #expect(shell.exportSheet == nil)
        #expect(exports.made == 0)
    }

    @Test("going back, or opening another CV, before the editor has read the CV drops the export that waited")
    func leavingDropsTheExport() async throws {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let other = try await world.editing.stored(title: "Teaching roles", fullName: "Tobias Renn", language: "en")
        let shell = world.shell(exports: exports)

        shell.openThenExport(CVReference(id: cv.id))
        let left = try #require(shell.editor)
        shell.deselect()
        await left.load()
        await settle()
        #expect(shell.exportSheet == nil, "the person went back")

        // A CV whose editor has not read it: the first one's editor was taken back already read
        let third = try await world.editing.stored(title: "Design roles", fullName: "Ines Vidal", language: "es")
        shell.openThenExport(CVReference(id: third.id))
        let waiting = try #require(shell.editor)
        shell.open(.stored(CVReference(id: other.id)))
        await waiting.load()
        await shell.editor?.load()
        await settle()
        #expect(shell.exportSheet == nil, "another CV opened: it was not asked to export")
        #expect(exports.made == 0)
    }
}
