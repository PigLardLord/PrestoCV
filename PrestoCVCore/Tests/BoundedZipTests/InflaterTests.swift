import BoundedZipTestSupport
import Foundation
import Testing
@testable import BoundedZip

/// A stream `DeflateWriter` wrote, and the size it declares.
struct DeflateCase: Sendable, CustomTestStringConvertible {
    let name: String
    let stream: Data
    let size: Int
    var testDescription: String { name }

    init(_ name: String, size: Int = 3, _ write: (inout DeflateWriter) -> Void) {
        var writer = DeflateWriter()
        write(&writer)
        self.name = name
        stream = writer.data
        self.size = size
    }
}

/// Inflating a raw DEFLATE stream (RFC 1951) within its declared size (#166). The streams come from zlib (`ZlibStreams`)
/// or are written bit by bit with `DeflateWriter`; every text is invented.
@Suite("Inflating a DEFLATE stream within its declared size")
struct InflaterTests {

    /// The text of `ZlibStreams`: a header and 60 invented rows, 2,369 bytes.
    static let rows = Data(("Company Name,Title,Location,Started On\n"
        + (0..<60).map { "Azienda Esempio \($0),Ruolo \($0 % 7),Torino,\(2000 + $0 % 20)\n" }.joined()).utf8)
    static let short = Data("Company Name,Title\nEsempio,Infermiera\n".utf8)

    static func literals(_ text: String) -> [DeflateWriter.Symbol] {
        text.utf8.map { .literal($0) }
    }

    /// What the symbols give, copy by copy, as the format defines a copy (RFC 1951, 3.2.3).
    static func expanded(_ symbols: [DeflateWriter.Symbol]) -> Data {
        var bytes: [UInt8] = []
        for symbol in symbols {
            switch symbol {
            case .literal(let byte): bytes.append(byte)
            case .copy(let length, let distance): for _ in 0..<length { bytes.append(bytes[bytes.count - distance]) }
            }
        }
        return Data(bytes)
    }

    // MARK: Streams zlib wrote

    struct ZlibCase: Sendable, CustomTestStringConvertible {
        let name: String
        let base64: [String]
        let text: Data
        /// The type of the stream's first block: 0 stored, 1 fixed codes, 2 dynamic codes.
        let firstBlock: UInt8
        var testDescription: String { name }

        var stream: Data {
            get throws { try #require(Data(base64Encoded: base64.joined())) }
        }
    }

    static let zlibCases = [
        ZlibCase(name: "level 1", base64: ZlibStreams.rowsLevel1, text: rows, firstBlock: 2),
        ZlibCase(name: "level 4", base64: ZlibStreams.rowsLevel4, text: rows, firstBlock: 2),
        ZlibCase(name: "level 5", base64: ZlibStreams.rowsLevel5, text: rows, firstBlock: 2),
        ZlibCase(name: "level 9", base64: ZlibStreams.rowsLevel9, text: rows, firstBlock: 2),
        ZlibCase(name: "level 0, stored", base64: ZlibStreams.shortLevel0, text: short, firstBlock: 0),
        ZlibCase(name: "level 6, a short text in fixed codes", base64: ZlibStreams.shortLevel6, text: short, firstBlock: 1),
        ZlibCase(
            name: "flushed: several blocks, empty stored ones, copies across a block", base64: ZlibStreams.flushed,
            text: rows.prefix(800) + rows.prefix(800) + rows.dropFirst(800), firstBlock: 2
        ),
    ]

    @Test("Streams zlib deflated, at several levels, stored, in fixed codes and in several blocks, inflate to their text", arguments: zlibCases)
    func zlibStream(_ zlib: ZlibCase) throws {
        let stream = try zlib.stream

        #expect(stream[stream.startIndex] >> 1 & 3 == zlib.firstBlock)
        #expect(try Inflater.inflate(stream, size: zlib.text.count) == zlib.text)
    }

    @Test("Every cut of a stream zlib wrote is damaged, and so is a byte after its end", arguments: zlibCases)
    func zlibStreamCut(_ zlib: ZlibCase) throws {
        let stream = try zlib.stream

        for length in 0..<stream.count {
            #expect(throws: ZipFailure.damaged, "cut at \(length)") {
                try Inflater.inflate(stream.prefix(length), size: zlib.text.count)
            }
        }
        #expect(throws: ZipFailure.damaged) { try Inflater.inflate(stream + [0], size: zlib.text.count) }
    }

