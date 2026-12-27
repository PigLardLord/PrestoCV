import Foundation

/// The bounds of a reading (R8). The archive's size and its number of entries are checked before its central directory
/// is read; the sizes of the wanted entries before any of their bytes are.
public struct ZipLimits: Hashable, Sendable {
    public let maximumArchiveBytes: Int
    /// Entries in the central directory, wanted or not.
    public let maximumEntries: Int
    /// The bytes of one wanted entry: its inflated size, and its compressed size if it is deflated, each by itself.
    public let maximumEntryBytes: Int
    /// The bytes of the wanted entries together, each counted at the larger of its compressed and inflated sizes.
    public let maximumTotalBytes: Int
    /// The bytes of one wanted entry once read, for each byte it takes in the archive: 200 to 1 for LinkedIn's archive.
    public let maximumCompressionRatio: Int

    public init(
        maximumArchiveBytes: Int, maximumEntries: Int, maximumEntryBytes: Int, maximumTotalBytes: Int,
        maximumCompressionRatio: Int = 200
    ) {
        self.maximumArchiveBytes = maximumArchiveBytes
        self.maximumEntries = maximumEntries
        self.maximumEntryBytes = maximumEntryBytes
        self.maximumTotalBytes = maximumTotalBytes
        self.maximumCompressionRatio = maximumCompressionRatio
    }
}

/// Why an archive gave no entries. A code, never a name from the archive.
public enum ZipFailure: Error, Hashable, Sendable {
    /// The bound of `ZipLimits` that the archive is over.
    public enum Bound: Hashable, Sendable {
        case archiveBytes, entries, entryBytes, totalBytes, compressionRatio
    }

    case tooLarge(Bound)
    /// No ZIP archive, or one whose records lie outside it or contradict each other: a cut download, a damaged file, a
    /// wanted entry whose bytes do not match their CRC-32.
    case damaged
    /// An entry whose name would reach outside its folder if it were ever a path: a `..` part, a leading `/`, a
    /// backslash, a control character. The whole archive is refused, though no name is ever used as a path.
    case unsafeName
    /// Two entries with the same wanted name.
    case duplicateName
    /// A wanted entry is encrypted.
    case encrypted
    /// A wanted entry in a form this reader does not read: compressed in another method than deflate, ZIP64, or an
    /// archive split across disks.
    case unsupported
    /// A wanted entry is a ZIP archive itself.
    case nestedArchive
}

/// Reads the wanted entries of a ZIP archive in memory, within `ZipLimits` (#166). It takes the entries' sizes and
/// places from the central directory and never trusts a local header's; it opens no other entry, follows no path and
/// writes nothing. It reads stored entries, whose bytes are kept as they are, and deflated ones, which `Inflater`
/// inflates within their declared size. The rules are in this folder's README.
public enum ZipReader {

    /// The wanted entries, by their wanted name. An entry is wanted when its name, ignoring case, is one of `names`, at
    /// the root of the archive or in one folder; a name the archive does not hold has no entry. Of two names that
    /// differ only in case, the one that sorts first is the entry's.
    public static func entries(
        named names: Set<String>, in archive: Data, limits: ZipLimits
    ) throws(ZipFailure) -> [String: Data] {
        guard archive.count <= limits.maximumArchiveBytes else { throw .tooLarge(.archiveBytes) }
        let bytes = ByteWindow(archive)
        let end = try EndRecord(in: bytes)
        guard end.entries <= limits.maximumEntries else { throw .tooLarge(.entries) }
        // Two wanted names that differ only in case are one: the first in order names it, whatever the order of the set
        let wanted = Dictionary(names.map { ($0.lowercased(), $0) }, uniquingKeysWith: { min($0, $1) })
        let directory = try bytes.window(end.directory)
        var found: [(name: String, record: CentralRecord)] = []
        var foundNames: Set<String> = []
        var total = 0
        var offsets: [Int] = []
        var position = end.directory.lowerBound
        for _ in 0..<end.entries {
            let record = try CentralRecord(in: directory, at: position)
            position = record.end
            offsets.append(try deviceNumber(record.localHeaderOffset))
            guard let name = record.wantedName(in: wanted) else { continue }
            guard foundNames.insert(name).inserted else { throw .duplicateName }
            try record.checkReadable(limits: limits)
            total += try record.workBytes
            guard total <= limits.maximumTotalBytes else { throw .tooLarge(.totalBytes) }
            found.append((name, record))
        }
        guard position == end.directory.upperBound else { throw .damaged }
        // Each entry's local header is at a place of its own, and a wanted entry's bytes end before the next entry's
        // header, or before the central directory: no entry reaches into another
        offsets.sort()
        guard !zip(offsets, offsets.dropFirst()).contains(where: { $0 == $1 }) else { throw .damaged }
        // The entries' bytes lie before the central directory. Their places are all checked before any is read, in the
        // directory's order: a failure is always the same
        let before = try bytes.window(0..<end.directory.lowerBound)
        let successor = Dictionary(uniqueKeysWithValues: zip(offsets, offsets.dropFirst()))
        var places: [Range<Int>] = []
        for (_, record) in found {
            let next = successor[try deviceNumber(record.localHeaderOffset)] ?? before.count
            places.append(try record.payload(in: before, endingBy: next))
        }
        var entries: [String: Data] = [:]
        for ((name, record), place) in zip(found, places) {
            entries[name] = try record.data(at: place, in: before)
        }
        return entries
    }
}

