import BoundedZipTestSupport
import Foundation
import Testing
@testable import BoundedZip

/// Reading the deflated entries (method 8) of a ZIP archive (#166): each is inflated within its declared size, which the
/// entry's bounds and the compression ratio hold before any of its bytes are read, and its CRC-32 is checked on the
/// inflated bytes. Every archive is invented, built here or written by another tool.
@Suite("Reading a ZIP archive's deflated entries")
struct DeflatedArchiveTests {

    static let limits = ZipReaderTests.limits

    /// `InflaterTests.rows` as zlib deflated them at level 9: 389 bytes for 2,369.
    static var rows: Data {
        get throws { try #require(Data(base64Encoded: ZlibStreams.rowsLevel9.joined())) }
    }

    static func read(_ entries: [ZipWriter.Entry], limits: ZipLimits = limits) throws(ZipFailure) -> [String: Data] {
        try ZipReaderTests.read(ZipWriter(entries), limits: limits)
    }

    static func limits(ratio: Int) -> ZipLimits {
        ZipLimits(
            maximumArchiveBytes: limits.maximumArchiveBytes, maximumEntries: limits.maximumEntries,
            maximumEntryBytes: limits.maximumEntryBytes, maximumTotalBytes: limits.maximumTotalBytes,
            maximumCompressionRatio: ratio
        )
    }

    @Test("Archives another tool deflated read the same: Python's zipfile to a file and to a stream, Info-ZIP's zip to a stream")
    func archivesOfAnotherTool() throws {
        for archive in [ForeignDeflatedArchives.seekable, ForeignDeflatedArchives.streamed, ForeignDeflatedArchives.infoZip] {
            let data = try #require(Data(base64Encoded: archive.joined()))
            #expect(data[data.startIndex + 8] == 8, "the first entry is deflated")
            let entries = try ZipReader.entries(named: ["Positions.csv", "Notes.csv"], in: data, limits: Self.limits)
            #expect(ZipReaderTests.texts(entries) == ["Positions.csv": "Company Name,Title\r\nAcme,Clerk\r\n"])
        }
    }

    @Test("Every cut of a deflated archive is damaged")
    func deflatedArchiveCut() throws {
        let whole = try #require(Data(base64Encoded: ForeignDeflatedArchives.seekable.joined()))

        for length in 0..<whole.count {
            #expect(throws: ZipFailure.damaged, "cut at \(length)") {
                try ZipReader.entries(named: ["Positions.csv"], in: whole.prefix(length), limits: Self.limits)
            }
        }
    }

