public import Foundation

/// Writes a raw DEFLATE stream (RFC 1951) bit by bit: stored, fixed and dynamic blocks as a compressor writes them, and
/// every field of them with the value a damaged or hostile stream holds. It compresses nothing by itself: the test says
/// what each block holds. It is written apart from the reader's inflater, from the RFC's tables. Every stream is invented.
public struct DeflateWriter: Sendable {

    /// What a block of codes holds: a byte, or a copy of `length` bytes (3 to 258) from `distance` bytes back (1 to 32,768).
    public enum Symbol: Sendable, Hashable {
        case literal(UInt8)
        case copy(length: Int, distance: Int)
    }

    /// One code length of a dynamic block's header, as the code length code writes it (RFC 1951, 3.2.7).
    public enum CodeLength: Sendable, Hashable {
        /// A length from 0 to 15 (symbols 0 to 15).
        case length(Int)
        /// The previous length, 3 to 6 times (symbol 16).
        case previous(times: Int)
        /// Zero, 3 to 10 times (symbol 17) or 11 to 138 times (symbol 18).
        case zeros(times: Int)
    }

    private var bytes: [UInt8] = []
    private var buffer = 0
    private var count = 0

    public init() {}

    /// The stream's bytes, the last one filled up with zero bits.
    public var data: Data {
        Data(count > 0 ? bytes + [UInt8(buffer)] : bytes)
    }

    // MARK: Bits

    /// `width` bits of `value`, its lowest bit first, as the format writes a number.
    public mutating func bits(_ value: Int, width: Int) {
        for bit in 0..<width {
            buffer |= ((value >> bit) & 1) << count
            count += 1
            if count == 8 {
                bytes.append(UInt8(buffer))
                buffer = 0
                count = 0
            }
        }
    }

    /// A Huffman code of `length` bits, its highest bit first, as the format writes a code.
    public mutating func code(_ code: Int, length: Int) {
        for bit in stride(from: length - 1, through: 0, by: -1) { bits(code >> bit, width: 1) }
    }

    /// Zero bits up to the next byte, as before a stored block's lengths.
    public mutating func alignToByte() {
        if count > 0 { bits(0, width: 8 - count) }
    }

    /// A block's header: whether it is the last one, and its type (0 stored, 1 fixed codes, 2 dynamic codes, 3 none).
    public mutating func header(final: Bool, type: Int) {
        bits(final ? 1 : 0, width: 1)
        bits(type, width: 2)
    }

    // MARK: Blocks

    /// A stored block: its length and the length's complement, then the bytes. A nil length or complement is what a
    /// writer writes.
    public mutating func stored(_ data: [UInt8], final: Bool, length: Int? = nil, complement: Int? = nil) {
        header(final: final, type: 0)
        alignToByte()
        let length = length ?? data.count
        bits(length, width: 16)
        bits(complement ?? (~length & 0xFFFF), width: 16)
        for byte in data { bits(Int(byte), width: 8) }
    }

    /// A block of the fixed codes, ended by the end-of-block code.
    public mutating func fixed(_ symbols: [Symbol], final: Bool) {
        header(final: final, type: 1)
        write(symbols, literals: Self.fixedLiteralLengths, distances: Array(repeating: 5, count: 32))
    }

    /// The fixed code of a literal or length symbol (0 to 287), with no extra bits.
    public mutating func fixedCode(literalOrLength symbol: Int) {
        code(Self.codes(Self.fixedLiteralLengths)[symbol], length: Self.fixedLiteralLengths[symbol])
    }

