import BoundedZip
import Foundation
import Testing
@testable import ScreenWalkTools

/// The run of bytes a deflate case compresses.
struct DeflateInput: Sendable, CustomTestStringConvertible {
    let name: String
    let bytes: [UInt8]
    var testDescription: String { name }
}

/// Writing the diff pictures: RGBA rows in the Up filter, compressed by a small DEFLATE encoder with the fixed codes and
/// copies of runs, in a zlib stream with its Adler-32 and chunks with their CRC-32.
@Suite("Writing a PNG file")
struct PNGWriterTests {

    static let inputs = [
        DeflateInput(name: "nothing", bytes: []),
        DeflateInput(name: "one byte", bytes: [7]),
        DeflateInput(name: "two equal bytes, too short for a copy", bytes: [7, 7]),
        DeflateInput(name: "a run of three, the shortest copy", bytes: [1, 9, 9, 9]),
        DeflateInput(name: "1,000 zeros, copies longer than 258 bytes", bytes: Array(repeating: 0, count: 1_000)),
        DeflateInput(name: "a pixel repeated, copies from 4 bytes back", bytes: Array([10, 20, 30, 255], count: 300)),
        DeflateInput(name: "every byte value, literals of 8 and 9 bits", bytes: (0...255).map { UInt8($0) }),
        DeflateInput(
            name: "runs and literals mixed",
            bytes: [5] + Array(repeating: 6, count: 259) + [1, 2, 3, 1, 2, 3, 4] + Array([200, 100, 0, 50], count: 70) + [9]
        ),
    ]

    @Test("The encoder's stream inflates back to its bytes, in one block of the fixed codes", arguments: inputs)
    func deflateRoundTrip(_ input: DeflateInput) throws {
        let stream = FixedDeflate.compress(input.bytes)

        #expect(try RawDeflate.inflate(stream, size: input.bytes.count) == Data(input.bytes))
        #expect(stream.first.map { $0 & 0b111 } == 0b011)
    }

    @Test("Runs become copies: a picture of one colour takes under a twentieth of its pixels' bytes")
    func runsAreCopies() throws {
        let planted = Planted(width: 64, height: 64, fill: Pixel(200, 200, 200))

        let file = PNGWriter.rgba(width: 64, height: 64, samples: planted.samples)

        // Each row is a literal for its filter byte and two copies, about 370 bytes in all; literals alone take 16 KB
        #expect(file.count < 64 * 64 * 4 / 20)
        #expect(try PNGPicture.read(file).pixel(x: 63, y: 63) == Pixel(200, 200, 200))
    }

    @Test("A written picture reads back to its pixels, every row in the Up filter")
    func roundTrip() throws {
        let planted = Planted.noise(width: 9, height: 7, seed: 21)

        let file = PNGWriter.rgba(width: 9, height: 7, samples: planted.samples)
        let picture = try PNGPicture.read(file)

        for y in 0..<7 {
            for x in 0..<9 { #expect(picture.pixel(x: x, y: y) == planted[x, y], "pixel (\(x), \(y))") }
        }
        // The pixels' chunk starts after the signature, the IHDR chunk and the IDAT chunk's length and type, and the
        // stream after the 2 bytes of the zlib header; it ends before the Adler-32, the chunk's CRC-32 and the IEND chunk
        try #require(file.count > 8 + 25 + 8 + 2 + 4 + 4 + 12)
        let stream = file[(8 + 25 + 8 + 2)..<(file.count - 4 - 4 - 12)]
        let scanlines = try RawDeflate.inflate(stream, size: 7 * (1 + 9 * 4))
        #expect((0..<7).map { scanlines[scanlines.startIndex + $0 * (1 + 9 * 4)] } == Array(repeating: 2, count: 7))
    }
}
