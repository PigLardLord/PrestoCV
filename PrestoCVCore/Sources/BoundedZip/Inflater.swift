import Foundation

/// Inflates a raw DEFLATE stream (RFC 1951) in memory, within the size its entry declares (#166). It reads stored blocks
/// and blocks of fixed and dynamic Huffman codes, decoding a code a bit at a time as zlib's reference decoder `puff`
/// does. This folder's README lists what it accepts and refuses.
///
/// - The output is one buffer of the declared size that never grows: a byte, a copy or a stored block that would pass
///   it throws, so a stream that holds more than it declares (a ZIP bomb) stops there. `ZipReader` has held the
///   declared size to the entry's bytes, the total and the ratio before any byte of the entry is read. The result is a
///   `Data` copied once from that buffer, so the peak is twice the declared size.
/// - A stream that breaks the format throws `damaged`, and nothing traps: every index is checked before use.
/// - Its work is bounded by the stream's bits and the declared size: each code reads a bit at least, and each copy
///   writes the output.
struct Inflater {
    private var reader: BitReader
    /// The declared size's bytes, written in place: the array never grows, and a write past it would trap.
    private var output: [UInt8]
    private var produced = 0

    /// The bytes the stream inflates to, exactly `size` of them.
    static func inflate(_ stream: Data, size: Int) throws(ZipFailure) -> Data {
        var inflater = Inflater(reader: BitReader(stream), size: size)
        try inflater.blocks()
        return Data(inflater.output)
    }

    private init(reader: BitReader, size: Int) {
        self.reader = reader
        output = Array(repeating: 0, count: size)
    }

    private var room: Int { output.count - produced }

    private mutating func write(_ byte: UInt8) {
        output[produced] = byte
        produced += 1
    }

    /// The blocks up to the last one, which fills the declared size and ends the stream: a byte after it is damage.
    private mutating func blocks() throws(ZipFailure) {
        var isLast = false
        while !isLast {
            isLast = try reader.bits(1) == 1
            switch try reader.bits(2) {
            case 0:
                try storedBlock()
            case 1:
                try codedBlock(literals: Self.fixedLiterals, distances: Self.fixedDistances)
            case 2:
                let codes = try dynamicCodes()
                try codedBlock(literals: codes.literals, distances: codes.distances)
            default:
                throw .damaged
            }
        }
        guard room == 0, reader.isAtEnd else { throw .damaged }
    }

    /// A stored block (RFC 1951, 3.2.4): from the next byte, its length, the length's complement, then its bytes.
    private mutating func storedBlock() throws(ZipFailure) {
        reader.skipToByte()
        let length = try reader.bits(16)
        guard try reader.bits(16) == length ^ Self.maximumStoredLength, length <= room else { throw .damaged }
        for byte in try reader.bytes(length) { write(byte) }
    }

    /// A block of Huffman codes (RFC 1951, 3.2.5): bytes, and copies of earlier output, up to the end-of-block code.
    private mutating func codedBlock(literals: HuffmanCode, distances: HuffmanCode) throws(ZipFailure) {
        var symbol = try literals.symbol(from: &reader)
        while symbol != Self.endOfBlock {
            if symbol < Self.endOfBlock {
                guard room > 0 else { throw .damaged }
                write(UInt8(symbol))
            } else {
                // The fixed code has two length codes (286, 287) and two distance codes (30, 31) no stream uses
                let lengthCode = symbol - Self.endOfBlock - 1
                guard lengthCode < Self.lengthBases.count else { throw .damaged }
                let length = try Self.lengthBases[lengthCode] + reader.bits(Self.lengthExtraBits[lengthCode])
                let distanceCode = try distances.symbol(from: &reader)
                guard distanceCode < Self.distanceBases.count else { throw .damaged }
                let distance = try Self.distanceBases[distanceCode] + reader.bits(Self.distanceExtraBits[distanceCode])
                guard distance <= produced, length <= room else { throw .damaged }
                // A copy longer than its distance repeats the bytes it has just copied, so it goes a byte at a time
                for _ in 0..<length { write(output[produced - distance]) }
            }
            symbol = try literals.symbol(from: &reader)
        }
    }

