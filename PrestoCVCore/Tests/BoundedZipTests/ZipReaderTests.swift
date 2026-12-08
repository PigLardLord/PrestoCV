import BoundedZipTestSupport
import Foundation
import Testing
@testable import BoundedZip

/// A change to an archive, and what reading its wanted entry then gives.
struct ArchiveChange: Sendable, CustomTestStringConvertible {
    let name: String
    let change: @Sendable (inout ZipWriter) -> Void
    var testDescription: String { name }
}

/// Reading the wanted entries of a ZIP archive (#166). Every archive is invented, built here or written by another tool.
@Suite("Reading a ZIP archive's wanted entries")
struct ZipReaderTests {

    static let limits = ZipLimits(
        maximumArchiveBytes: 100_000_000, maximumEntries: 5_000, maximumEntryBytes: 5_000_000, maximumTotalBytes: 10_000_000
    )
    static let positions = "Company Name,Title\nEsempio,Infermiera\n"
    static let wanted: Set = ["Positions.csv", "Education.csv", "Skills.csv", "Languages.csv"]

    static func read(_ writer: ZipWriter, limits: ZipLimits = limits) throws(ZipFailure) -> [String: Data] {
        try ZipReader.entries(named: wanted, in: writer.archive(), limits: limits)
    }

    static func texts(_ entries: [String: Data]) -> [String: String] {
        entries.mapValues { String(decoding: $0, as: UTF8.self) }
    }

    @Test("The wanted entries come back by their wanted name, at the root or in one folder, ignoring case; no other is read")
    func wantedEntries() throws {
        var other = ZipWriter.Entry("Connections.csv", "never read")
        other.method = 8
        other.crc = 0
        let archive = ZipWriter([
            ZipWriter.Entry("Positions.csv", Self.positions),
            ZipWriter.Entry("Export/EDUCATION.CSV", "School Name\nScuola Esempio\n"),
            ZipWriter.Entry("Export/Deep/Skills.csv", "Name\nToo deep\n"),
            ZipWriter.Entry("Languages.csv/", Data()),
            ZipWriter.Entry(bytes: [0x53, 0xFF, 0x2E, 0x63, 0x73, 0x76], Data("not UTF-8".utf8)),
            other,
        ])

        let entries = try Self.read(archive)

        #expect(Self.texts(entries) == ["Positions.csv": Self.positions, "Education.csv": "School Name\nScuola Esempio\n"])
    }

    @Test("An entry more than one folder deep is ignored: it is never opened, and it does not refuse the archive")
    func entriesDeeperThanOneFolderAreIgnored() throws {
        // Opened, each of these would refuse the archive: it is in a method the reader does not read (Deflate64), has a
        // wrong CRC-32, or is a nested archive
        var compressed = ZipWriter.Entry("Export/Deep/Positions.csv", "never read")
        compressed.method = 9
        var wrongCRC = ZipWriter.Entry("A/B/C/Positions.csv", "never read")
        wrongCRC.crc = 0
        let archive = ZipWriter([
            ZipWriter.Entry("Export/Positions.csv", Self.positions),
            compressed,
            wrongCRC,
            ZipWriter.Entry("Export/Deep/Education.csv", Data([0x50, 0x4B, 0x03, 0x04])),
        ])

        let entries = try Self.read(archive)

        #expect(Self.texts(entries) == ["Positions.csv": Self.positions])
        #expect(entries["Education.csv"] == nil)
    }

    @Test("Archives another tool wrote read the same: a seekable one, and a streamed one whose local headers leave sizes out")
    func archivesOfAnotherTool() throws {
        for archive in [ForeignArchives.seekable, ForeignArchives.streamed] {
            let data = try #require(Data(base64Encoded: archive.joined()))
            let entries = try ZipReader.entries(named: ["Positions.csv", "Notes.csv"], in: data, limits: Self.limits)
            #expect(Self.texts(entries) == ["Positions.csv": "Company Name,Title\r\nAcme,Clerk\r\n"])
        }
    }

