import Foundation
import Testing
import PrestoCVDomain
import PrestoCVWorkflowPorts
@testable import PrestoCVPresentation

/// The ZIP of LinkedIn's data archive opened in the app from Files or with the Mac's Open With (#166): it goes through
/// the window's inbox and the shell to the same import as the archive chosen from the import's row, and is let go once.
/// A PDF opened in the app still goes to the import of a PDF. The archive is invented bytes: the import is scripted.
@MainActor
@Suite("LinkedIn's archive opened in the app")
struct OpenedArchiveTests {

    private static let archive = URL(fileURLWithPath: "/invented/Downloads/Basic_LinkedInDataExport_12-11-2026.zip")
    private static let bytes = Data("PK invented archive".utf8)

    /// The shell on a store, making its import screens on the import's fakes, and a window's inbox.
    @MainActor
    struct World {
        let editing = Editing()
        let imports: ImportWorld
        let shell: ShellNavigationModel
        let inbox: OpenedFileInbox

        init(answers: [Result<ImportOutcome, any Error>] = [.success(ImportValues.outcome())]) {
            imports = ImportWorld(answers: answers, file: .success(OpenedArchiveTests.bytes))
            shell = editing.shell(imports: imports)
            inbox = OpenedFileInbox(files: FileReadingFake(.success(ImportValues.pdf)))
            inbox.shellReady(shell)
        }

        func settled() async {
            await inbox.files.settled()
            await shell.files.settled()
            await shell.importer?.files.settled()
        }

        /// A stored CV open in the editor, whose summary is longer than a CV may hold, so that it cannot be stored.
        func editorThatCannotStore() async throws -> EditorViewModel {
            let cv = try await editing.storedCV()
            shell.open(.stored(CVReference(id: cv.id)))
            let editor = try #require(shell.editor)
            await editor.load()
            editor.type(\.summary, String(repeating: "a", count: CVLimits.maxTextCharacters + 1))
            return editor
        }
    }

    // MARK: What a file holds

    @Test("a file is a PDF when its type is PDF, told by its name in any case, and LinkedIn's archive otherwise")
    func kindByTheType() {
        let names: [(String, OpenedFileKind)] = [
            ("cv.pdf", .pdf), ("CV.PDF", .pdf), ("export.zip.pdf", .pdf), ("Basic_LinkedInDataExport.zip", .linkedInArchive),
            ("EXPORT.ZIP", .linkedInArchive), ("export.Zip", .linkedInArchive), ("letter.docx", .linkedInArchive),
            ("book.epub", .linkedInArchive), ("export", .linkedInArchive), ("pdf", .linkedInArchive),
            ("cv.pdf.zip", .linkedInArchive),
        ]
        for (name, kind) in names {
            #expect(OpenedFileKind(of: URL(fileURLWithPath: "/invented/\(name)")) == kind, "\(name)")
        }
    }

    // MARK: The same import as the row's

    @Test("a ZIP opened with nothing open shows the import, which reads it as LinkedIn's archive and lets it go once")
    func openedZipGoesToTheArchiveImport() async throws {
        let world = World()

        world.inbox.receive(Self.archive)

        let importer = try #require(world.shell.importer)
        #expect(importer.source == .linkedIn)
        await waitUntil("the draft") { importer.status == .ready }
        await world.settled()
        #expect(world.imports.importer.archives.withLock { $0 } == [Self.bytes])
        #expect(world.imports.importer.pdfs.withLock { $0 }.isEmpty)
        #expect(importer.result?.review.source == .linkedIn)
        #expect(world.imports.files.recorded == [.read(Self.archive), .released(Self.archive)], "nothing of it is kept")
        #expect(world.imports.files.problems(ended: true).isEmpty)
    }

    @Test("a ZIP opened in the app and one chosen from the row reach the import the same way")
    func openedAndChosenAreTheSameImport() async throws {
        let opened = World()
        opened.inbox.receive(Self.archive)
        let fromInbox = try #require(opened.shell.importer)
        await waitUntil("the opened draft") { fromInbox.status == .ready }
        await opened.settled()

        let chosen = World()
        chosen.shell.showImport()
        let fromRow = try #require(chosen.shell.importer)
        fromRow.importLinkedInArchive(at: Self.archive)
        await waitUntil("the chosen draft") { fromRow.status == .ready }
        await chosen.settled()

        #expect(opened.imports.importer.archives.withLock { $0 } == chosen.imports.importer.archives.withLock { $0 })
        #expect(opened.imports.files.recorded == chosen.imports.files.recorded)
        #expect(fromInbox.source == fromRow.source)
        #expect(fromInbox.result?.review.source == fromRow.result?.review.source)
    }