    @Test("A stream that declares a byte more or a byte less than it holds is damaged", arguments: zlibCases)
    func zlibStreamOtherSize(_ zlib: ZlibCase) throws {
        let stream = try zlib.stream

        #expect(throws: ZipFailure.damaged) { try Inflater.inflate(stream, size: zlib.text.count + 1) }
        #expect(throws: ZipFailure.damaged) { try Inflater.inflate(stream, size: zlib.text.count - 1) }
    }

    @Test("A stream inside a larger buffer is inflated from its own first byte")
    func streamInsideABuffer() throws {
        let buffer = Data([0xFF, 0xFF]) + (try #require(Data(base64Encoded: ZlibStreams.shortLevel6.joined())))

        #expect(try Inflater.inflate(buffer.dropFirst(2), size: Self.short.count) == Self.short)
    }

    // MARK: Blocks and codes

    @Test("Stored, fixed and dynamic blocks in one stream, copies reaching back into the blocks before, and empty blocks")
    func everyBlockType() throws {
        var writer = DeflateWriter()
        writer.stored(Array("Via Esempio 1, ".utf8), final: false)
        writer.fixed(Self.literals("Torino") + [.copy(length: 4, distance: 21), .literal(0x0A)], final: false)
        writer.dynamic([.copy(length: 15, distance: 26)] + Self.literals("Milano") + [.copy(length: 3, distance: 3)], final: false)
        writer.stored([], final: false)
        writer.fixed([], final: false)
        writer.dynamic(Self.literals("!"), final: true)

        let text = try Inflater.inflate(writer.data, size: 51)

        #expect(String(decoding: text, as: UTF8.self) == "Via Esempio 1, TorinoVia \nVia Esempio 1, Milanoano!")
    }

    @Test("Every copy length and every distance code, at the least and the most of its extra bits, in fixed and dynamic codes")
    func everyLengthAndDistance() throws {
        // 32,768 bytes that do not repeat soon, so that each copy, from its distance, copies other bytes
        var seed: UInt32 = 0x1234_5678
        var symbols: [DeflateWriter.Symbol] = (0..<32_768).map { _ in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return .literal(UInt8(seed >> 24))
        }
        symbols += (3...258).map { .copy(length: $0, distance: 1 + $0 * 97) }
        let bases = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
                     4097, 6145, 8193, 12289, 16385, 24577, 32769]
        symbols += zip(bases, bases.dropFirst()).flatMap { [.copy(length: 3, distance: $0), .copy(length: 3, distance: $1 - 1)] }
        let text = Self.expanded(symbols)

        for dynamic in [false, true] {
            var writer = DeflateWriter()
            if dynamic { writer.dynamic(symbols, final: true) } else { writer.fixed(symbols, final: true) }
            #expect(try Inflater.inflate(writer.data, size: text.count) == text, "dynamic: \(dynamic)")
        }
    }

    @Test("A copy longer than its distance repeats the bytes it copies")
    func overlappingCopy() throws {
        var writer = DeflateWriter()
        writer.fixed(Self.literals("ab") + [.copy(length: 10, distance: 2), .copy(length: 258, distance: 1)], final: true)

        let text = try Inflater.inflate(writer.data, size: 270)

        #expect(String(decoding: text.prefix(12), as: UTF8.self) == "abababababab")
        #expect(text.dropFirst(12).allSatisfy { $0 == UInt8(ascii: "b") })
    }

    @Test("The incomplete codes the format allows: an end-of-block code alone, one distance code of one bit, no distance code")
    func allowedIncompleteCodes() throws {
        var writer = DeflateWriter()
        writer.dynamic([], final: false)
        writer.dynamic(Self.literals("aaaa") + [.copy(length: 3, distance: 1)], final: false)
        writer.dynamic(Self.literals("xyz"), final: true)

        #expect(try Inflater.inflate(writer.data, size: 10) == Data("aaaaaaaxyz".utf8))
    }