    @Test("Two wanted names that differ only in case name one entry: the one that sorts first")
    func namesThatDifferInCase() throws {
        let archive = ZipWriter([ZipWriter.Entry("positions.CSV", Self.positions)]).archive()

        for _ in 0..<5 {
            let names: Set = ["positions.csv", "Positions.csv", "POSITIONS.CSV"]
            let entries = try ZipReader.entries(named: names, in: archive, limits: Self.limits)
            #expect(Self.texts(entries) == ["POSITIONS.CSV": Self.positions])
        }
    }

    @Test("An archive held inside a larger buffer is read from its own first byte")
    func archiveInsideABuffer() throws {
        let buffer = Data([0x50, 0x4B, 0x03]) + ZipWriter([ZipWriter.Entry("Positions.csv", Self.positions)]).archive()

        let entries = try ZipReader.entries(named: Self.wanted, in: buffer.dropFirst(3), limits: Self.limits)

        #expect(Self.texts(entries) == ["Positions.csv": Self.positions])
    }

    @Test("An archive with no entry, or none of the wanted names, gives no entries")
    func noWantedEntry() throws {
        #expect(try Self.read(ZipWriter([])).isEmpty)
        #expect(try Self.read(ZipWriter([ZipWriter.Entry("Notes.txt", "a"), ZipWriter.Entry("Notes.txt", "b")])).isEmpty)
    }

    @Test("A comment that holds the end record's signature does not hide the real end record")
    func signatureInTheComment() throws {
        var archive = ZipWriter([ZipWriter.Entry("Positions.csv", Self.positions)])
        archive.comment = [0x50, 0x4B, 0x05, 0x06] + Array(repeating: 0x20, count: 30)

        #expect(Self.texts(try Self.read(archive)) == ["Positions.csv": Self.positions])
    }

    // MARK: The bounds

    @Test("An archive over its bytes is refused before anything in it is read")
    func archiveBytes() throws {
        let data = Data(repeating: 0, count: 100)
        let limits = ZipLimits(maximumArchiveBytes: 99, maximumEntries: 1, maximumEntryBytes: 1, maximumTotalBytes: 1)

        #expect(throws: ZipFailure.tooLarge(.archiveBytes)) { try ZipReader.entries(named: Self.wanted, in: data, limits: limits) }
    }

    @Test("An archive over its entries is refused before its central directory is read")
    func entryCount() throws {
        var damaged = ZipWriter([ZipWriter.Entry("a", "1"), ZipWriter.Entry("b", "2"), ZipWriter.Entry("c", "3")])
        damaged.entries[0].centralSignature = 0
        let two = ZipLimits(maximumArchiveBytes: 1_000, maximumEntries: 2, maximumEntryBytes: 10, maximumTotalBytes: 10)
        let three = ZipLimits(maximumArchiveBytes: 1_000, maximumEntries: 3, maximumEntryBytes: 10, maximumTotalBytes: 10)

        #expect(throws: ZipFailure.tooLarge(.entries)) { try Self.read(damaged, limits: two) }
        #expect(throws: ZipFailure.damaged) { try Self.read(damaged, limits: three) }
    }

    @Test("A wanted entry over its bytes, or wanted entries together over theirs, are refused before their bytes are read")
    func entryBytes() throws {
        var large = ZipWriter.Entry("Positions.csv", String(repeating: "x", count: 11))
        large.crc = 0
        let limits = ZipLimits(maximumArchiveBytes: 1_000, maximumEntries: 5, maximumEntryBytes: 10, maximumTotalBytes: 15)
        let unwanted = ZipWriter.Entry("Connections.csv", String(repeating: "x", count: 100))
        let together = [ZipWriter.Entry("Positions.csv", "1234567890"), ZipWriter.Entry("Skills.csv", "123456")]

        #expect(throws: ZipFailure.tooLarge(.entryBytes)) { try Self.read(ZipWriter([large]), limits: limits) }
        #expect(throws: ZipFailure.tooLarge(.totalBytes)) { try Self.read(ZipWriter(together), limits: limits) }
        #expect(try Self.read(ZipWriter([unwanted]), limits: limits).isEmpty)
    }