    @Test("Deflated wanted entries are inflated beside stored ones, an empty one too; an unwanted one is never opened")
    func deflatedEntries() throws {
        var empty = DeflateWriter()
        empty.fixed([], final: true)
        var unwanted = ZipWriter.Entry("Connections.csv", deflated: Data("no stream".utf8), of: Data("never read".utf8))
        unwanted.crc = 0
        let entries = try Self.read([
            ZipWriter.Entry("Notes.txt", "first"),
            ZipWriter.Entry("Positions.csv", deflated: try Self.rows, of: InflaterTests.rows),
            unwanted,
            ZipWriter.Entry("Export/Skills.csv", "Name\nCucito\n"),
            ZipWriter.Entry("Languages.csv", deflated: empty.data, of: Data()),
        ])

        #expect(entries == [
            "Positions.csv": InflaterTests.rows, "Skills.csv": Data("Name\nCucito\n".utf8), "Languages.csv": Data(),
        ])
    }

    @Test("With bit 3 set, a deflated entry's local header leaves its CRC-32 and sizes out, and the entry reads")
    func streamedDeflatedEntry() throws {
        var entry = ZipWriter.Entry("Positions.csv", deflated: try Self.rows, of: InflaterTests.rows)
        entry.flags = 0x0008
        (entry.localCRC, entry.localCompressedSize, entry.localUncompressedSize) = (0, 0, 0)

        #expect(try Self.read([entry, ZipWriter.Entry("Notes.txt", "after")]) == ["Positions.csv": InflaterTests.rows])
    }

    static let damagedEntries = [
        ArchiveChange(name: "the CRC-32 of the deflated bytes, not of the inflated ones") {
            $0.entries[0].crc = ZipWriter.crc32($0.entries[0].data)
        },
        ArchiveChange(name: "a size a byte larger than the stream gives") { $0.entries[0].uncompressedSize = 2_370 },
        ArchiveChange(name: "a size a byte smaller than the stream gives") { $0.entries[0].uncompressedSize = 2_368 },
        ArchiveChange(name: "deflated bytes that run into the next entry's local header") { $0.entries[0].compressedSize = 389 + 4 },
        ArchiveChange(name: "deflated bytes that run into the central directory") {
            $0.entries[1].compressedSize = UInt32($0.entries[1].data.count + 1)
        },
    ]

    @Test("A deflated entry whose CRC-32 or size does not match its inflated bytes, or whose bytes reach into another, is damaged", arguments: damagedEntries)
    func damagedEntry(_ change: ArchiveChange) throws {
        var writer = ZipWriter([
            ZipWriter.Entry("Positions.csv", deflated: try Self.rows, of: InflaterTests.rows),
            ZipWriter.Entry("Skills.csv", deflated: try Self.rows, of: InflaterTests.rows),
        ])
        change.change(&writer)

        #expect(throws: ZipFailure.damaged) { try ZipReaderTests.read(writer) }
    }

    @Test("Every cut of a deflated entry's bytes is damaged, its CRC-32 and size those of the whole")
    func everyCutOfAnEntry() throws {
        let stream = try Self.rows

        for length in 0..<stream.count {
            let entry = ZipWriter.Entry("Positions.csv", deflated: stream.prefix(length), of: InflaterTests.rows)
            // No byte that inflates to bytes is over any ratio
            let failure: ZipFailure = length == 0 ? .tooLarge(.compressionRatio) : .damaged
            #expect(throws: failure, "cut at \(length)") {
                try Self.read([entry, ZipWriter.Entry("Notes.txt", "after")], limits: Self.limits(ratio: 1_000_000))
            }
        }
    }

    @Test("A deflated entry whose stream is forged to run into the next entry's local header is refused, though it would inflate")
    func streamCoveringTheNextHeader() {
        // A stored block whose length takes the next local header's signature too: with its sizes and CRC-32 forged to
        // match, the stream is whole and inflates, but its bytes reach past the place of the next entry
        let claimed = InflaterTests.short + [0x50, 0x4B, 0x03, 0x04]
        var stream = DeflateWriter()
        stream.stored(Array(claimed), final: true)
        var forged = ZipWriter.Entry("Positions.csv", deflated: stream.data.dropLast(4), of: claimed)
        forged.compressedSize = UInt32(stream.data.count)

        #expect(throws: ZipFailure.damaged) { try Self.read([forged, ZipWriter.Entry("Notes.txt", "after")]) }
    }

    // MARK: The compressed size

    /// `count` non-final dynamic blocks that hold no symbol, then an empty last block of fixed codes. Each dynamic block
    /// is 2,286 bits at most and rebuilds its tables when inflated; the blocks follow each other bit by bit.
    static func emptyDynamicBlocks(_ count: Int) -> Data {
        var writer = DeflateWriter()
        var literals = Array(repeating: 0, count: 257)
        literals[0] = 1
        literals[256] = 1
        for _ in 0..<count {
            writer.dynamicHeader(final: false, literalLengths: literals, distanceLengths: [1, 1])
            writer.write([], literals: literals, distances: [1, 1])
        }
        writer.fixed([], final: true)
        return writer.data
    }

    @Test("A deflated entry that declares nothing and holds well-formed empty blocks is refused before it is inflated")
    func emptyBlocksAreRefused() {
        let stream = Self.emptyDynamicBlocks(200)
        let entry = ZipWriter.Entry("Positions.csv", deflated: stream, of: Data())

        #expect(stream.count > CentralRecord.mostDeflatedBytes(forSize: 0))
        #expect(throws: Never.self) { try Inflater.inflate(stream, size: 0) }
        #expect(throws: ZipFailure.damaged) { try Self.read([entry]) }
    }

    @Test("A real writer's empty blocks, a sync flush's and a partial flush's, still read")
    func flushBlocksRead() throws {
        var stream = DeflateWriter()
        stream.fixed([.literal(0x41)], final: false)
        stream.stored([], final: false)
        stream.fixed([], final: false)
        stream.fixed([.literal(0x42)], final: true)

        #expect(try Self.read([ZipWriter.Entry("Positions.csv", deflated: stream.data, of: Data("AB".utf8))])
            == ["Positions.csv": Data("AB".utf8)])
    }

    @Test("The most compressed bytes of a size: an eighth more than the size, and the slack of a dynamic block's header")
    func mostCompressedBytes() {
        // 3 + 5 + 5 + 4 bits, 19 code length lengths of 3 bits, and 286 + 30 code lengths of at most 7 bits
        let headerBits = 3 + 5 + 5 + 4 + 19 * 3 + (286 + 30) * 7
        #expect(headerBits == 2_286)
        #expect(CentralRecord.deflatedSlack >= (headerBits + 7) / 8 + 5)
        #expect(CentralRecord.mostDeflatedBytes(forSize: 0) == CentralRecord.deflatedSlack)
        #expect(CentralRecord.mostDeflatedBytes(forSize: 800) == 800 + 100 + CentralRecord.deflatedSlack)
        #expect(CentralRecord.mostDeflatedBytes(forSize: .max) == .max)
    }

    @Test("A compressed size exactly at the most is read, and one over it is refused before the stream is read")
    func compressedSizeBoundary() throws {
        let size = 800, most = CentralRecord.mostDeflatedBytes(forSize: size)
        // Empty stored blocks of 5 bytes pad a valid stream of the whole text up to the bound
        let padding = (most - (size + 5)) / 5
        #expect(size + 5 + padding * 5 == most)
        var writer = DeflateWriter()
        for _ in 0..<padding { writer.stored([], final: false) }
        writer.stored(Array(repeating: 0x41, count: size), final: true)
        let text = Data(repeating: 0x41, count: size)
        let atBound = ZipWriter.Entry("Positions.csv", deflated: writer.data, of: text)
        // One byte over: a byte of nothing after the stream, which the inflater would refuse as damage too: the
        // failure is the same, so the boundary itself is held by `mostDeflatedBytes` above and the first line here
        var over = atBound
        over.data = writer.data + [0]
        over.compressedSize = UInt32(most + 1)

        #expect(writer.data.count == most)
        #expect(try Self.read([atBound], limits: Self.limits(ratio: 1_000)) == ["Positions.csv": text])
        #expect(throws: ZipFailure.damaged) { try Self.read([over], limits: Self.limits(ratio: 1_000)) }
    }

    // MARK: The ratio

    @Test("The ratio of LinkedIn's archive is 200 to 1 unless the caller gives another")
    func defaultRatio() {
        #expect(Self.limits.maximumCompressionRatio == 200)
    }

    @Test("A deflated entry is read at the ratio of its sizes, and refused under it")
    func ratioBoundary() throws {
        // 2,369 bytes from 389: more than 6 to 1, less than 7 to 1
        let entry = ZipWriter.Entry("Positions.csv", deflated: try Self.rows, of: InflaterTests.rows)

        #expect(try Self.read([entry], limits: Self.limits(ratio: 7)) == ["Positions.csv": InflaterTests.rows])
        #expect(throws: ZipFailure.tooLarge(.compressionRatio)) { try Self.read([entry], limits: Self.limits(ratio: 6)) }
    }

    @Test("An entry over the ratio is refused by its sizes before its bytes are read; one at the ratio reaches its bytes")
    func ratioBeforeTheBytes() {
        var over = ZipWriter.Entry("Positions.csv", deflated: Data(repeating: 0xFF, count: 10), of: Data())
        over.uncompressedSize = 2_001
        var at = over
        at.uncompressedSize = 2_000

        #expect(throws: ZipFailure.tooLarge(.compressionRatio)) { try Self.read([over], limits: Self.limits(ratio: 200)) }
        #expect(throws: ZipFailure.damaged) { try Self.read([at], limits: Self.limits(ratio: 200)) }
    }

    @Test("A ratio whose product with the compressed size passes Int's range bounds nothing")
    func ratioWithoutOverflow() throws {
        // The product wraps to a large number for an odd compressed size (389), to a negative one for an even one (40)
        let short = try #require(Data(base64Encoded: ZlibStreams.shortLevel6.joined()))
        for (stream, text) in [(try Self.rows, InflaterTests.rows), (short, InflaterTests.short)] {
            let entry = ZipWriter.Entry("Positions.csv", deflated: stream, of: text)
            #expect(try Self.read([entry], limits: Self.limits(ratio: .max)) == ["Positions.csv": text])
        }
    }

    @Test("A stored entry is at 1 to 1")
    func storedEntryRatio() throws {
        let entries = try Self.read([ZipWriter.Entry("Positions.csv", "Name\n")], limits: Self.limits(ratio: 1))

        #expect(ZipReaderTests.texts(entries) == ["Positions.csv": "Name\n"])
    }

    // MARK: Bombs

    @Test("A bomb that declares 5 MB and holds 100 MB is refused at its declared size")
    func bombDeclaringLess() {
        var bomb = ZipWriter.Entry("Positions.csv", deflated: InflaterTests.bomb(holding: 100_000_000), of: Data())
        bomb.uncompressedSize = 5_000_000

        #expect(throws: ZipFailure.damaged) { try Self.read([bomb]) }
    }

    @Test("A bomb that declares what it holds is refused by the entry's bytes, or by the ratio, before it is inflated")
    func bombDeclaringWhatItHolds() {
        var hundred = ZipWriter.Entry("Positions.csv", deflated: InflaterTests.bomb(holding: 100_000_000), of: Data())
        hundred.uncompressedSize = 100_000_000
        var one = ZipWriter.Entry("Positions.csv", deflated: InflaterTests.bomb(holding: 1_000_000), of: Data())
        one.uncompressedSize = 1_000_000

        #expect(throws: ZipFailure.tooLarge(.entryBytes)) { try Self.read([hundred]) }
        #expect(throws: ZipFailure.tooLarge(.compressionRatio)) { try Self.read([one]) }
    }

    @Test("Deflated entries count by their declared sizes against the total, before any is inflated")
    func bombsAgainstTheTotal() {
        let entries = ["Positions.csv", "Skills.csv", "Education.csv"].map { name in
            var bomb = ZipWriter.Entry(name, deflated: InflaterTests.bomb(holding: 4_000_000), of: Data())
            bomb.uncompressedSize = 4_000_000
            return bomb
        }

        #expect(throws: ZipFailure.tooLarge(.totalBytes)) { try Self.read(entries, limits: Self.limits(ratio: 10_000)) }
    }

    // MARK: Nested archives

    @Test("A deflated wanted entry that inflates to an archive is refused, not opened, among other wanted entries")
    func nestedDeflatedArchive() {
        let inner = ZipWriter([ZipWriter.Entry("Positions.csv", "Company Name\nEsempio\n")]).archive()
        var stream = DeflateWriter()
        stream.fixed(inner.map { .literal($0) }, final: true)

        #expect(throws: ZipFailure.nestedArchive) {
            try Self.read([
                ZipWriter.Entry("Skills.csv", "Name\nCucito\n"),
                ZipWriter.Entry("Positions.csv", deflated: stream.data, of: inner),
            ])
        }
    }
}