    @Test("Code lengths written as repeats, of the previous length and of zeros in short and long runs, read as written out")
    func codeLengthRepeats() throws {
        // a, b, c and d of three bits and the end of the block of one: a complete code
        var literalLengths = Array(repeating: 0, count: 257)
        for symbol in 97...100 { literalLengths[symbol] = 3 }
        literalLengths[256] = 1
        var writer = DeflateWriter()
        writer.dynamicHeader(
            final: true, literalCount: 257, distanceCount: 1,
            lengths: [.zeros(times: 97), .length(3), .previous(times: 3), .zeros(times: 138), .zeros(times: 7),
                      .zeros(times: 10), .length(1), .length(0)],
            codeLengthLengths: DeflateWriter.balancedLengths([18, 3, 16, 17, 1, 0], alphabet: 19)
        )
        writer.write(Self.literals("badcab"), literals: literalLengths, distances: [0])

        #expect(try Inflater.inflate(writer.data, size: 6) == Data("badcab".utf8))
    }

    // MARK: The declared size

    static let fiveBytes = [
        DeflateCase("a byte", size: 4) { $0.fixed(Self.literals("abcde"), final: true) },
        DeflateCase("a copy", size: 4) { $0.fixed(Self.literals("ab") + [.copy(length: 3, distance: 2)], final: true) },
        DeflateCase("a stored block", size: 4) { $0.stored(Array("abcde".utf8), final: true) },
        DeflateCase("a stored block after a fixed one", size: 4) {
            $0.fixed(Self.literals("ab"), final: false)
            $0.stored(Array("cde".utf8), final: true)
        },
    ]

    @Test("A stream that would pass its declared size is refused at it, by a byte, a copy or a stored block", arguments: fiveBytes)
    func pastTheDeclaredSize(_ stream: DeflateCase) throws {
        #expect(throws: ZipFailure.damaged) { try Inflater.inflate(stream.stream, size: stream.size) }
        #expect(try Inflater.inflate(stream.stream, size: 5).count == 5)
    }

    /// A bomb in one dynamic block: a zero, then copies of 258 bytes from one byte back, each in two bits (1,032 to 1),
    /// and zeros up to `size`. Its codes have three symbols, the copy's of one bit.
    static func bomb(holding size: Int) -> Data {
        var writer = DeflateWriter()
        let copies = (size - 1) / 258, rest = (size - 1) % 258
        writer.dynamic(
            [.literal(0)] + Array(repeating: .copy(length: 258, distance: 1), count: copies)
                + Array(repeating: .literal(0), count: rest),
            final: true
        )
        return writer.data
    }

    @Test("A bomb that holds 100 MB is refused at the 5 MB it declares; the 5 MB of the same bomb inflate")
    func bombRefusedAtItsDeclaredSize() throws {
        let hundred = Self.bomb(holding: 100_000_000), five = Self.bomb(holding: 5_000_000)
        #expect(hundred.count < 100_000_000 / 1_000)

        #expect(throws: ZipFailure.damaged) { try Inflater.inflate(hundred, size: 5_000_000) }
        #expect(try Inflater.inflate(five, size: 5_000_000) == Data(count: 5_000_000))
    }

    // MARK: Damaged streams

