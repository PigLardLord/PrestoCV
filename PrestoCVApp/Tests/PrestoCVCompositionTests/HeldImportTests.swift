#if DEBUG
import Foundation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
@testable import PrestoCVComposition

/// The import the UI test of a cancelled read reads through: a read never ends by itself, and ends as cancelled.
@Suite("The import of the fixture that holds its reads")
struct HeldImportTests {
    /// The ways a CV comes in from outside the app.
    enum Way: CaseIterable, Sendable { case text, pdf, scan, archive }

    private final class Ended: Sendable {
        let happened = Mutex(false)
    }

    @Test("A read of any kind waits until its task is cancelled, then ends as cancelled", arguments: Way.allCases)
    func readEndsOnlyWhenCancelled(_ way: Way) async {
        let ended = Ended()
        let read = Task { () -> (any Error)? in
            defer { ended.happened.withLock { $0 = true } }
            do {
                switch way {
                case .text: _ = try await HeldImport().importCV(fromText: "Ada")
                case .pdf: _ = try await HeldImport().importCV(fromPDF: Data())
                case .scan:
                    let pages = CorpusScan(file: URL(fileURLWithPath: "/none"), count: 1)
                    _ = try await HeldImport().importCV(fromScan: pages)
                case .archive: _ = try await HeldImport().importCV(fromLinkedInArchive: Data())
                }
                return nil
            } catch {
                return error
            }
        }

        // Still waiting after 100 ms. A slow machine can hide a read that ends by itself, never fail one that waits.
        await #expect(throws: Never.self) { try await Task.sleep(for: .milliseconds(100)) }
        #expect(ended.happened.withLock { !$0 }, "the read ended before its task was cancelled")
        read.cancel()

        #expect(await read.value is CancellationError)
    }

    @Test("The fixture reads through the held import only when its argument is given")
    func fixtureChoosesTheHeldImport() throws {
        let held = try LaunchFixtures.parse(["PrestoCVNext", LaunchFixtures.holdImportArgument])
        let plain = try LaunchFixtures.parse(["PrestoCVNext"])

        #expect(held.holdsImport)
        #expect(held.storage == .device, "It writes nothing, so it needs no folder")
        #expect(held.unknownArguments.isEmpty)
        #expect(!plain.holdsImport)
        #expect(held.importing(NoImport()) is HeldImport)
        #expect(plain.importing(NoImport()) is NoImport)
    }
}

/// An import that is never asked to read.
private struct NoImport: CVImporting {
    func importCV(fromText text: String) async throws -> ImportOutcome { throw CancellationError() }
    func importCV(fromPDF data: Data) async throws -> ImportOutcome { throw CancellationError() }
    func importCV(fromScan pages: any ScannedPages) async throws -> ImportOutcome { throw CancellationError() }
    func importCV(fromLinkedInArchive archive: Data) async throws -> ImportOutcome { throw CancellationError() }
}
#endif
