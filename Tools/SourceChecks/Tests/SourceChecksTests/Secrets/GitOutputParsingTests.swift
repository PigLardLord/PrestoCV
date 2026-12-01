import Foundation
@testable import SecretScan
import Testing

/// How the scan reads git's output, on output written by hand: what git prints in a corner case, and what it never
/// should, which the scan must refuse rather than misread.
@Suite("Secret scan reading git's output")
struct GitOutputParsingTests {
    private static let zeros = String(repeating: "0", count: 40)

    private static func data(_ text: String) -> Data { Data(text.utf8) }

    // MARK: git diff --cached --raw -z

    @Test("no staged change reads as no entry")
    func emptyListingReadsNothing() throws {
        #expect(try StagedChanges.stagedEntries(Data()) == [])
    }

    @Test("a submodule's entry is left out and the next file is read")
    func submoduleEntryIsSkipped() throws {
        let listing = Self.data(":000000 160000 \(Self.zeros) abcd A\0sub\0:000000 100644 \(Self.zeros) ef01 A\0file\0")
        #expect(try StagedChanges.stagedEntries(listing) == [StagedChanges.Entry(path: "file", object: "ef01")])
    }

    @Test(
        "a listing in another shape is refused, not misread",
        arguments: [
            "a header with no path\0",
            ":000000 100644 \(zeros) ef01 A\0file\0extra\0",
            "000000 100644 \(zeros) ef01 A\0file\0",
            ":000000 100644 \(zeros) A\0file\0",
        ]
    )
    func otherShapeIsRefused(listing: String) {
        #expect(throws: StagedChanges.Failure.unreadableOutput(command: "diff --cached --raw")) {
            try StagedChanges.stagedEntries(Self.data(listing))
        }
    }

    // MARK: git cat-file --batch

    @Test("the contents of each object are read in order, an empty one too")
    func batchIsRead() throws {
        let output = Self.data("a blob 3\nabc\nb blob 0\n\n")
        #expect(try StagedChanges.batchContents(output, count: 2) == [Self.data("abc"), Data()])
    }

    @Test("asking for no object reads nothing")
    func emptyBatchReadsNothing() throws {
        #expect(try StagedChanges.batchContents(Data(), count: 0) == [])
    }

    @Test(
        "an output in another shape is refused, not misread",
        arguments: [
            ("contents cut short", "a blob 5\nabc\n", 1),
            ("an object git cannot find", "a missing\n", 1),
            ("a size that is not a number", "a blob x\nabc\n", 1),
            ("a negative size", "a blob -1\n\n", 1),
            ("a size near the largest integer", "a blob \(Int.max)\nabc\n", 1),
            ("bytes after the last object", "a blob 3\nabc\nmore", 1),
            ("contents not ended by a newline", "a blob 3\nabcd", 1),
            ("fewer objects than asked for", "a blob 3\nabc\n", 2),
        ]
    )
    func otherBatchIsRefused(name: String, output: String, count: Int) {
        #expect(throws: StagedChanges.Failure.unreadableOutput(command: "cat-file --batch"), "\(name)") {
            try StagedChanges.batchContents(Self.data(output), count: count)
        }
    }
}