// MARK: - The records

/// The end of central directory record: where the central directory is, and how many entries it holds.
private struct EndRecord {
    let entries: Int
    let directory: Range<Int>

    private static let signature: UInt32 = 0x0605_4B50
    private static let zip64LocatorSignature: UInt32 = 0x0706_4B50
    private static let size = 22

    init(in bytes: ByteWindow) throws(ZipFailure) {
        // The record ends the archive, after a comment of at most 65,535 bytes: it is looked for there only, and a
        // signature inside the comment is not it, since its comment would not reach the end
        var place = bytes.count - Self.size
        let lowest = max(0, place - 0xFFFF)
        while place >= lowest {
            let commentReachesTheEnd = try Int(bytes.uint16(at: place + 20)) == bytes.count - place - Self.size
            if try bytes.uint32(at: place) == Self.signature, commentReachesTheEnd { break }
            place -= 1
        }
        guard place >= lowest else { throw .damaged }
        let disk = try bytes.uint16(at: place + 4), directoryDisk = try bytes.uint16(at: place + 6)
        let onDisk = try bytes.uint16(at: place + 8), total = try bytes.uint16(at: place + 10)
        let size = try bytes.uint32(at: place + 12), offset = try bytes.uint32(at: place + 16)
        var hasZip64Locator = false
        if place >= 20 { hasZip64Locator = try bytes.uint32(at: place - 20) == Self.zip64LocatorSignature }
        guard !hasZip64Locator, total != 0xFFFF, onDisk != 0xFFFF, size != 0xFFFF_FFFF, offset != 0xFFFF_FFFF else {
            throw .unsupported
        }
        guard disk == 0, directoryDisk == 0, onDisk == total else { throw .unsupported }
        let directoryEnd: Int = try deviceNumber(offset, plus: size)
        guard directoryEnd <= place else { throw .damaged }
        entries = Int(total)
        directory = try deviceNumber(offset)..<directoryEnd
    }
}

/// An entry of the central directory: the fields the reader needs, and where the record ends.
struct CentralRecord {
    let name: [UInt8]
    let flags: UInt16
    let method: UInt16
    let crc: UInt32
    let compressedSize: UInt32
    let uncompressedSize: UInt32
    let diskStart: UInt16
    let localHeaderOffset: UInt32
    let end: Int

    private static let signature: UInt32 = 0x0201_4B50
    private static let localSignature: UInt32 = 0x0403_4B50

    /// The bytes of the entry once read.
    var size: Int { get throws(ZipFailure) { try deviceNumber(uncompressedSize) } }

    /// The bytes the entry's work is bounded by: the larger of its compressed and its inflated size. Every compressed
    /// byte is read, and every inflated one written, so the work follows this number; it counts against the entry's
    /// bound and the total.
    var workBytes: Int { get throws(ZipFailure) { max(try deviceNumber(compressedSize), try size) } }