    /// Each stream breaks the format in one place: a decoder that let that place pass would inflate it to `size` bytes,
    /// or fail on something else.
    static let damagedStreams = [
        DeflateCase("no byte", size: 0) { _ in },
        DeflateCase("a block of type 3", size: 0) { $0.header(final: true, type: 3) },
        DeflateCase("a block that is not the last, then nothing") { $0.fixed(Self.literals("abc"), final: false) },
        DeflateCase("a stored block whose length's complement is wrong") { $0.stored([1, 2, 3], final: true, complement: 0) },
        DeflateCase("a stored block whose bytes run past the stream") { $0.stored([1, 2], final: true, length: 3) },
        DeflateCase("287 literal and length codes", size: 1) { Self.counts(&$0, literals: 287, distances: 1) },
        DeflateCase("288 literal and length codes", size: 1) { Self.counts(&$0, literals: 288, distances: 1) },
        DeflateCase("31 distance codes", size: 1) { Self.counts(&$0, literals: 257, distances: 31) },
        DeflateCase("32 distance codes", size: 1) { Self.counts(&$0, literals: 257, distances: 32) },
        DeflateCase("an incomplete code length code", size: 1) { Self.codeLengthCode(&$0, [0: 2, 1: 2]) },
        DeflateCase("an over-subscribed code length code", size: 1) { Self.codeLengthCode(&$0, [0: 1, 1: 1, 2: 1]) },
        DeflateCase("a code length code with no code", size: 1) { Self.codeLengthCode(&$0, [:]) },
        DeflateCase("a repeat of the previous length with no length before", size: 1) {
            Self.lengths(&$0, distances: 1, [.previous(times: 3), .zeros(times: 94)] + Self.codeOfA.dropFirst() + [.length(0)])
        },
        DeflateCase("a repeat of the previous length past the counts", size: 1) {
            Self.lengths(&$0, distances: 2, Self.codeOfA + [.length(0), .previous(times: 3)])
        },
        DeflateCase("three zeros or more past the counts", size: 1) {
            Self.lengths(&$0, distances: 2, Self.codeOfA + [.length(0), .zeros(times: 3)])
        },
        DeflateCase("eleven zeros or more past the counts", size: 1) {
            Self.lengths(&$0, distances: 2, Self.codeOfA + [.zeros(times: 11)])
        },
        DeflateCase("no end-of-block code, so a block that never ends", size: 1) {
            Self.codes(&$0, literals: [97: 1, 98: 1], distances: [:])
        },
        DeflateCase("an incomplete literal code", size: 1) { Self.codes(&$0, literals: [97: 2, 256: 2], distances: [:]) },
        DeflateCase("a lone literal code of two bits", size: 0) { Self.codes(&$0, literals: [256: 2], distances: [:]) },
        DeflateCase("an over-subscribed literal code", size: 1) {
            Self.codes(&$0, literals: [97: 1, 98: 1, 256: 1], distances: [:])
        },
        DeflateCase("an incomplete distance code", size: 1) {
            Self.codes(&$0, literals: [97: 1, 256: 1], distances: [0: 2, 1: 2])
        },
        DeflateCase("a lone distance code of two bits", size: 1) {
            Self.codes(&$0, literals: [97: 1, 256: 1], distances: [0: 2])
        },
        DeflateCase("an over-subscribed distance code", size: 1) {
            Self.codes(&$0, literals: [97: 1, 256: 1], distances: [0: 1, 1: 1, 2: 1])
        },
        DeflateCase("the fixed length code 286") { Self.fixedSymbols(&$0, length: 286) },
        DeflateCase("the fixed length code 287") { Self.fixedSymbols(&$0, length: 287) },
        DeflateCase("the fixed distance code 30") { Self.fixedSymbols(&$0, length: 257, distance: 30) },
        DeflateCase("the fixed distance code 31") { Self.fixedSymbols(&$0, length: 257, distance: 31) },
        DeflateCase("a copy from before the stream's start", size: 4) {
            $0.fixed(Self.literals("a") + [.copy(length: 3, distance: 2)], final: true)
        },
        DeflateCase("a literal code that the code leaves unused") {
            // The end of the block alone has the code 0: the code 1 is no code of any length
            $0.dynamicHeader(final: true, literalLengths: Array(repeating: 0, count: 256) + [1], distanceLengths: [0])
            $0.code(1, length: 1)
            $0.bits(0, width: 16)
        },
        DeflateCase("a distance code that the code leaves unused") {
            var literals = Array(repeating: 0, count: 258)
            (literals[97], literals[256], literals[257]) = (1, 2, 2)
            $0.dynamicHeader(final: true, literalLengths: literals, distanceLengths: [1])
            $0.code(DeflateWriter.codes(literals)[97], length: 1)
            $0.code(DeflateWriter.codes(literals)[257], length: 2)
            $0.code(1, length: 1)
            $0.bits(0, width: 16)
        },
        DeflateCase("a byte after the last block") {
            $0.fixed(Self.literals("abc"), final: true)
            $0.alignToByte()
            $0.bits(0, width: 8)
        },
    ]

    @Test("A stream that breaks the format is damaged", arguments: damagedStreams)
    func damagedStream(_ stream: DeflateCase) {
        #expect(throws: ZipFailure.damaged) { try Inflater.inflate(stream.stream, size: stream.size) }
    }

    static let validHeaders = [
        DeflateCase("286 literal and length codes, 30 distance codes", size: 1) {
            Self.counts(&$0, literals: 286, distances: 30)
        },
        DeflateCase("a complete code length code of two bits", size: 1) { Self.codeLengthCode(&$0, [0: 1, 1: 1]) },
        DeflateCase("repeats up to the counts", size: 1) { Self.lengths(&$0, distances: 1, Self.codeOfA + [.length(0)]) },
    ]

