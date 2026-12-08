public import Foundation

/// Builds a ZIP archive in memory, as the format lays it out (PKWARE's APPNOTE): each entry's local header and its
/// bytes, then the central directory, then the end record. Every field can be given the value a damaged or hostile
/// archive holds; a field left as it is gets the value a writer would write. Every archive it builds is invented.
public struct ZipWriter: Sendable {

    /// An entry and the fields of its two headers.
    public struct Entry: Sendable {
        public var name: [UInt8]
        public var data: Data
        public var method: UInt16 = 0
        public var flags: UInt16 = 0
        /// Nil: the CRC-32 of the data.
        public var crc: UInt32?
        /// Nil: the size of the data.
        public var compressedSize: UInt32?
        /// Nil: the size of the data.
        public var uncompressedSize: UInt32?
        /// Nil: the CRC-32 of the central record.
        public var localCRC: UInt32?
        /// Nil: the compressed size of the central record.
        public var localCompressedSize: UInt32?
        /// Nil: the size of the central record.
        public var localUncompressedSize: UInt32?
        /// Nil: the name of the central record.
        public var localName: [UInt8]?
        /// Nil: the method of the central record.
        public var localMethod: UInt16?
        public var localSignature: UInt32 = 0x0403_4B50
        public var centralSignature: UInt32 = 0x0201_4B50
        public var diskStart: UInt16 = 0
        /// Nil: where its local header is.
        public var localHeaderOffset: UInt32?
        public var extra: [UInt8] = []
        public var comment: [UInt8] = []

        public init(_ name: String, _ data: Data) {
            self.init(bytes: Array(name.utf8), data)
        }

        public init(_ name: String, _ text: String) {
            self.init(bytes: Array(name.utf8), Data(text.utf8))
        }

        public init(bytes name: [UInt8], _ data: Data) {
            self.name = name
            self.data = data
        }

        /// A deflated entry (method 8): `stream` is its bytes in the archive, and its headers give the CRC-32 and the
        /// size of `original`, what the stream inflates to.
        public init(_ name: String, deflated stream: Data, of original: Data) {
            self.init(bytes: Array(name.utf8), stream)
            method = 8
            crc = ZipWriter.crc32(original)
            uncompressedSize = UInt32(original.count)
        }
    }

    public var entries: [Entry]
    public var comment: [UInt8] = []
    public var endSignature: UInt32 = 0x0605_4B50
    public var diskNumber: UInt16 = 0
    public var centralDirectoryDisk: UInt16 = 0
    /// Nil: the number of entries.
    public var entriesOnDisk: UInt16?
    /// Nil: the number of entries.
    public var totalEntries: UInt16?
    /// Nil: the size of the central directory.
    public var centralDirectorySize: UInt32?
    /// Nil: where the central directory is.
    public var centralDirectoryOffset: UInt32?
    /// Bytes between the last entry and the central directory.
    public var gap: [UInt8] = []
    /// Writes a ZIP64 end locator before the end record, as a ZIP64 archive does.
    public var zip64Locator = false
    /// Nil: the central directory lists the entries in the order of their local headers. Otherwise the indices of
    /// `entries`, in the order the central directory lists them.
    public var centralOrder: [Int]?

    public init(_ entries: [Entry]) {
        self.entries = entries
    }

    /// The archive's bytes.
    public func archive() -> Data {
        var bytes: [UInt8] = []
        var offsets: [UInt32] = []
        for entry in entries {
            offsets.append(UInt32(bytes.count))
            let name = entry.localName ?? entry.name
            bytes += Self.le(entry.localSignature) + Self.le(UInt16(20)) + Self.le(entry.flags)
            bytes += Self.le(entry.localMethod ?? entry.method) + Self.le(UInt16(0)) + Self.le(UInt16(0x21))
            bytes += Self.le(entry.localCRC ?? entry.crc ?? Self.crc32(entry.data))
            bytes += Self.le(entry.localCompressedSize ?? entry.compressedSize ?? UInt32(entry.data.count))
            bytes += Self.le(entry.localUncompressedSize ?? entry.uncompressedSize ?? UInt32(entry.data.count))
            bytes += Self.le(UInt16(name.count)) + Self.le(UInt16(0)) + name + entry.data
        }
        bytes += gap
        let directoryStart = bytes.count
        for index in centralOrder ?? Array(entries.indices) {
            let entry = entries[index], offset = offsets[index]
            bytes += Self.le(entry.centralSignature) + Self.le(UInt16(20)) + Self.le(UInt16(20)) + Self.le(entry.flags)
            bytes += Self.le(entry.method) + Self.le(UInt16(0)) + Self.le(UInt16(0x21))
            bytes += Self.le(entry.crc ?? Self.crc32(entry.data))
            bytes += Self.le(entry.compressedSize ?? UInt32(entry.data.count))
            bytes += Self.le(entry.uncompressedSize ?? UInt32(entry.data.count))
            bytes += Self.le(UInt16(entry.name.count)) + Self.le(UInt16(entry.extra.count))
            bytes += Self.le(UInt16(entry.comment.count)) + Self.le(entry.diskStart)
            bytes += Self.le(UInt16(0)) + Self.le(UInt32(0))
            bytes += Self.le(entry.localHeaderOffset ?? offset) + entry.name + entry.extra + entry.comment
        }
        let directorySize = bytes.count - directoryStart
        if zip64Locator {
            bytes += Self.le(UInt32(0x0706_4B50)) + Self.le(UInt32(0))
            bytes += Array(repeating: 0, count: 8) + Self.le(UInt32(1))
        }
        bytes += Self.le(endSignature) + Self.le(diskNumber) + Self.le(centralDirectoryDisk)
        bytes += Self.le(entriesOnDisk ?? UInt16(entries.count)) + Self.le(totalEntries ?? UInt16(entries.count))
        bytes += Self.le(centralDirectorySize ?? UInt32(directorySize))
        bytes += Self.le(centralDirectoryOffset ?? UInt32(directoryStart))
        bytes += Self.le(UInt16(comment.count)) + comment
        return Data(bytes)
    }

    /// The CRC-32 of the format (ISO 3309), bit by bit: slow, and written apart from the reader's own table.
    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        return ~crc
    }

    private static func le(_ value: UInt16) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8(value >> 8)]
    }

    private static func le(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8(value >> 24)]
    }
}
