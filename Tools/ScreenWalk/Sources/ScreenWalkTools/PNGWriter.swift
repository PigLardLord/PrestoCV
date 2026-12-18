import Foundation

/// Writes the diff pictures: 8-bit RGBA, every row in the Up filter, so that a row equal to the one above is zeros, in
/// one IDAT chunk of a zlib stream that `FixedDeflate` compresses.
public enum PNGWriter {

    /// A PNG file of `width` by `height` pixels, `samples` holding their red, green, blue and alpha row by row.
    public static func rgba(width: Int, height: Int, samples: [UInt8]) -> Data {
        let stride = width * 4
        var rows = [UInt8](repeating: 0, count: height * (1 + stride))
        samples.withUnsafeBufferPointer { samples in
            rows.withUnsafeMutableBufferPointer { rows in
                for y in 0..<height {
                    let row = y * (1 + stride), start = y * stride
                    rows[row] = upFilter
                    for i in 0..<stride {
                        rows[row + 1 + i] = samples[start + i] &- (y > 0 ? samples[start + i - stride] : 0)
                    }
                }
            }
        }
        let header = bigEndian(UInt32(width)) + bigEndian(UInt32(height)) + Data([8, 6, 0, 0, 0])
        let stream = Data(zlibHeader) + FixedDeflate.compress(rows) + bigEndian(Checksum.adler32(Data(rows)))
        return Data(signature) + chunk("IHDR", header) + chunk("IDAT", stream) + chunk("IEND", Data())
    }

    private static func chunk(_ type: String, _ data: Data) -> Data {
        let type = Data(type.utf8)
        let crc = Checksum.crc32(data, continuing: Checksum.crc32(type))
        return bigEndian(UInt32(data.count)) + type + data + bigEndian(crc)
    }

    private static func bigEndian(_ value: UInt32) -> Data {
        Data([UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)])
    }

    private static let signature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
    private static let upFilter: UInt8 = 2
    /// DEFLATE, a window of 32 KB, no preset dictionary, the fastest level; its check bits make it a multiple of 31.
    private static let zlibHeader: [UInt8] = [0x78, 0x01]
}

/// A DEFLATE encoder (RFC 1951) small enough to check by reading: one last block in the fixed codes, where each byte is
/// a literal unless it starts a run of 3 bytes or more that repeats the byte 1 or 4 bytes before it (a channel of the
/// same value, or the same pixel), which is a copy of up to 258 bytes. With the Up filter, a screen's even areas are
/// such runs.
enum FixedDeflate {

    static func compress(_ bytes: [UInt8]) -> Data {
        var writer = BitWriter()
        writer.write(lastFixedBlock, width: 3)
        bytes.withUnsafeBufferPointer { bytes in
            var index = 0
            while index < bytes.count {
                let run = longestRun(in: bytes, at: index)
                if run.length >= shortestCopy {
                    writer.copy(length: run.length, distance: run.distance)
                    index += run.length
                } else {
                    writer.symbol(Int(bytes[index]))
                    index += 1
                }
            }
        }
        writer.symbol(endOfBlock)
        return writer.finish()
    }

    /// The longest run at `index` that repeats the bytes 1 or 4 before, up to the longest copy.
    private static func longestRun(
        in bytes: UnsafeBufferPointer<UInt8>, at index: Int
    ) -> (length: Int, distance: Int) {
        var best = (length: 0, distance: 1)
        for distance in runDistances where index >= distance {
            var length = 0
            while length < longestCopy, index + length < bytes.count,
                bytes[index + length] == bytes[index + length - distance] {
                length += 1
            }
            if length > best.length { best = (length, distance) }
        }
        return best
    }

    // MARK: The format's numbers (RFC 1951, 3.2.5 and 3.2.6)

    /// The header bits of the last block, in the fixed codes: 1, then the type 01, lowest bit first.
    private static let lastFixedBlock = 0b011
    static let endOfBlock = 256
    private static let shortestCopy = 3
    private static let longestCopy = 258
    private static let runDistances = [1, 4]
}

/// The bits of a DEFLATE stream, each byte's lowest bit first; a Huffman code goes highest bit first.
private struct BitWriter {
    private var bytes: [UInt8] = []
    private var buffer: UInt64 = 0
    private var count = 0

    /// `width` bits of `value`, its lowest bit first, as the format writes a number.
    mutating func write(_ value: Int, width: Int) {
        buffer |= UInt64(value) << UInt64(count)
        count += width
        while count >= 8 {
            bytes.append(UInt8(buffer & 0xFF))
            buffer >>= 8
            count -= 8
        }
    }

    /// The fixed code of a literal, a length or the end of a block (0 to 285).
    mutating func symbol(_ symbol: Int) {
        let code = Self.literalCodes[symbol]
        write(code.bits, width: code.width)
    }

    /// A copy of `length` bytes (3 to 258) from `distance` bytes back (1 to 32,768): the length's code and extra bits,
    /// then the distance's.
    mutating func copy(length: Int, distance: Int) {
        let lengthCode = Self.lengthBases.lastIndex { $0 <= length } ?? 0
        symbol(FixedDeflate.endOfBlock + 1 + lengthCode)
        write(length - Self.lengthBases[lengthCode], width: Self.lengthExtraBits[lengthCode])
        let distanceCode = Self.distanceBases.lastIndex { $0 <= distance } ?? 0
        write(Self.reversed(distanceCode, width: 5), width: 5)
        write(distance - Self.distanceBases[distanceCode], width: Self.distanceExtraBits[distanceCode])
    }

    /// The stream, its last byte filled up with zero bits.
    mutating func finish() -> Data {
        if count > 0 { bytes.append(UInt8(buffer & 0xFF)) }
        return Data(bytes)
    }

    /// `width` bits of `value` in the other order, so that a code written lowest bit first goes highest bit first.
    private static func reversed(_ value: Int, width: Int) -> Int {
        (0..<width).reduce(0) { $0 << 1 | (value >> $1 & 1) }
    }

    /// The fixed code of each literal and length symbol (RFC 1951, 3.2.6), reversed for writing: 0 to 143 in 8 bits
    /// from 0x30, 144 to 255 in 9 bits from 0x190, 256 to 279 in 7 bits from 0, 280 to 287 in 8 bits from 0xC0.
    private static let literalCodes: [(bits: Int, width: Int)] = (0..<288).map { symbol in
        let (code, width) = switch symbol {
        case 0...143: (0x30 + symbol, 8)
        case 144...255: (0x190 + symbol - 144, 9)
        case 256...279: (symbol - 256, 7)
        default: (0xC0 + symbol - 280, 8)
        }
        return (reversed(code, width: width), width)
    }
    private static let lengthBases = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227,
        258,
    ]
    private static let lengthExtraBits = [
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
    ]
    private static let distanceBases = [
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097,
        6145, 8193, 12289, 16385, 24577,
    ]
    private static let distanceExtraBits = [
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
    ]
}