    @Test("The headers the damaged streams break, unbroken, read", arguments: validHeaders)
    func validHeader(_ stream: DeflateCase) throws {
        #expect(try Inflater.inflate(stream.stream, size: stream.size) == Data("a".utf8))
    }

    @Test("Every cut of a stream of every block type is damaged")
    func everyCut() throws {
        var writer = DeflateWriter()
        writer.stored(Array("Via Esempio".utf8), final: false)
        writer.fixed(Self.literals("Torino") + [.copy(length: 5, distance: 11)], final: false)
        writer.dynamic(Self.literals("Milano") + [.copy(length: 6, distance: 6)], final: true)
        let stream = writer.data
        let size = try Inflater.inflate(stream, size: 34).count

        #expect(size == 34)
        for length in 0..<stream.count {
            #expect(throws: ZipFailure.damaged, "cut at \(length)") { try Inflater.inflate(stream.prefix(length), size: size) }
        }
    }

    // MARK: Blocks of one literal

    /// The code lengths of a literal code with "a" and the end of the block, one bit each: 257 lengths.
    static let codeOfA: [DeflateWriter.CodeLength] = [
        .zeros(times: 97), .length(1), .zeros(times: 138), .zeros(times: 20), .length(1),
    ]

    /// "a", then the end of the block, in the code of `codeOfA`.
    static func writeA(_ writer: inout DeflateWriter, literalCount: Int = 257) {
        var lengths = Array(repeating: 0, count: literalCount)
        (lengths[97], lengths[256]) = (1, 1)
        writer.write([.literal(97)], literals: lengths, distances: [0])
    }

    /// A block of "a" whose header has these counts.
    static func counts(_ writer: inout DeflateWriter, literals: Int, distances: Int) {
        var lengths = Array(repeating: 0, count: literals)
        (lengths[97], lengths[256]) = (1, 1)
        writer.dynamicHeader(final: true, literalLengths: lengths, distanceLengths: Array(repeating: 0, count: distances))
        writeA(&writer, literalCount: literals)
    }

    /// A block of "a" whose code lengths are written one by one with this code length code, by symbol and length.
    static func codeLengthCode(_ writer: inout DeflateWriter, _ code: [Int: Int]) {
        var codeLengthLengths = Array(repeating: 0, count: 19)
        for (symbol, length) in code { codeLengthLengths[symbol] = length }
        var lengths = Array(repeating: DeflateWriter.CodeLength.length(0), count: 258)
        (lengths[97], lengths[256]) = (.length(1), .length(1))
        writer.dynamicHeader(
            final: true, literalCount: 257, distanceCount: 1, lengths: lengths, codeLengthLengths: codeLengthLengths
        )
        writeA(&writer)
    }

    /// A block of "a" whose code lengths are these, written with a complete code length code.
    static func lengths(_ writer: inout DeflateWriter, distances: Int, _ lengths: [DeflateWriter.CodeLength]) {
        writer.dynamicHeader(
            final: true, literalCount: 257, distanceCount: distances, lengths: lengths,
            codeLengthLengths: DeflateWriter.balancedLengths([0, 1, 16, 17, 18], alphabet: 19)
        )
        writeA(&writer)
    }

    /// A block whose literal and distance codes are these, by symbol and length, whatever they are, then "a" and the end
    /// of the block where they have a code.
    static func codes(_ writer: inout DeflateWriter, literals: [Int: Int], distances: [Int: Int]) {
        var literalLengths = Array(repeating: 0, count: 257), distanceLengths = Array(repeating: 0, count: 3)
        for (symbol, length) in literals { literalLengths[symbol] = length }
        for (symbol, length) in distances { distanceLengths[symbol] = length }
        writer.dynamicHeader(final: true, literalLengths: literalLengths, distanceLengths: distanceLengths)
        let codes = DeflateWriter.codes(literalLengths)
        for symbol in [97, 256] where literalLengths[symbol] > 0 {
            writer.code(codes[symbol], length: literalLengths[symbol])
        }
    }

    /// A fixed block with "a", then a length code and a distance code that may be none the format uses.
    static func fixedSymbols(_ writer: inout DeflateWriter, length: Int, distance: Int = 0) {
        writer.header(final: true, type: 1)
        writer.fixedCode(literalOrLength: 97)
        writer.fixedCode(literalOrLength: length)
        writer.code(distance, length: 5)
        writer.fixedCode(literalOrLength: 256)
    }
}