    /// A block of dynamic codes made for its symbols: every symbol it uses gets a code, the most frequent the shortest,
    /// and the code lengths are written with repeats where they repeat.
    public mutating func dynamic(_ symbols: [Symbol], final: Bool) {
        var literalUses: [Int: Int] = [256: 1], distanceUses: [Int: Int] = [:]
        for symbol in symbols {
            switch symbol {
            case .literal(let byte): literalUses[Int(byte), default: 0] += 1
            case .copy(let length, let distance):
                literalUses[Self.lengthCode(length).symbol, default: 0] += 1
                distanceUses[Self.distanceCode(distance).symbol, default: 0] += 1
            }
        }
        let literals = Self.balancedLengths(Self.byUse(literalUses), alphabet: (literalUses.keys.max() ?? 0) + 1)
        let distances = Self.balancedLengths(Self.byUse(distanceUses), alphabet: (distanceUses.keys.max() ?? 0) + 1)
        dynamicHeader(final: final, literalLengths: literals, distanceLengths: distances)
        write(symbols, literals: literals, distances: distances)
    }

    /// A dynamic block's header for these code lengths, whatever they are: complete codes, or the incomplete,
    /// over-subscribed or empty ones of a damaged stream. The code length code is made for them.
    public mutating func dynamicHeader(final: Bool, literalLengths: [Int], distanceLengths: [Int]) {
        let lengths = Self.runs(literalLengths + distanceLengths)
        var uses: [Int: Int] = [:]
        for length in lengths { uses[Self.codeLengthSymbol(length).symbol, default: 0] += 1 }
        // A complete code length code needs two symbols at least: a one-symbol code gets an unused second one
        if uses.count == 1, let only = uses.keys.first { uses[only == 0 ? 1 : 0] = 0 }
        dynamicHeader(
            final: final, literalCount: literalLengths.count, distanceCount: distanceLengths.count, lengths: lengths,
            codeLengthLengths: Self.balancedLengths(Self.byUse(uses), alphabet: 19)
        )
    }

    /// A dynamic block's header with every field as given: the counts, the code length code's lengths (19, by symbol)
    /// and how many of them are written (4 to 19, in the format's order; nil: up to the last that is not zero), and
    /// the code lengths. Each code length is written with the code of `codeLengthLengths`, and needs one.
    public mutating func dynamicHeader(
        final: Bool, literalCount: Int, distanceCount: Int, lengths: [CodeLength], codeLengthLengths: [Int],
        codeLengthCount: Int? = nil
    ) {
        header(final: final, type: 2)
        bits(literalCount - 257, width: 5)
        bits(distanceCount - 1, width: 5)
        let inOrder = Self.codeLengthOrder.map { codeLengthLengths[$0] }
        let written = codeLengthCount ?? max(4, (inOrder.lastIndex { $0 != 0 } ?? 0) + 1)
        bits(written - 4, width: 4)
        for length in inOrder.prefix(written) { bits(length, width: 3) }
        let codes = Self.codes(codeLengthLengths)
        for length in lengths {
            let (symbol, extra, width) = Self.codeLengthSymbol(length)
            code(codes[symbol], length: codeLengthLengths[symbol])
            bits(extra, width: width)
        }
    }

    /// The symbols with the codes of these lengths, then the end-of-block code.
    public mutating func write(_ symbols: [Symbol], literals: [Int], distances: [Int]) {
        let literalCodes = Self.codes(literals), distanceCodes = Self.codes(distances)
        for symbol in symbols {
            switch symbol {
            case .literal(let byte):
                code(literalCodes[Int(byte)], length: literals[Int(byte)])
            case .copy(let length, let distance):
                let lengthCode = Self.lengthCode(length), distanceCode = Self.distanceCode(distance)
                code(literalCodes[lengthCode.symbol], length: literals[lengthCode.symbol])
                bits(lengthCode.extra, width: lengthCode.width)
                code(distanceCodes[distanceCode.symbol], length: distances[distanceCode.symbol])
                bits(distanceCode.extra, width: distanceCode.width)
            }
        }
        code(literalCodes[256], length: literals[256])
    }

    // MARK: Codes

    /// The lengths of the fixed literal and length code (RFC 1951, 3.2.6).
    public static let fixedLiteralLengths = Array(repeating: 8, count: 144) + Array(repeating: 9, count: 112)
        + Array(repeating: 7, count: 24) + Array(repeating: 8, count: 8)

