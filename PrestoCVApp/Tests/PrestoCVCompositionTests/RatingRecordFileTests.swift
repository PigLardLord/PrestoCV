import Foundation
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVComposition
@testable import PrestoCVPresentation

@Suite("Rating record file")
struct RatingRecordFileTests {

    private func emptyFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("rating-\(UUID().uuidString)")
    }

    @Test("The record kept is read back by a later launch")
    func keptRecordIsReadBack() async {
        let file = emptyFile()
        #expect(await RatingRecordFile(file: file).record() == RatingRecord())

        await RatingRecordFile(file: file).keep(RatingRecord(sharedPDFs: 3, askedVersion: "1.1.4"))

        #expect(await RatingRecordFile(file: file).record() == RatingRecord(sharedPDFs: 3, askedVersion: "1.1.4"))
    }

    @Test("A file that cannot be read counts from the start")
    func unreadableFileIsEmpty() async throws {
        let file = emptyFile()
        try Data("not a record".utf8).write(to: file)

        #expect(await RatingRecordFile(file: file).record() == RatingRecord())
    }
}

/// A request for a rating that never comes, for the factories of the other tests.
@MainActor
func unasked() -> RatingViewModel {
    RatingViewModel(records: AlreadyAsked(version: "1.0"), version: "1.0", clock: ContinuousClock(), pause: .zero)
}