    // MARK: Dynamic codes (RFC 1951, 3.2.7)

    /// The codes of a dynamic block, from its header.
    private mutating func dynamicCodes() throws(ZipFailure) -> (literals: HuffmanCode, distances: HuffmanCode) {
        let literalCount = try reader.bits(5) + 257
        let distanceCount = try reader.bits(5) + 1
        let codeLengthCount = try reader.bits(4) + 4
        guard literalCount <= Self.maximumLiteralCodes, distanceCount <= Self.maximumDistanceCodes else { throw .damaged }
        let lengths = try codeLengths(total: literalCount + distanceCount, headerCount: codeLengthCount)
        let literals = HuffmanCode(lengths: lengths[..<literalCount])
        let distances = HuffmanCode(lengths: lengths[literalCount...])
        try Self.check(literals: literals, distances: distances)
        return (literals, distances)
    }

    /// The lengths of `total` codes, read with the code length code, whose own lengths come first, `headerCount` of them.
    private mutating func codeLengths(total: Int, headerCount: Int) throws(ZipFailure) -> [Int] {
        var codeLengthLengths = Array(repeating: 0, count: Self.codeLengthSymbols)
        for symbol in Self.codeLengthOrder.prefix(headerCount) { codeLengthLengths[symbol] = try reader.bits(3) }
        let codeLengthCode = HuffmanCode(lengths: codeLengthLengths)
        guard codeLengthCode.isComplete else { throw .damaged }
        var lengths: [Int] = []
        lengths.reserveCapacity(total)
        while lengths.count < total {
            let symbol = try codeLengthCode.symbol(from: &reader)
            if symbol < Self.repeatPrevious {
                lengths.append(symbol)
                continue
            }
            let length: Int, times: Int
            switch symbol {
            case Self.repeatPrevious:
                guard let previous = lengths.last else { throw .damaged }
                length = previous
                times = try 3 + reader.bits(2)
            case Self.repeatZeroShort:
                length = 0
                times = try 3 + reader.bits(3)
            default:
                length = 0
                times = try 11 + reader.bits(7)
            }
            guard times <= total - lengths.count else { throw .damaged }
            lengths += repeatElement(length, count: times)
        }
        return lengths
    }

    /// The only incomplete codes the format allows: one code of one bit, and for distances no code at all.
    private static func check(literals: HuffmanCode, distances: HuffmanCode) throws(ZipFailure) {
        guard literals.isComplete || literals.isOneBit else { throw .damaged }
        guard distances.isComplete || distances.isOneBit || distances.isEmpty else { throw .damaged }
    }

    // MARK: The format's tables (RFC 1951, 3.2.5 to 3.2.7)

    /// The fixed literal and length code: 288 symbols, of 8, 9, 7 and 8 bits.
    private static let fixedLiterals = HuffmanCode(lengths: Array(repeating: 8, count: 144)
        + Array(repeating: 9, count: 112) + Array(repeating: 7, count: 24) + Array(repeating: 8, count: 8))
    /// The fixed distance code: 32 symbols of 5 bits, a complete code.
    private static let fixedDistances = HuffmanCode(lengths: Array(repeating: 5, count: 32))
    private static let lengthBases = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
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
    private static let endOfBlock = 256
    private static let maximumLiteralCodes = 286
    private static let maximumDistanceCodes = 30
    private static let maximumStoredLength = 0xFFFF
    /// The symbols of the code length code: the lengths 0 to 15, and the three repeats (RFC 1951, 3.2.7).
    private static let codeLengthSymbols = 19
    private static let repeatPrevious = 16
    private static let repeatZeroShort = 17
    /// The order of the code length code's lengths in a dynamic block's header.
    private static let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
}

