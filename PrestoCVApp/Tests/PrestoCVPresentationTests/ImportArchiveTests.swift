import Foundation
import Testing
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The ZIP of LinkedIn's data archive a person chose (#166): it is received and read as a file is, goes to the import as
/// an archive, and is released once, however the import ended. The ZIP is invented bytes: the import is scripted.
@MainActor
@Suite("Importing LinkedIn's archive from a file")
struct ImportArchiveTests {

    private let archive = URL(fileURLWithPath: "/invented/linkedin/Basic_LinkedInDataExport.zip")
    private let bytes = Data("PK invented archive".utf8)

    @Test("an archive goes to the import as an archive, not as a PDF or a text, and its draft is LinkedIn's")
    func archiveGoesToTheArchiveImport() async {
        let world = ImportWorld(file: .success(bytes))
        let model = world.model()

        model.importLinkedInArchive(at: archive)
        await waitUntil("the draft") { model.status == .ready }
        await model.files.settled()

        #expect(world.importer.archives.withLock { $0 } == [bytes])
        #expect(world.importer.pdfs.withLock { $0 }.isEmpty && world.importer.texts.withLock { $0 }.isEmpty)
        #expect(model.source == .linkedIn)
        #expect(model.result?.review.source == .linkedIn)
    }

    @Test("nothing of the file is held after the import: it is released once, however the import ended")
    func theFileIsReleasedOnce() async {
        let failures: [any Error] = [ImportFailure.notLinkedIn, ImportFailure.unreadable, ImportFailure.tooLarge, Unexpected()]
        for failure in failures {
            let world = ImportWorld(answers: [.failure(failure)], file: .success(bytes))
            let model = world.model()
            model.importLinkedInArchive(at: archive)
            await waitUntil("the end of the import") { model.status != .importing }
            await model.files.settled()
            #expect(world.files.released(archive) == 1, "\(failure)")
            #expect(world.files.problems(ended: true).isEmpty, "\(failure)")
        }
        let done = ImportWorld(file: .success(bytes))
        let model = done.model()
        model.importLinkedInArchive(at: archive)
        await waitUntil("the draft") { model.status == .ready }
        await model.files.settled()
        #expect(done.files.released(archive) == 1)
        #expect(done.files.problems(ended: true).isEmpty)
    }

    @Test("each reason the import gives no draft from an archive is a problem of the archive's own")
    func eachFailureIsAnArchiveProblem() async {
        let pairs: [(ImportFailure, ImportProblem)] = [
            (.notLinkedIn, .notLinkedIn), (.empty, .notLinkedIn), (.unreadable, .archiveUnreadable),
            (.encrypted, .archiveUnreadable), (.tooLarge, .archiveTooLarge), (.tooManyPages, .archiveTooLarge),
        ]
        for (failure, problem) in pairs {
            let world = ImportWorld(answers: [.failure(failure)], file: .success(bytes))
            let model = world.model()
            model.text = "typed before"

            model.importLinkedInArchive(at: archive)
            await waitUntil("the problem of \(failure)") { model.status != .importing }

            #expect(model.status == .failed(problem), "\(failure)")
            #expect(model.text == "typed before")
            #expect(model.clearProblem() == false, "an archive's alert does not bring the keyboard up")
        }
    }

    @Test("a ZIP over the size of an archive, or that cannot be read as a file, is told before any import")
    func theFileFailsBeforeTheImport() async {
        let pairs: [(ImportFailure, ImportProblem)] = [(.tooLarge, .archiveTooLarge), (.fileNotRead, .fileNotRead)]
        for (failure, problem) in pairs {
            let world = ImportWorld(file: .failure(failure))
            let model = world.model()

            model.importLinkedInArchive(at: archive)
            await waitUntil("the problem") { model.status == .failed(problem) }
            await model.files.settled()

            #expect(world.importer.calls == 0)
            #expect(world.files.released(archive) == 1)
        }
    }

    @Test("a second archive while an import runs is not read, and is released at once")
    func aSecondArchiveWhileImporting() async {
        let world = ImportWorld(file: .success(bytes))
        let model = world.model()
        await world.hold(model) { $0.importLinkedInArchive(at: archive) }

        let other = URL(fileURLWithPath: "/invented/linkedin/other.zip")
        model.importLinkedInArchive(at: other)
        await model.files.settled()
        #expect(world.files.released(other) == 1)
        #expect(world.files.reads == 1)

        await world.files.gate.open()
        await world.importer.gate.open()
        await waitUntil("the draft") { model.status == .ready }
    }
}