    /// The codes of a canonical Huffman code by its lengths (RFC 1951, 3.2.2); a symbol of length 0 gets 0.
    public static func codes(_ lengths: [Int]) -> [Int] {
        var counts = Array(repeating: 0, count: 16)
        for length in lengths where length > 0 { counts[length] += 1 }
        var next = Array(repeating: 0, count: 16)
        var code = 0
        for length in 1..<16 {
            code = (code + counts[length - 1]) << 1
            next[length] = code
        }
        return lengths.map { length in
            guard length > 0 else { return 0 }
            defer { next[length] += 1 }
            return next[length]
        }
    }

    /// Lengths of a complete code for `symbols` (the first the shortest) in an alphabet of `alphabet` symbols: with
    /// k symbols, 2^(p+1) - k of them get p bits and the others p + 1, where 2^p <= k < 2^(p+1). A single symbol
    /// gets one bit, the only incomplete code the format allows; no symbol, no code.
    public static func balancedLengths(_ symbols: [Int], alphabet: Int) -> [Int] {
        var lengths = Array(repeating: 0, count: alphabet)
        guard symbols.count > 1 else {
            for symbol in symbols { lengths[symbol] = 1 }
            return lengths
        }
        var power = 0
        while 1 << (power + 1) <= symbols.count { power += 1 }
        let short = (1 << (power + 1)) - symbols.count
        for (index, symbol) in symbols.enumerated() { lengths[symbol] = index < short ? power : power + 1 }
        return lengths
    }

    /// The symbols by their uses, the most used first, then by symbol.
    private static func byUse(_ uses: [Int: Int]) -> [Int] {
        uses.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    /// The code lengths with their runs as a compressor writes them: three zeros or more as one repeat of zeros, and a
    /// length that repeats four times or more as itself and repeats of the previous one.
    private static func runs(_ lengths: [Int]) -> [CodeLength] {
        var result: [CodeLength] = []
        var index = 0
        while index < lengths.count {
            let value = lengths[index]
            var run = 1
            while index + run < lengths.count, lengths[index + run] == value { run += 1 }
            if value == 0, run >= 3 {
                let times = min(run, 138)
                result.append(.zeros(times: times))
                index += times
            } else if value != 0, run >= 4 {
                let times = min(run - 1, 6)
                result += [.length(value), .previous(times: times)]
                index += 1 + times
            } else {
                result.append(.length(value))
                index += 1
            }
        }
        return result
    }

    private static func codeLengthSymbol(_ length: CodeLength) -> (symbol: Int, extra: Int, width: Int) {
        switch length {
        case .length(let value): (value, 0, 0)
        case .previous(let times): (16, times - 3, 2)
        case .zeros(let times) where times <= 10: (17, times - 3, 3)
        case .zeros(let times): (18, times - 11, 7)
        }
    }

    /// The order of the code length code's lengths in a dynamic block's header.
    private static let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
    private static let lengthBases = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
    ]
    private static let lengthWidths = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distanceBases = [
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097,
        6145, 8193, 12289, 16385, 24577,
    ]
    private static let distanceWidths = [
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
    ]

    /// The length symbol (257 to 285) of a copy's length, and its extra bits.
    private static func lengthCode(_ length: Int) -> (symbol: Int, extra: Int, width: Int) {
        let index = lengthBases.lastIndex { $0 <= length } ?? 0
        return (257 + index, length - lengthBases[index], lengthWidths[index])
    }

    /// The distance symbol (0 to 29) of a copy's distance, and its extra bits.
    private static func distanceCode(_ distance: Int) -> (symbol: Int, extra: Int, width: Int) {
        let index = distanceBases.lastIndex { $0 <= distance } ?? 0
        return (index, distance - distanceBases[index], distanceWidths[index])
    }
}
