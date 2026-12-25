#if DEBUG
import Foundation
import PrestoCVImporting
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVComposition

@MainActor
@Suite("What a test's launch hands to the window")
struct WindowFixturesTests {
    @Test("The text of the launch is copied once")
    func pasteboardIsFilled() {
        var copied: [String] = []

        PasteboardFixture(text: "Ada Lovelace").fill(through: { copied.append($0) })

        #expect(copied == ["Ada Lovelace"])
    }

    @Test("The file of the launch is opened when the scene is active, not before", .timeLimit(.minutes(1)))
    func fileIsOpenedByAnActiveScene() async {
        let files = ReceivingFiles()
        let inbox = OpenedFileInbox(files: files)
        let early = URL(fileURLWithPath: "/early.pdf")
        let opened = URL(fileURLWithPath: "/opened.pdf")

        OpenedFileFixture(file: early).sceneChanged(isActive: false, inbox: inbox)
        OpenedFileFixture(file: opened).sceneChanged(isActive: true, inbox: inbox)

        var received = files.received.makeAsyncIterator()
        #expect(await received.next() == opened)
    }
}

/// The app's file reading, telling each file it is given.
private struct ReceivingFiles: ImportFileReading {
    let received: AsyncStream<URL>
    private let told: AsyncStream<URL>.Continuation

    init() {
        (received, told) = AsyncStream.makeStream()
    }

    func receive(_ url: URL) async -> ReceivedFile {
        told.yield(url)
        return ReceivedFile(id: 0, url: url)
    }
    func readPDF(of file: ReceivedFile) async throws -> Data { throw ImportFailure.fileNotRead }
    func readArchive(of file: ReceivedFile) async throws -> Data { throw ImportFailure.fileNotRead }
    func release(_ file: ReceivedFile) async {}
}
#endif