/// Raw DEFLATE streams zlib wrote (Python 3.14's `zlib`, zlib 1.3.1), base64. The rows streams are `InflaterTests.rows`,
/// the short ones `InflaterTests.short`, each made with
/// `python3 -I -c "import zlib,base64,sys; c=zlib.compressobj(LEVEL, zlib.DEFLATED, -15); print(base64.b64encode(c.compress(TEXT)+c.flush()).decode())"`
/// at the level of its name. `flushed` is the first 800 bytes of the rows, a sync flush, the same 800 bytes, a full
/// flush, then the rest: `c.compress(r[:800]) + c.flush(zlib.Z_SYNC_FLUSH) + c.compress(r[:800]) +
/// c.flush(zlib.Z_FULL_FLUSH) + c.compress(r[800:]) + c.flush()` at level 6.
enum ZlibStreams {
    static let rowsLevel1 = [
        "bdO9SgRBEMTx3KfYB9hgumfmPkIRM1HQe4HF22Dhbuc410CfXoQpKKiOOqno/6Of2vU2rT/D63Sdx9OyXebxpX1O29LW8WOb7tt8",
        "Ht7Wh8ffZV7P0/D8NV9vSxvS+P7dLv/31O7L2kZPKcnK+spoZbLyvnJauaxyX2VaZVmVviq0KrKqfVVpVWW166sdrXay2vcVl9jL",
        "6tBXXOIgq2NfcYmjrAzxKYUF8VGfWpjWN+SnGKb5Df2phml/AwDlMAUwCFAPUwEDAQUxJTAYcBA1MCBwEEUwKHAQVXAoUJDgBRwK",
        "FCSpgkOBgiRVcChQkKQKDgUKklTBoUBBkio4FChIUgWHAgdRBYcCB1EFhwIHUYUMBQoS/EKGAgUJfiFDgYIEv5ChQEGCX8hQoCDB",
        "L2QoUJDgFzIUKEjwCxkKHEQVMhQ4iCpkKHAQVShQoCDBLxQoUJDgFwoUKEjwCwUKFCT4hQIFChL8QoECBQl+oUCBggS/UKDAQVSh",
        "QIGDqEKBAgdRhQoFChL8QoUCBQl+oUKBggS/UKFAQYJfqFCgIMEvVChQkOAXKhQoSPALFQocRBUqFDiIKlQocJDjwx8=",
    ]
    static let rowsLevel4 = [
        "bdO7SsRQFIXh3qfIA6TIPpe5lCJ2oqDzAsFJEZhJhjEW+vQiZMGCP9VpVvV/+zzN11s//TSv/XVoT+NyGdqX+bNfxnlqP5b+vgzn",
        "5m16ePwdh+ncN89fw/U2zk3Xvn/Pl//3NN/HaW5T13VYxboKWwVWaV0lWyWs8rrKtspYlXVVbFWwquuq2qpitVtXO1vtsNpvlNhj",
        "ddgoccDquFHiiFUovqWIjfiqby2C9UP5LUYwf6i/1Qj2DwFYjiBASMB6BAVCBBYkSBAy8CA0CCF4ECKEFDwIFZIU/DyokKTg90GF",
        "JAU/ECokKfiFUCFJwT8LFZIU/LdQIUnBvwsVkhQ8CBWSFDwIFZIUPAgVshT8QqiQpeAXQoUsBb8QKmQp+IVQIUvBvwwVshT8y1Ah",
        "S8G/DBWyFDwIFbIUPAgVshQ8CBWKFPxCqFCk4BdChSIFvxAqFCn4hVChSMG/DBWKFPzLUKFIwb8MFYoUPAgVihQ8CBWKFDwIFaoU",
        "/EKoUKXgF0KFKgW/ECpUKfiFUKFKwb8MFaoU/MtQoUrBvwwVqhQ8CBWqFDwIFaoUPMjx4Q8=",
    ]
    static let rowsLevel5 = [
        "bdW7atxQFIXh3k8xD6Di7JsupTHuggOJX0DEKgQeaXDGhf30IaBC8K/qNKv6Nj/nab/e5u3r8jJfl+51vb8v3Y/9z3xf9637fZ8/",
        "7svb5ef28Pi9LtvbfHn+u1xv635p3a/P/f3/+7p/rNveeWsNKztWdloZVn6s/LRyrOJYxWkVWOWxytMqsapjVadVYdUfq/606rEa",
        "hMSA1SgkRqwmITFRtZHCBL7RwqhvTgwjvwU1jP6W5DAewIoexgtYTxDjCWwQILyBjQKER7BJgPAK3ggiEnAjiGrACSIi8CCIqMCT",
        "ICIDL4KIDrwniAjBBwHCK/goQHgFnwQIrxCNIKKFMIKIFsIJIlqIIIhoIZIgooUogogWoieIaCEGAcIrxChAeIWYBAivkI0gooU0",
        "gogW0gkiWsggiPoRkiCihSyCiBayJ4hoIQcBwivkKEB4hZwECK9QjSCihTKCiBbKCSJaqCCIaKGSIKKFKoKIFqoniGihBgHCK9Qo",
        "QHiFmgTI9PAP",
    ]
    static let rowsLevel9 = [
        "bZU7TsRAFARzTuEDOJj3m0+IEBkCCfYCFuvA0q5ntZgATo+QHFjqjpxUVNXP89Svt2n9GV6n6zyelu0yjy/9c9qWvo4f23Tf5vPw",
        "tj48/i7zep6G56/5elv6kMb37375/576fVn7qCkloGSn5EAJULpTeqAUKNspO1AGlO+UHygHKnYqDlQAlXcqH6gMVCEmClCVmKhA",
        "NWKiodWEKoTIF3QhaF8UZQjqF0Mbgv7FUYdgAAn0IVhAMgoRTCCFCMEGUokQjCCNCMEKmsg8sIIK2Qe5ASUDwQpqZCFYQZ0cC1bQ",
        "INeCFTSTc8EKWogQrKCVCMEK2ogQrGCJLAQrmJCFYAVTshDyKzKyEKxgTk4GK1iQk8EKlsnJYAUrRAhWsEqEYAVrRAhW8EQWghVc",
        "yEKwgitZCFZwIwshL4KTk8EKHuRksIJncjJYwQsRghW8EiFYwRsRghUikYVghRCyEKwQShaCFcLIQrBCODkZ8jAHORmsEJmcDFaI",
        "QoRghahECFaIRoS0hz8=",
    ]
    static let shortLevel0 = [
        "ASYA2f9Db21wYW55IE5hbWUsVGl0bGUKRXNlbXBpbyxJbmZlcm1pZXJhCg==",
    ]
    static let shortLevel6 = [
        "c87PLUjMq1TwS8xN1QnJLMlJ5XItTs0tyMzX8cxLSy3KzUwtSuQCAA==",
    ]
    static let flushed = [
        "bNGxCsIwAITh3afoA2TIpUnajiJuoqB9gWAzBNqk1Dro04uQIXCZbvmm/05pWV38NFe3eDGGffbikp5uDymKx+623U/NLR6O3+Dj",
        "5Jrzyy9rSI0U93ea/zumLcQklJSSFLJCoUBKZaUKpUi1WbWFaknprHShNCmTlSmUIWWzsoWypLpKiY5UXynRkxoqJQauKjkFKvHB",
        "LcD1oTgGOD9argHuD805wAfAcA/wA7AcBHwBukoQ/gB9JQifgKEM8gMAAP//ch7NH6P5YzR/4MwfAAAAAP//bZMxbsMwEAR7v0IP",
        "UMHj3VFimSIfMPKBAHYhwLGCBGny+gABCwKz/VQzu8fzXGuxfnn5Pe7P2/vy+n3/+DzOpZb1+nM+zqWtb+fX8Y+VQswGVibMiNWB",
        "2YRVYj6wOmFOLAbmExbEcmAxYUmsDSwnrBHbhJCN2C6E7MS6EMIKXijEWMGNQowVvFKIsYI7hRgreFCIsYInhRgreKMQYwXfhBBW",
        "8F0IYQXvQggrRBELYYUwsRBWiCoWwgrhYiGsECEuwwqR4jKsEE1chhViE0JYIXYhhBWiCyGskEUshBXSxEJYIatYCCuki4WwQoa4",
        "DCtkisuwQjZxGVbITQhhhdyFEFbILoT0yx8=",
    ]
}