/// Three archives another tool deflated, with the entries `Export/Positions.csv` and `Export/Notes.txt` (the texts of
/// `ForeignArchives`): Python 3.14's `zipfile` with `ZIP_DEFLATED` at level 9, to a file (`seekable`) and to a stream
/// that cannot seek (`streamed`, bit 3 and a data descriptor after each entry), and Info-ZIP's `zip 3.0`
/// (`zip -X -9 -q -D - Export/Positions.csv Export/Notes.txt | cat`, `infoZip`, which writes to a pipe as a stream).
enum ForeignDeflatedArchives {
    static let seekable = [
        "UEsDBBQAAAAIAABQh104BZTmIAAAACAAAAAUAAAARXhwb3J0L1Bvc2l0aW9ucy5jc3Zzzs8tSMyrVPBLzE3VCcksyUnl5XJMBrKd",
        "c1KLsnm5AFBLAwQUAAAACAAAUIddRK/cNQoAAAAIAAAAEAAAAEV4cG9ydC9Ob3Rlcy50eHTLyy9RKEpNTAEAUEsBAhQDFAAAAAgA",
        "AFCHXTgFlOYgAAAAIAAAABQAAAAAAAAAAAAAAIABAAAAAEV4cG9ydC9Qb3NpdGlvbnMuY3N2UEsBAhQDFAAAAAgAAFCHXUSv3DUK",
        "AAAACAAAABAAAAAAAAAAAAAAAIABUgAAAEV4cG9ydC9Ob3Rlcy50eHRQSwUGAAAAAAIAAgCAAAAAigAAAAAA",
    ]
    static let streamed = [
        "UEsDBBQACAAIAABQh10AAAAAAAAAAAAAAAAUAAAARXhwb3J0L1Bvc2l0aW9ucy5jc3Zzzs8tSMyrVPBLzE3VCcksyUnl5XJMBrKd",
        "c1KLsnm5AFBLBwg4BZTmIAAAACAAAABQSwMEFAAIAAgAAFCHXQAAAAAAAAAAAAAAABAAAABFeHBvcnQvTm90ZXMudHh0y8svUShK",
        "TUwBAFBLBwhEr9w1CgAAAAgAAABQSwECFAMUAAgACAAAUIddOAWU5iAAAAAgAAAAFAAAAAAAAAAAAAAAgAEAAAAARXhwb3J0L1Bv",
        "c2l0aW9ucy5jc3ZQSwECFAMUAAgACAAAUIddRK/cNQoAAAAIAAAAEAAAAAAAAAAAAAAAgAFiAAAARXhwb3J0L05vdGVzLnR4dFBL",
        "BQYAAAAAAgACAIAAAACqAAAAAAA=",
    ]
    static let infoZip = [
        "UEsDBBQACAAIAABQh10AAAAAAAAAACAAAAAUAAAARXhwb3J0L1Bvc2l0aW9ucy5jc3Zzzs8tSMyrVPBLzE3VCcksyUnl5XJMBrKd",
        "c1KLsnm5AFBLBwg4BZTmIAAAACAAAABQSwMEFAAIAAgAAFCHXQAAAAAAAAAACAAAABAAAABFeHBvcnQvTm90ZXMudHh0y8svUShK",
        "TUwBAFBLBwhEr9w1CgAAAAgAAABQSwECHgMUAAgACAAAUIddOAWU5iAAAAAgAAAAFAAAAAAAAAABAAAAtIEAAAAARXhwb3J0L1Bv",
        "c2l0aW9ucy5jc3ZQSwECHgMUAAgACAAAUIddRK/cNQoAAAAIAAAAEAAAAAAAAAABAAAAtIFiAAAARXhwb3J0L05vdGVzLnR4dFBL",
        "BQYAAAAAAgACAIAAAACqAAAAAAA=",
    ]
}