    @Test("A wanted entry whose headers claim four gigabytes is refused by its size, not read")
    func lyingSize() throws {
        var entry = ZipWriter.Entry("Positions.csv", Self.positions)
        entry.compressedSize = 0xFFFF_FFFE
        entry.uncompressedSize = 0xFFFF_FFFE

        #expect(throws: ZipFailure.tooLarge(.entryBytes)) { try Self.read(ZipWriter([entry])) }
    }

    @Test("A central directory in another order than the local headers gives each wanted entry its own bytes, the last in the file too")
    func directoryInAnotherOrder() throws {
        let names = ["Positions.csv", "Education.csv", "Skills.csv", "Languages.csv"]
        let texts = names.map { "Contents of \($0), longer than the others by a little: \(String(repeating: "x", count: $0.count))" }
        var writer = ZipWriter(zip(names, texts).map { ZipWriter.Entry($0, $1) })
        writer.centralOrder = [3, 1, 0, 2]

        let entries = try Self.read(writer)

        #expect(Self.texts(entries) == Dictionary(uniqueKeysWithValues: zip(names, texts)))
    }

    @Test("Thousands of wanted entries are all read, each with its own bytes")
    func manyWantedEntries() throws {
        let names = (0..<3_000).map { "entry-\($0).csv" }
        var writer = ZipWriter(names.indices.map { ZipWriter.Entry(names[$0], "n\n\($0)\n") })
        writer.centralOrder = Array(names.indices.reversed())

        let entries = try ZipReader.entries(named: Set(names), in: writer.archive(), limits: Self.limits)

        #expect(entries.count == names.count)
        let wrong = names.indices.filter { entries[names[$0]] != Data("n\n\($0)\n".utf8) }
        #expect(wrong.isEmpty, "entries with other bytes, first five: \(wrong.prefix(5))")
    }
}

/// Two archives another tool wrote, with the entries `Export/Positions.csv` and `Export/Notes.txt`, stored: Python's
/// `zipfile`, to a file and to a stream. The second sets bit 3 and writes the sizes and the CRC-32 after the data.
enum ForeignArchives {
    static let seekable = [
        "UEsDBBQAAAAAAABQh104BZTmIAAAACAAAAAUAAAARXhwb3J0L1Bvc2l0aW9ucy5jc3ZDb21wYW55IE5hbWUsVGl0bGUNCkFjbWUs",
        "Q2xlcmsNClBLAwQUAAAAAAAAUIddRK/cNQgAAAAIAAAAEAAAAEV4cG9ydC9Ob3Rlcy50eHRub3QgcmVhZFBLAQIUAxQAAAAAAABQ",
        "h104BZTmIAAAACAAAAAUAAAAAAAAAAAAAACAAQAAAABFeHBvcnQvUG9zaXRpb25zLmNzdlBLAQIUAxQAAAAAAABQh11Er9w1CAAA",
        "AAgAAAAQAAAAAAAAAAAAAACAAVIAAABFeHBvcnQvTm90ZXMudHh0UEsFBgAAAAACAAIAgAAAAIgAAAAAAA==",
    ]
    static let streamed = [
        "UEsDBBQACAAAAABQh10AAAAAAAAAAAAAAAAUAAAARXhwb3J0L1Bvc2l0aW9ucy5jc3ZDb21wYW55IE5hbWUsVGl0bGUNCkFjbWUs",
        "Q2xlcmsNClBLBwg4BZTmIAAAACAAAABQSwMEFAAIAAAAAFCHXQAAAAAAAAAAAAAAABAAAABFeHBvcnQvTm90ZXMudHh0bm90IHJl",
        "YWRQSwcIRK/cNQgAAAAIAAAAUEsBAhQDFAAIAAAAAFCHXTgFlOYgAAAAIAAAABQAAAAAAAAAAAAAAIABAAAAAEV4cG9ydC9Qb3Np",
        "dGlvbnMuY3N2UEsBAhQDFAAIAAAAAFCHXUSv3DUIAAAACAAAABAAAAAAAAAAAAAAAIABYgAAAEV4cG9ydC9Ob3Rlcy50eHRQSwUG",
        "AAAAAAIAAgCAAAAAqAAAAAAA",
    ]
}
