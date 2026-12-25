import Testing
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The page beside the form on a wide screen (#703): the shell shows it where there is room, it follows what is typed
/// after a pause, and Export sends its PDF at once.
@MainActor
@Suite("Live preview")
struct LivePreviewTests {

    /// A shell with room for the page, over a stored CV its editor has read, and the page's first PDF made.
    private struct Open {
        let world: Editing
        let exports: ShellExports
        let shell: ShellNavigationModel
        let editor: EditorViewModel
        let preview: LivePreviewViewModel
    }

    private func open(makesThePDF: Bool = true) async throws -> Open {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let shell = world.shell(exports: exports)
        shell.previewRoomChanged(to: true)
        shell.open(.stored(CVReference(id: cv.id)))
        let editor = try #require(shell.editor)
        #expect(shell.preview == nil, "the editor has not read the CV yet")
        await editor.load()
        await waitUntil("the page shows") { shell.preview != nil }
        let preview = try #require(shell.preview)
        if makesThePDF {
            exports.clock.advance(by: SheetWorld.pause)
            await waitUntil("the first PDF") { preview.sheet.document != nil }
        }
        return Open(world: world, exports: exports, shell: shell, editor: editor, preview: preview)
    }

    /// Moves the clock past the pause after typing, then past the pause of the export it starts.
    private func passBothPauses(_ open: Open) async {
        open.exports.clock.advance(by: ShellExports.previewPause)
        await waitUntil("the page is made again") { open.preview.sheet.status == .exporting }
        open.exports.clock.advance(by: SheetWorld.pause)
    }

    @Test("the page shows the CV once its editor has read it, and only where there is room")
    func showsWhereThereIsRoom() async throws {
        let open = try await open()
        #expect(open.exports.exporter.calls == 1)

        open.shell.previewRoomChanged(to: false)
        #expect(open.shell.preview == nil, "a narrow window has no page")
        #expect(open.preview.sheet.document == nil, "its PDF is dropped")

        open.shell.previewRoomChanged(to: true)
        #expect(open.shell.preview != nil, "the page is back at once: the CV is read")
    }

    @Test("a burst of typing makes one PDF, of the form as it stands after the pause, saved or not")
    func aBurstMakesOnePDF() async throws {
        let open = try await open()
        for name in ["Mara E", "Mara Ell", "Mara Ellison-Renn"] {
            open.editor.type(\.fullName, name)
            open.preview.contentChanged()
            open.exports.clock.advance(by: .milliseconds(100))
        }
        #expect(open.preview.sheet.document != nil, "the page stays while the person types")
        #expect(open.exports.exporter.calls == 1)

        await passBothPauses(open)

        await waitUntil("the second PDF") { open.exports.exporter.calls == 2 && open.preview.sheet.document != nil }
        #expect(open.exports.exporter.snapshots.last?.personal.fullName == "Mara Ellison-Renn")
    }

    @Test("Export with the page beside the form opens no sheet: the PDF goes to the system's share")
    func exportSendsAtOnce() async throws {
        let open = try await open()

        open.shell.openExport()

        #expect(open.shell.exportSheet == nil)
        await waitUntil("the share opens") { open.preview.sheet.openShare != nil }
        #expect(open.exports.exporter.calls == 1, "the PDF on screen is the one sent")
    }

    @Test("Export during the pause sends the PDF of what was typed, not the one on screen")
    func exportSendsWhatWasTyped() async throws {
        let open = try await open()
        open.editor.type(\.fullName, "Mara Ellison-Renn")
        open.preview.contentChanged()

        open.shell.openExport()
        #expect(open.preview.sheet.openShare == nil, "the PDF on screen is behind the form")
        #expect(open.preview.sheet.status == .exporting, "the new one is made without the pause after typing")
        open.exports.clock.advance(by: SheetWorld.pause)

        await waitUntil("the share opens") { open.preview.sheet.openShare != nil }
        #expect(open.exports.exporter.snapshots.last?.personal.fullName == "Mara Ellison-Renn")
        #expect(open.exports.exporter.calls == 2)
    }

    @Test("Export of a CV that makes no PDF sends nothing, and a later PDF is not sent by itself")
    func aFailureSendsNothing() async throws {
        let open = try await open(makesThePDF: false)
        open.exports.exporter.returns(.failure(SharedFilesFake.Failure()))
        open.shell.openExport()
        open.exports.clock.advance(by: SheetWorld.pause)
        await waitUntil("the tap is answered") { open.preview.unsent != nil }
        #expect(open.preview.sheet.status == .failed)

        open.exports.exporter.returns(.success(ExportingFake.onePage))
        open.preview.contentChanged()
        await passBothPauses(open)
        await waitUntil("a PDF is made") { open.preview.sheet.document != nil }
        await settle()

        #expect(open.preview.sheet.openShare == nil)
        #expect(open.exports.files.asked == 0)
    }

    @Test("leaving the CV stops its page; the next CV gets its own")
    func leavingStopsThePage() async throws {
        let open = try await open()
        let second = try await open.world.editing.stored(
            title: "Teaching roles", fullName: "Tobias Renn", language: "en"
        )
        open.preview.contentChanged()

        open.shell.open(.stored(CVReference(id: second.id)))
        #expect(open.shell.preview == nil)
        await open.shell.editor?.load()
        await waitUntil("the second CV's page") { open.shell.preview != nil }
        #expect(open.shell.preview !== open.preview)

        #expect(open.shell.deselect() == .left)
        #expect(open.shell.preview == nil)
        open.exports.clock.advance(by: ShellExports.previewPause)
        await settle()
        #expect(open.exports.exporter.calls == 1, "nothing typed in the CV left is exported")
    }
}