    private static let stored: UInt16 = 0
    private static let deflated: UInt16 = 8

    init(in directory: ByteWindow, at place: Int) throws(ZipFailure) {
        guard try directory.uint32(at: place) == Self.signature else { throw .damaged }
        flags = try directory.uint16(at: place + 8)
        method = try directory.uint16(at: place + 10)
        crc = try directory.uint32(at: place + 16)
        compressedSize = try directory.uint32(at: place + 20)
        uncompressedSize = try directory.uint32(at: place + 24)
        let nameLength = try Int(directory.uint16(at: place + 28))
        let extraLength = try Int(directory.uint16(at: place + 30))
        let commentLength = try Int(directory.uint16(at: place + 32))
        diskStart = try directory.uint16(at: place + 34)
        localHeaderOffset = try directory.uint32(at: place + 42)
        name = try Array(directory.bytes(place + 46..<place + 46 + nameLength))
        // A record that ends past the directory leaves the walk past its end, and the directory is damaged
        end = place + 46 + nameLength + extraLength + commentLength
        guard Self.isSafe(name) else { throw .unsafeName }
    }

    /// Whether the name could reach nowhere outside its folder, were it a path: no control character or backslash, no
    /// leading slash, no `..` part.
    private static func isSafe(_ name: [UInt8]) -> Bool {
        guard name.first != UInt8(ascii: "/") else { return false }
        guard !name.contains(where: { $0 < 0x20 || $0 == 0x7F || $0 == UInt8(ascii: "\\") }) else { return false }
        let parts = name.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
        return !parts.contains { $0.elementsEqual("..".utf8) }
    }

    /// The wanted name the entry is, if it is one: its last part at the root or in one folder, ignoring case. A name
    /// that is not UTF-8 is no wanted name.
    func wantedName(in wanted: [String: String]) -> String? {
        guard let text = String(validating: name, as: UTF8.self) else { return nil }
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count <= 2, let last = parts.last else { return nil }
        return wanted[last.lowercased()]
    }

    /// Checks, before any of its bytes are read, that a wanted entry is one the reader reads, within the bounds.
    func checkReadable(limits: ZipLimits) throws(ZipFailure) {
        // Bit 0 is encryption, bit 6 strong encryption, and method 99 AES
        guard flags & 0x0041 == 0, method != 99 else { throw .encrypted }
        let isZip64 = [compressedSize, uncompressedSize, localHeaderOffset].contains(0xFFFF_FFFF)
        guard !isZip64, diskStart == 0, method == Self.stored || method == Self.deflated else { throw .unsupported }
        guard method == Self.deflated || compressedSize == uncompressedSize else { throw .damaged }
        // A deflated entry's compressed bytes count against the same bound as its inflated ones: a stream far longer
        // than its size can only be made of blocks that hold nothing, and the work of inflating it follows its length
        guard try workBytes <= limits.maximumEntryBytes else { throw .tooLarge(.entryBytes) }
        // A ratio so large that the product passes Int's range bounds nothing
        let compressed: Int = try deviceNumber(compressedSize)
        let most = compressed.multipliedReportingOverflow(by: limits.maximumCompressionRatio)
        let inflated = try size
        guard most.overflow || inflated <= most.partialValue else { throw .tooLarge(.compressionRatio) }
    }

    /// Where the entry's bytes are, by its local header in the part of the archive before the central directory. The
    /// local header must name the entry and give its method as the central record does, and the bytes must end by
    /// `limit`, the place of the next local header or of the central directory. Unless bit 3 is set, whose writer
    /// leaves the CRC-32 and the sizes out, the local header's must be the central record's.
    func payload(in archive: ByteWindow, endingBy limit: Int) throws(ZipFailure) -> Range<Int> {
        let place: Int = try deviceNumber(localHeaderOffset)
        // Before anything is added to it: a place beyond the archive holds no header
        guard place < archive.count else { throw .damaged }
        guard try archive.uint32(at: place) == Self.localSignature else { throw .damaged }
        guard try archive.uint16(at: place + 8) == method else { throw .damaged }
        if try archive.uint16(at: place + 6) & 0x0008 == 0 {
            guard try archive.uint32(at: place + 14) == crc, try archive.uint32(at: place + 18) == compressedSize,
                try archive.uint32(at: place + 22) == uncompressedSize else { throw .damaged }
        }
        let nameLength = try Int(archive.uint16(at: place + 26))
        let extraLength = try Int(archive.uint16(at: place + 28))
        guard try Array(archive.bytes(place + 30..<place + 30 + nameLength)) == name else { throw .damaged }
        let start = place + 30 + nameLength + extraLength
        let compressed: Int = try deviceNumber(compressedSize)
        // Written as a difference, which cannot overflow as the sum could
        guard compressed <= limit - start else { throw .damaged }
        return start..<start + compressed
    }