/// A canonical Huffman code (RFC 1951, 3.2.2), from the lengths of its symbols' codes, 0 to 15 bits: how many codes
/// each length has, and the symbols in the order of their codes.
private struct HuffmanCode {
    /// The longest code, in bits.
    static let maximumLength = 15

    /// The number of codes of each length, by length (the count of length 0 is the symbols that have no code).
    let counts: [Int]
    let symbols: [Int]
    /// The codes the lengths leave unused, in units of a code of 15 bits: 0 for a complete code, more for an incomplete
    /// one, less for an over-subscribed one, which no stream can hold.
    private let unused: Int

    init(lengths: some Collection<Int>) {
        var counts = Array(repeating: 0, count: Self.maximumLength + 1)
        for length in lengths { counts[length] += 1 }
        // Each length doubles the codes left and takes its own; once over-subscribed, the code stays so
        var unused = 1
        for length in 1...Self.maximumLength { unused = unused * 2 - counts[length] }
        var next = Array(repeating: 0, count: Self.maximumLength + 1)
        for length in 1..<Self.maximumLength { next[length + 1] = next[length] + counts[length] }
        var symbols = Array(repeating: 0, count: lengths.count - counts[0])
        for (symbol, length) in zip(0..., lengths) where length > 0 {
            symbols[next[length]] = symbol
            next[length] += 1
        }
        self.counts = counts
        self.symbols = symbols
        self.unused = unused
    }

    var isComplete: Bool { unused == 0 }
    /// One code, of one bit: the incomplete code the format allows for one symbol.
    var isOneBit: Bool { symbols.count == 1 && counts[1] == 1 }
    var isEmpty: Bool { symbols.isEmpty }

    /// The symbol of the next code in `reader`, a bit at a time, its highest bit first: the codes of each length are
    /// consecutive numbers after those of the shorter lengths, so a code is found by its length and its place among
    /// them (`puff`).
    func symbol(from reader: inout BitReader) throws(ZipFailure) -> Int {
        var value = 0, first = 0, index = 0
        for length in 1...Self.maximumLength {
            value |= try reader.bits(1)
            let count = counts[length]
            // `value` is never under `first`: a shorter code would have matched
            if value < first + count { return symbols[index + value - first] }
            index += count
            first = (first + count) << 1
            value <<= 1
        }
        // A code of none of the lengths: one that an incomplete code leaves unused
        throw .damaged
    }
}

/// The bits of a DEFLATE stream, each byte's lowest bit first (RFC 1951, 3.1.1). A read past the stream's end throws
/// `damaged`. The stream is the archive's own bytes, never copied.
private struct BitReader {
    private let stream: Data
    private var next: Data.Index
    /// Bits read from the stream and not used yet, fewer than 8 between two reads.
    private var buffer = 0
    private var count = 0

    init(_ stream: Data) {
        self.stream = stream
        next = stream.startIndex
    }

    /// Whether every byte of the stream is read: the bits left are the last byte's.
    var isAtEnd: Bool { next == stream.endIndex }

    /// A number of `width` bits, 0 to 16, its lowest bit first.
    mutating func bits(_ width: Int) throws(ZipFailure) -> Int {
        while count < width {
            guard next < stream.endIndex else { throw .damaged }
            buffer |= Int(stream[next]) << count
            next += 1
            count += 8
        }
        let value = buffer & ((1 << width) - 1)
        buffer >>= width
        count -= width
        return value
    }

    /// Leaves the bits left of the current byte: a stored block's length starts at a byte.
    mutating func skipToByte() {
        buffer = 0
        count = 0
    }

    /// The next `length` bytes, after `skipToByte()`.
    mutating func bytes(_ length: Int) throws(ZipFailure) -> Data {
        guard length <= stream.endIndex - next else { throw .damaged }
        defer { next += length }
        return stream[next..<next + length]
    }
}
