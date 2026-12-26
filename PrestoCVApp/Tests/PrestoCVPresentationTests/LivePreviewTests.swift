import Foundation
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

    /// What the page opens over the screen.
    enum Opened: CaseIterable, Sendable { case share, fullPDF, designs }

    @Test("turning the iPad upright leaves open what the page opened, and the page goes once it is closed",
          arguments: Opened.allCases)
    func turningClosesNothingInUse(opened: Opened) async throws {
        let open = try await open()
        let sheet = open.preview.sheet
        switch opened {
        case .share:
            open.shell.openExport()
            await waitUntil("the share opens") { sheet.openShare != nil }
        case .fullPDF: sheet.showFullPDF()
        case .designs: sheet.openAllDesigns()
        }

        open.shell.previewRoomChanged(to: false)
        #expect(!open.shell.showsPreview, "the column goes at once")
        #expect(open.preview.hasSomethingOpen, "what the person is using stays")
        #expect(open.shell.preview === open.preview, "and so does the page it belongs to")

        switch opened {
        case .share: sheet.shareEnded(try #require(sheet.openShare), with: .cancelled)
        case .fullPDF: sheet.closeFullPDF()
        case .designs: sheet.closeAllDesigns()
        }
        await waitUntil("the page goes") { open.shell.preview == nil }
        #expect(sheet.document == nil, "its PDF is dropped")
    }

    @Test("turned back before it is closed, what the page opened leaves the page where it was")
    func turningBackKeepsThePage() async throws {
        let open = try await open()
        open.preview.sheet.showFullPDF()
        open.shell.previewRoomChanged(to: false)
        open.shell.previewRoomChanged(to: true)
        open.preview.sheet.closeFullPDF()
        await Task.yield()
        #expect(open.shell.showsPreview)
        #expect(open.shell.preview === open.preview)
        #expect(open.preview.sheet.document != nil, "its PDF is not made again")
    }

    @Test("the share still opens when the iPad turns while its file is written")
    func turningWhileTheFileIsWritten() async throws {
        let open = try await open()
        open.shell.openExport()
        #expect(open.preview.sheet.writing)
        open.shell.previewRoomChanged(to: false)
        await waitUntil("the share opens") { open.preview.sheet.openShare != nil }
        #expect(open.shell.preview === open.preview)
    }

    @Test("a tap on Export that waits as the iPad turns upright opens the export sheet")
    func aWaitingExportOpensTheSheet() async throws {
        let open = try await open(makesThePDF: false)
        open.shell.openExport()
        #expect(open.preview.waitsToSend)

        open.shell.previewRoomChanged(to: false)
        #expect(open.shell.preview == nil)
        #expect(open.shell.exportSheet != nil, "the tap is not lost")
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

    @Test("under an open export sheet no page comes; it comes as the sheet closes, with the look chosen there")
    func noPageUnderTheSheet() async throws {
        let open = try await open()
        open.shell.previewRoomChanged(to: false)
        open.shell.openExport()
        #expect(open.shell.exportSheet != nil)

        open.shell.previewRoomChanged(to: true)
        #expect(open.shell.preview == nil, "it would not hear of a look chosen in the sheet")

        open.shell.closeExport()
        #expect(open.shell.preview != nil)
    }

    @Test("Export PDF on the list, where there is room, opens the CV and shares through its page, with no sheet")
    func exportFromTheListGoesThroughThePage() async throws {
        let world = Editing()
        let exports = ShellExports()
        let cv = try await world.storedCV()
        let shell = world.shell(exports: exports)
        shell.previewRoomChanged(to: true)

        shell.openThenExport(CVReference(id: cv.id))
        await shell.editor?.load()
        await waitUntil("the page makes its PDF") { shell.preview?.sheet.status == .exporting }
        await settle()
        exports.clock.advance(by: SheetWorld.pause)

        await waitUntil("the share opens") { shell.preview?.sheet.openShare != nil }
        #expect(shell.exportSheet == nil)
        #expect(exports.exporter.calls == 1)
    }

    @Test("discarding the editor takes its page away")
    func discardingTakesThePageAway() async throws {
        let open = try await open()
        let reference = try #require(open.shell.selection)
        let stored = try await open.world.editing.store.load(reference.id)
        try await open.world.editing.store.delete(reference.id, revision: stored.revision)
        open.editor.type(\.fullName, "Mara Ellison-Renn")
        await open.editor.saveNow()

        open.shell.discardEditor()

        #expect(open.shell.editor == nil)
        #expect(open.shell.preview == nil)
        #expect(open.preview.sheet.document == nil)
    }

    @Test("a file opened over a CV that cannot be left closes what the page opened, and the question shows")
    func aFileClosesWhatThePageOpened() async throws {
        let open = try await open()
        let reference = try #require(open.shell.selection)
        let stored = try await open.world.editing.store.load(reference.id)
        try await open.world.editing.otherWindowSaves(stored, fullName: "Tobias Renn")
        open.editor.type(\.fullName, "Mara Ellison-Renn")
        await open.editor.saveNow()
        open.preview.sheet.openAllDesigns()
        open.preview.send()
        await waitUntil("the share opens") { open.preview.sheet.openShare != nil }

        open.shell.receive(file: URL(filePath: "/opened/cv.pdf"))

        #expect(open.shell.question != nil)
        #expect(!open.preview.sheet.showsAllDesigns)
        #expect(open.preview.sheet.openShare == nil)
        #expect(open.shell.preview === open.preview, "the page stays beside the form")
    }

    /// The sheets the person opens over the shell.
    enum Cover: CaseIterable, Sendable { case settings, newCV }

    @Test("a sheet opened over the shell right after Export takes the tap back: no share comes over it",
          arguments: Cover.allCases, [false, true])
    func aSheetTakesTheTapBack(cover: Cover, whileWriting: Bool) async throws {
        let open = try await open(makesThePDF: whileWriting)
        let sheet = open.preview.sheet
        open.shell.openExport()
        #expect(whileWriting ? sheet.writing : open.preview.waitsToSend)

        switch cover {
        case .settings: open.shell.showsSettings = true
        case .newCV: open.shell.showsNewCV = true
        }
        #expect(!open.preview.waitsToSend)
        #expect(!sheet.writing)
        open.exports.clock.advance(by: SheetWorld.pause)
        await waitUntil("the PDF is made") { sheet.shareAvailability == .ready }
        for _ in 0..<20 { await Task.yield() }
        #expect(sheet.openShare == nil)

        open.shell.showsSettings = false
        open.shell.showsNewCV = false
        open.shell.openExport()
        await waitUntil("a new tap shares") { sheet.openShare != nil }
    }

    @Test("what is typed while a tap on Export waits for its PDF is in the PDF sent")
    func typingAfterExportIsSentToo() async throws {
        let open = try await open(makesThePDF: false)
        open.shell.openExport()
        open.editor.type(\.fullName, "Mara Ellison-Renn")
        open.preview.contentChanged()
        open.exports.clock.advance(by: SheetWorld.pause)

        await waitUntil("the share opens") { open.preview.sheet.openShare != nil }
        #expect(open.exports.exporter.snapshots.last?.personal.fullName == "Mara Ellison-Renn")
    }

    @Test("a problem is told once, not at each PDF, and again once it had gone")
    func aProblemIsToldOnce() async throws {
        let world = SheetWorld()
        let sheet = world.sheet()
        world.exporter.returns(.success(ExportOutcome(pdf: Data([1]), pageCount: 1, requiredPages: 2)))
        sheet.start()
        await world.passThePause(thenExports: 1)
        await waitUntil("the first problem") { sheet.standingProblem != nil }

        sheet.refresh()
        #expect(sheet.standingProblem == .truncated(pages: 1, required: 2), "it stands while the next PDF is made")

        world.exporter.returns(.success(ExportingFake.onePage))
        await world.passThePause(thenExports: 2)
        await waitUntil("it went") { sheet.standingProblem == nil }
    }

    @Test("the language of the words follows them beside the form, and goes to the CV only as its PDF is sent")
    func theLanguageIsKeptAsThePDFIsSent() async throws {
        let world = SheetWorld()
        world.cv = SheetWorld.cv(language: nil)
        world.detector.answers(DocumentLanguage("de"))
        let sheet = world.sheet()
        let preview = LivePreviewViewModel(sheet: sheet, clock: world.clock, pause: ShellExports.previewPause)
        preview.start()
        await world.passThePause(thenExports: 1)
        await waitUntil("the first PDF") { sheet.document != nil }
        #expect(sheet.automaticLanguage == SheetWorld.language("de"))
        #expect(world.kept.isEmpty, "opening a CV chooses no language")

        world.detector.answers(DocumentLanguage("it"))
        sheet.refresh()
        await world.passThePause(thenExports: 2)
        await waitUntil("the second PDF") { sheet.document != nil }
        #expect(sheet.automaticLanguage == SheetWorld.language("it"), "the words are read again")

        preview.send()
        #expect(world.kept == [SheetWorld.language("it")])
    }
}