    /// The entry's bytes, once their place is checked: a deflated entry's inflated, then checked as a stored one's.
    func data(at place: Range<Int>, in archive: ByteWindow) throws(ZipFailure) -> Data {
        let data = method == Self.deflated
            ? try Inflater.inflate(archive.slice(place), size: size)
            : try archive.bytes(place)
        guard !data.starts(with: [0x50, 0x4B, 0x03, 0x04]) else { throw .nestedArchive }
        guard CRC32.checksum(data) == crc else { throw .damaged }
        return data
    }
}

// MARK: - Bytes

/// A part of the archive's bytes, by places from the archive's start. A read outside the part is a damaged archive.
struct ByteWindow {
    private let data: Data
    let range: Range<Int>

    init(_ data: Data) {
        self.data = data
        range = 0..<data.count
    }

    private init(data: Data, range: Range<Int>) {
        self.data = data
        self.range = range
    }

    var count: Int { range.count }

    func window(_ part: Range<Int>) throws(ZipFailure) -> ByteWindow {
        try check(part)
        return ByteWindow(data: data, range: part)
    }

    /// A little-endian number of two bytes.
    func uint16(at place: Int) throws(ZipFailure) -> UInt16 {
        UInt16(try littleEndian(at: place, bytes: 2))
    }

    /// A little-endian number of four bytes.
    func uint32(at place: Int) throws(ZipFailure) -> UInt32 {
        UInt32(try littleEndian(at: place, bytes: 4))
    }

    /// A copy of the bytes of a part, indexed from 0.
    func bytes(_ part: Range<Int>) throws(ZipFailure) -> Data {
        Data(try slice(part))
    }

    /// The bytes of a part without a copy, indexed as in the archive's `Data`.
    func slice(_ part: Range<Int>) throws(ZipFailure) -> Data {
        try check(part)
        return data[(data.startIndex + part.lowerBound)..<(data.startIndex + part.upperBound)]
    }

    private func littleEndian(at place: Int, bytes count: Int) throws(ZipFailure) -> UInt64 {
        try check(place..<place + count)
        let start = data.startIndex + place
        return (0..<count).reduce(0) { value, byte in value | UInt64(data[start + byte]) << (8 * byte) }
    }

    private func check(_ part: Range<Int>) throws(ZipFailure) {
        guard part.lowerBound >= range.lowerBound, part.upperBound <= range.upperBound else { throw .damaged }
    }
}

/// The CRC-32 of the ZIP format (ISO 3309, reflected polynomial 0xEDB88320), a byte at a time from a table.
enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { byte in
        (0..<8).reduce(UInt32(byte)) { crc, _ in crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
    }

    static func checksum(_ data: Data) -> UInt32 {
        ~data.reduce(0xFFFF_FFFF) { crc, byte in table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
    }
}

// MARK: - The numbers of this device

/// A number of the archive, or the sum of two, as one of the device's own (#831). A ZIP archive states its sizes and
/// places in 32 bits, which the `Int` of a 32-bit device does not all hold: one that does not fit names no place this
/// device can read, so the archive is damaged.
func deviceNumber<Number: FixedWidthInteger>(
    _ first: UInt32, plus second: UInt32 = 0, as: Number.Type = Number.self
) throws(ZipFailure) -> Number {
    guard let first = Number(exactly: first), let second = Number(exactly: second) else { throw .damaged }
    let (sum, overflows) = first.addingReportingOverflow(second)
    guard !overflows else { throw .damaged }
    return sum
}