    @Test("each reason an opened ZIP gives no draft is the archive's problem, as for the row's, never a PDF's")
    func openedZipFailuresAreArchiveProblems() async throws {
        let pairs: [(ImportFailure, ImportProblem)] = [
            (.notLinkedIn, .notLinkedIn), (.empty, .notLinkedIn), (.noText, .notLinkedIn), (.unreadable, .archiveUnreadable),
            (.encrypted, .archiveUnreadable), (.tooLarge, .archiveTooLarge), (.tooManyPages, .archiveTooLarge),
            (.fileNotRead, .fileNotRead),
        ]
        for (failure, problem) in pairs {
            let world = World(answers: [.failure(failure)])

            world.inbox.receive(Self.archive)
            let importer = try #require(world.shell.importer)
            await waitUntil("the problem of \(failure)") { importer.status != .importing }
            await world.settled()

            #expect(importer.status == .failed(problem), "\(failure)")
            #expect(world.imports.files.released(Self.archive) == 1, "\(failure)")
        }
    }

    @Test("a ZIP of another kind, or one with no extension, goes to the archive's import and gets its problem, never a PDF's",
          arguments: ["/invented/Downloads/letter.docx", "/invented/Downloads/Basic_LinkedInDataExport"])
    func otherZipGoesToTheArchiveImport(_ path: String) async throws {
        let file = URL(fileURLWithPath: path)
        let world = World(answers: [.failure(ImportFailure.notLinkedIn)])

        world.inbox.receive(file)

        let importer = try #require(world.shell.importer)
        #expect(importer.source == .linkedIn)
        await waitUntil("the problem") { importer.status != .importing }
        await world.settled()
        #expect(importer.status == .failed(.notLinkedIn))
        #expect(world.imports.importer.pdfs.withLock { $0 }.isEmpty)
        #expect(world.imports.files.released(file) == 1)
    }

    @Test("a PDF opened in the app is still read as a PDF")
    func openedPDFGoesToThePDFImport() async throws {
        let world = World()

        world.inbox.receive(ImportValues.file)

        let importer = try #require(world.shell.importer)
        #expect(importer.source == .file)
        await waitUntil("the draft") { importer.status == .ready }
        #expect(world.imports.importer.pdfs.withLock { $0 } == [Self.bytes])
        #expect(world.imports.importer.archives.withLock { $0 }.isEmpty)
    }

    // MARK: Over an editor that cannot store

    @Test("a ZIP over an editor that cannot store is held, and the question is about LinkedIn's archive")
    func heldZipAsksAboutTheArchive() async throws {
        let world = World()
        let editor = try await world.editorThatCannotStore()

        world.inbox.receive(Self.archive)
        await world.settled()

        #expect(world.shell.question == .keepEditingOrDiscard(.textTooLong(.summary), .linkedInArchive))
        #expect(world.shell.editor === editor)
        #expect(world.imports.files.recorded.isEmpty, "held until the person answers")
    }

    @Test("a PDF over an editor that cannot store is held, and the question is about a PDF")
    func heldPDFAsksAboutAPDF() async throws {
        let world = World()
        _ = try await world.editorThatCannotStore()

        world.inbox.receive(ImportValues.file)
        await world.settled()

        #expect(world.shell.question == .keepEditingOrDiscard(.textTooLong(.summary), .pdf))
    }

    @Test("a newer file of another kind while the question shows makes the question name it, and Discard imports it so",
          arguments: [true, false])
    func newerFileChangesTheQuestion(_ zipFirst: Bool) async throws {
        let world = World()
        _ = try await world.editorThatCannotStore()
        let (first, newer) = zipFirst ? (Self.archive, ImportValues.file) : (ImportValues.file, Self.archive)
        let newerKind: OpenedFileKind = zipFirst ? .pdf : .linkedInArchive
        world.inbox.receive(first)
        await world.settled()

        world.inbox.receive(newer)
        await world.settled()

        #expect(world.shell.question == .keepEditingOrDiscard(.textTooLong(.summary), newerKind))
        world.shell.discardAndImport()
        let importer = try #require(world.shell.importer)
        #expect(importer.source == (zipFirst ? .file : .linkedIn))
        await waitUntil("the draft") { importer.status == .ready }
        await world.settled()
        #expect(world.imports.files.released(first) == 1, "the first file is let go once")
    }

    @Test("Discard my edits and import reads the ZIP held as LinkedIn's archive, and lets it go once")
    func discardAndImportReadsTheArchive() async throws {
        let world = World()
        _ = try await world.editorThatCannotStore()
        world.inbox.receive(Self.archive)
        await world.settled()

        world.shell.discardAndImport()

        let importer = try #require(world.shell.importer)
        #expect(importer.source == .linkedIn)
        await waitUntil("the draft") { importer.status == .ready }
        await world.settled()
        #expect(world.imports.importer.archives.withLock { $0 } == [Self.bytes])
        #expect(world.imports.files.reads == 1)
        #expect(world.imports.files.released(Self.archive) == 2)
        #expect(world.imports.files.problems(ended: true).isEmpty, "the shell's hold and the import's, let go once")
    }
}
