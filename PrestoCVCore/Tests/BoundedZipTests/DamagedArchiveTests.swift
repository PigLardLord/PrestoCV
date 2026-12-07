import BoundedZipTestSupport
import Foundation
import Testing
@testable import BoundedZip

/// Archives that are damaged, hostile or in a form the reader does not read (#166): each is refused with its code, and
/// none is read in part. Every archive is invented, built here.
@Suite("Refusing a damaged or hostile ZIP archive")
struct DamagedArchiveTests {

    private static let positions = "Company Name,Title\nEsempio,Infermiera\n"

    private static func archive(_ change: ArchiveChange) -> ZipWriter {
        var writer = ZipWriter([ZipWriter.Entry("Notes.txt", "first"), ZipWriter.Entry("Export/Positions.csv", positions)])
        change.change(&writer)
        return writer
    }

    // MARK: Structure

    @Test("Bytes that are no archive are damaged, and so is every cut of an archive")
    func noArchive() throws {
        let junk = [Data(), Data("Company Name,Title".utf8), Data(repeating: 0x50, count: 70_000)]
        for data in junk {
            #expect(throws: ZipFailure.damaged) { try ZipReader.entries(named: ["a"], in: data, limits: ZipReaderTests.limits) }
        }
        var writer = ZipWriter([ZipWriter.Entry("Positions.csv", Self.positions)])
        writer.comment = Array("an archive's comment".utf8)
        let whole = writer.archive()
        for length in 0..<whole.count {
            #expect(throws: ZipFailure.damaged) {
                try ZipReader.entries(named: ["Positions.csv"], in: whole.prefix(length), limits: ZipReaderTests.limits)
            }
        }
    }

    static let damagedDirectories = [
        ArchiveChange(name: "the directory starts past the end record") { $0.centralDirectoryOffset = 10_000 },
        ArchiveChange(name: "the directory runs into the end record") { $0.centralDirectorySize = 10_000 },
        ArchiveChange(name: "a record has no signature") { $0.entries[1].centralSignature = 0x0403_4B50 },
        ArchiveChange(name: "fewer entries than records") { $0.totalEntries = 1; $0.entriesOnDisk = 1 },
        ArchiveChange(name: "more entries than records") { $0.totalEntries = 3; $0.entriesOnDisk = 3 },
        ArchiveChange(name: "the last record's comment runs past the directory") {
            $0.entries[1].comment = Array(repeating: 0x20, count: 10)
            // Two records of 46 bytes and their names of 9 and 20, then 5 bytes of the comment
            $0.centralDirectorySize = 126
        },
        ArchiveChange(name: "the last record is cut") { $0.centralDirectorySize = 75 },
    ]

    @Test("A central directory outside the archive, or whose records do not fill it exactly, is damaged", arguments: damagedDirectories)
    func damagedDirectory(_ change: ArchiveChange) {
        #expect(throws: ZipFailure.damaged) { try ZipReaderTests.read(Self.archive(change)) }
    }

    static let damagedEntries = [
        ArchiveChange(name: "the local header has no signature") { $0.entries[1].localSignature = 0x0201_4B50 },
        ArchiveChange(name: "the local header names another entry") { $0.entries[1].localName = Array("Export/Positions.cs_".utf8) },
        ArchiveChange(name: "the local header gives another method") { $0.entries[1].localMethod = 8 },
        ArchiveChange(name: "the local header lies in the central directory") { $0.entries[1].localHeaderOffset = 1_000 },
        ArchiveChange(name: "the bytes run into the central directory") {
            $0.entries[1].compressedSize = UInt32(positions.utf8.count + 1)
            $0.entries[1].uncompressedSize = UInt32(positions.utf8.count + 1)
        },
        ArchiveChange(name: "the bytes run into the next entry") {
            $0.entries[0] = ZipWriter.Entry("Positions.csv", positions)
            $0.entries[0].compressedSize = UInt32(positions.utf8.count + 4)
            $0.entries[0].uncompressedSize = UInt32(positions.utf8.count + 4)
            $0.entries[1] = ZipWriter.Entry("Notes.txt", "second")
        },
        ArchiveChange(name: "stored bytes whose two sizes differ, the CRC-32 that of the shorter") {
            $0.entries[1].uncompressedSize = 7
            $0.entries[1].crc = ZipWriter.crc32(Data("Company".utf8))
        },
        ArchiveChange(name: "stored bytes whose compressed size is the larger, the CRC-32 that of all of them") {
            $0.entries[1].uncompressedSize = 7
        },
        ArchiveChange(name: "a wrong CRC-32") { $0.entries[1].crc = ZipWriter.crc32(Data("another text".utf8)) },
    ]

    @Test("A wanted entry whose headers contradict each other, the archive or its bytes is damaged", arguments: damagedEntries)
    func damagedEntry(_ change: ArchiveChange) {
        #expect(throws: ZipFailure.damaged) { try ZipReaderTests.read(Self.archive(change)) }
    }

    // MARK: Overlapping entries

    /// An archive of `Positions.csv` then `Profile.csv`, and the bytes that run from the first one's data to the end of
    /// the second one's, as a forger would claim them for the first (the second's local header lies inside them).
    private static func overlapping(extraBytes: Int? = nil) -> (writer: ZipWriter, claimed: Data) {
        let profile = ZipWriter.Entry("Profile.csv", "Address,Birth Date\nVia Esempio 1,1980-01-01\n")
        var writer = ZipWriter([ZipWriter.Entry("Positions.csv", Self.positions), profile])
        let honest = writer.archive()
        let start = 30 + "Positions.csv".utf8.count
        let reach = extraBytes.map { Self.positions.utf8.count + $0 }
            ?? Self.positions.utf8.count + 30 + "Profile.csv".utf8.count + profile.data.count
        let claimed = honest.subdata(in: start..<start + reach)
        writer.entries[0].compressedSize = UInt32(claimed.count)
        writer.entries[0].uncompressedSize = UInt32(claimed.count)
        writer.entries[0].crc = ZipWriter.crc32(claimed)
        return (writer, claimed)
    }

    @Test("A wanted entry whose sizes and CRC-32 are forged to cover the next entry is refused, and none of it is returned")
    func forgedSizesCoveringTheNextEntry() {
        let (writer, claimed) = Self.overlapping()
        #expect(claimed.count > Self.positions.utf8.count)

        #expect(throws: ZipFailure.damaged) {
            try ZipReader.entries(named: ["Positions.csv"], in: writer.archive(), limits: ZipReaderTests.limits)
        }
    }

    @Test("A wanted entry whose range reaches into any later entry's local header is refused, wanted or not")
    func rangeReachingIntoALocalHeader() {
        for reach in [1, 4, 30] {
            let (writer, _) = Self.overlapping(extraBytes: reach)
            for names in [Set(["Positions.csv"]), ["Positions.csv", "Profile.csv"]] {
                #expect(throws: ZipFailure.damaged) {
                    try ZipReader.entries(named: names, in: writer.archive(), limits: ZipReaderTests.limits)
                }
            }
        }
    }

    @Test("Two entries whose local headers are at one place are refused, though neither is wanted")
    func coincidingLocalHeaders() {
        var writer = ZipWriter([
            ZipWriter.Entry("Notes.txt", "first"), ZipWriter.Entry("Other.txt", "second"),
            ZipWriter.Entry("Positions.csv", Self.positions),
        ])
        writer.entries[1].localHeaderOffset = 0

        #expect(throws: ZipFailure.damaged) { try ZipReaderTests.read(writer) }
    }

    static let contradictingLocalHeaders = [
        ArchiveChange(name: "another CRC-32") { $0.entries[1].localCRC = 0x1234_5678 },
        ArchiveChange(name: "another compressed size") { $0.entries[1].localCompressedSize = 5 },
        ArchiveChange(name: "another size") { $0.entries[1].localUncompressedSize = 5 },
    ]

    @Test("A local header whose CRC-32 or sizes differ from the central record's is damaged, when bit 3 is not set", arguments: contradictingLocalHeaders)
    func localHeaderContradictsTheDirectory(_ change: ArchiveChange) {
        #expect(throws: ZipFailure.damaged) { try ZipReaderTests.read(Self.archive(change)) }
    }

    @Test("With bit 3 set the local header's CRC-32 and sizes are not read, and the entry reads", arguments: contradictingLocalHeaders)
    func localHeaderOfAStreamedEntry(_ change: ArchiveChange) throws {
        let streamed = ArchiveChange(name: change.name) {
            change.change(&$0)
            $0.entries[1].flags = 0x0008
        }

        #expect(ZipReaderTests.texts(try ZipReaderTests.read(Self.archive(streamed))) == ["Positions.csv": Self.positions])
    }

    @Test("Several entries, wanted and not, each ending where the next one's header begins, all read")
    func severalEntries() throws {
        let archive = ZipWriter([
            ZipWriter.Entry("Notes.txt", "first"), ZipWriter.Entry("Positions.csv", Self.positions),
            ZipWriter.Entry("Empty.txt", ""), ZipWriter.Entry("Export/Skills.csv", "Name\nCucito\n"),
            ZipWriter.Entry("Profile.csv", "Address\nVia Esempio 1\n"),
        ])

        #expect(ZipReaderTests.texts(try ZipReaderTests.read(archive)) == [
            "Positions.csv": Self.positions, "Skills.csv": "Name\nCucito\n",
        ])
    }

    // MARK: Forms it does not read

    static let unsupported = [
        ArchiveChange(name: "a ZIP64 end locator") { $0.zip64Locator = true },
        ArchiveChange(name: "ZIP64's count of entries") { $0.totalEntries = 0xFFFF; $0.entriesOnDisk = 0xFFFF },
        ArchiveChange(name: "ZIP64's count of entries on the disk") { $0.entriesOnDisk = 0xFFFF },
        ArchiveChange(name: "ZIP64's size of the directory") { $0.centralDirectorySize = 0xFFFF_FFFF },
        ArchiveChange(name: "ZIP64's place of the directory") { $0.centralDirectoryOffset = 0xFFFF_FFFF },
        ArchiveChange(name: "a second disk") { $0.diskNumber = 1 },
        ArchiveChange(name: "the directory on a second disk") { $0.centralDirectoryDisk = 1 },
        ArchiveChange(name: "entries on other disks") { $0.entriesOnDisk = 1 },
        ArchiveChange(name: "a wanted entry in Deflate64") { $0.entries[1].method = 9 },
        ArchiveChange(name: "a wanted entry in bzip2") { $0.entries[1].method = 12 },
        ArchiveChange(name: "a wanted entry in LZMA") { $0.entries[1].method = 14 },
        ArchiveChange(name: "ZIP64's compressed size") { $0.entries[1].compressedSize = 0xFFFF_FFFF },
        ArchiveChange(name: "ZIP64's size") { $0.entries[1].uncompressedSize = 0xFFFF_FFFF },
        ArchiveChange(name: "ZIP64's place of the local header") { $0.entries[1].localHeaderOffset = 0xFFFF_FFFF },
        ArchiveChange(name: "a wanted entry on another disk") { $0.entries[1].diskStart = 1 },
    ]

    @Test("A ZIP64 archive, one split across disks, or a wanted entry in another form than stored or deflated is not read", arguments: unsupported)
    func unsupportedForm(_ change: ArchiveChange) {
        #expect(throws: ZipFailure.unsupported) { try ZipReaderTests.read(Self.archive(change)) }
    }

    // MARK: Hostile entries

    @Test("A name that could reach outside its folder refuses the whole archive, wanted or not", arguments: [
        "../Positions.csv", "Export/../../Positions.csv", "Export/..", "/Positions.csv", "\\Positions.csv",
        "Export\\Positions.csv", "Positions\u{0}.csv", "Positions.csv\u{1F}", "Notes\u{7F}",
    ])
    func unsafeName(_ name: String) {
        let change = ArchiveChange(name: name) { $0.entries[0].name = Array(name.utf8) }

        #expect(throws: ZipFailure.unsafeName) { try ZipReaderTests.read(Self.archive(change)) }
    }

    @Test("A name with two dots inside a part is safe, and an unwanted one is not read")
    func dotsInsideAName() throws {
        let archive = ZipWriter([ZipWriter.Entry("..Export/a..b.csv", "x"), ZipWriter.Entry("Positions.csv", Self.positions)])

        #expect(ZipReaderTests.texts(try ZipReaderTests.read(archive)) == ["Positions.csv": Self.positions])
    }

    @Test("Two entries with one wanted name, whatever their folder or case, refuse the archive")
    func duplicateName() {
        let archive = ZipWriter([ZipWriter.Entry("Positions.csv", "a"), ZipWriter.Entry("Export/POSITIONS.csv", "b")])

        #expect(throws: ZipFailure.duplicateName) { try ZipReaderTests.read(archive) }
    }

    static let encrypted = [
        ArchiveChange(name: "encryption") { $0.entries[1].flags = 0x0001 },
        ArchiveChange(name: "strong encryption") { $0.entries[1].flags = 0x0040 },
        ArchiveChange(name: "AES") { $0.entries[1].method = 99 },
    ]

    @Test("An encrypted wanted entry refuses the archive", arguments: encrypted)
    func encryptedEntry(_ change: ArchiveChange) {
        #expect(throws: ZipFailure.encrypted) { try ZipReaderTests.read(Self.archive(change)) }
    }

    @Test("An encrypted or nested entry that is not wanted is never opened")
    func unwantedEntriesAreNotOpened() throws {
        var locked = ZipWriter.Entry("Private.csv", "secret")
        locked.flags = 0x0001
        let nested = ZipWriter.Entry("Other.zip", ZipWriter([ZipWriter.Entry("Positions.csv", "inner")]).archive())
        let archive = ZipWriter([locked, nested, ZipWriter.Entry("Positions.csv", Self.positions)])

        #expect(ZipReaderTests.texts(try ZipReaderTests.read(archive)) == ["Positions.csv": Self.positions])
    }

    @Test("A wanted entry that is an archive itself is refused, not opened")
    func nestedArchive() {
        let inner = ZipWriter([ZipWriter.Entry("Positions.csv", Self.positions)]).archive()

        #expect(throws: ZipFailure.nestedArchive) { try ZipReaderTests.read(ZipWriter([ZipWriter.Entry("Positions.csv", inner)])) }
    }

    // MARK: The checksum

    @Test("The CRC-32 gives the standard check values")
    func checkValues() {
        #expect(CRC32.checksum(Data()) == 0)
        #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
        #expect(CRC32.checksum(Data("The quick brown fox jumps over the lazy dog".utf8)) == 0x414F_A339)
    }
}
