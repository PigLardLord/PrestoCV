import Foundation
import Testing
@testable import ScreenWalkTools

/// The kind of planted picture a reader case reads: its channels and the filter of its rows.
struct FilterCase: Sendable, CustomTestStringConvertible {
    let channels: Int
    let filters: [UInt8]
    var testDescription: String { "\(channels == 4 ? "RGBA" : "RGB"), filters \(filters)" }
}

/// Reading a PNG file to its pixels: 8-bit RGB and RGBA, not interlaced, every filter; anything else is refused with a
/// reason, never read wrong.
@Suite("Reading a PNG file")
struct PNGReaderTests {

    static let filterCases = [3, 4].flatMap { channels in
        [[0], [1], [2], [3], [4], [0, 1, 2, 3, 4], [4, 3, 2, 1, 0]].map { FilterCase(channels: channels, filters: $0) }
    }

    @Test("The None, Sub, Up, Average and Paeth filters, alone and mixed row by row, give back the planted pixels", arguments: filterCases)
    func filters(_ filterCase: FilterCase) throws {
        let planted = Planted.noise(width: 7, height: 6, channels: filterCase.channels, seed: 7)

        let picture = try PNGPicture.read(PlantedPNG.file(planted, filters: filterCase.filters))

        #expect(picture.width == 7)
        #expect(picture.height == 6)
        for y in 0..<6 {
            for x in 0..<7 { #expect(picture.pixel(x: x, y: y) == planted[x, y], "pixel (\(x), \(y))") }
        }
    }

    @Test("An RGB picture reads with an alpha of 255, and its header says 3 channels")
    func rgbAlpha() throws {
        let planted = Planted(width: 2, height: 2, channels: 3, fill: Pixel(10, 20, 30))
        let file = PlantedPNG.file(planted)

        let picture = try PNGPicture.read(file)

        #expect(picture.pixel(x: 1, y: 1) == Pixel(10, 20, 30, 255))
        #expect(try PNGHeader.read(file) == PNGHeader(width: 2, height: 2, channels: 3))
    }

    @Test("A Paeth tie between the pixel above and the corner predicts the pixel above, as the specification says")
    func paethTie() throws {
        // At (1, 1): left a = 4, above b = 22, corner c = 10, so a + b - c = 16 is 6 from b and from c. A tie between a
        // and b changes nothing: it needs a = b, or a + b = 2c and then a = b = c.
        var planted = Planted(width: 2, height: 2, channels: 3, fill: Pixel(10, 10, 10))
        planted[1, 0] = Pixel(22, 22, 22)
        planted[0, 1] = Pixel(4, 4, 4)
        planted[1, 1] = Pixel(50, 60, 70)

        let picture = try PNGPicture.read(PlantedPNG.file(planted, filters: [0, 4]))

        #expect(picture.pixel(x: 1, y: 1) == Pixel(50, 60, 70))
    }

    // MARK: Files another encoder wrote

    /// The planted pattern of the two files below.
    static func pattern(x: Int, y: Int) -> Pixel {
        Pixel(UInt8((x * 40 + y * 7) % 256), UInt8((y * 50 + x * x * 3) % 256), UInt8((x * y * 11 + 30) % 256),
              UInt8((255 - x * 20 - y * 9) % 256))
    }

    /// Two pictures of 6 by 5 pixels of `pattern`, RGB and RGBA, that Pillow 12.1 saved with its defaults: dynamic codes,
    /// the first row in Sub and the others in Paeth. Made with `python3 -I -c` and
    /// `im = Image.new(mode, (6, 5)); im.putpixel(...) for each pixel; im.save(buffer, "PNG")`.
    static let pillowRGB = "iVBORw0KGgoAAAANSUhEUgAAAAYAAAAFCAIAAADpOgqxAAAARElEQVR4nF3IIQrAQAxFwV+28FgiohITKKyLWNX7H66ulI6cQ7p6qKfa1aEundxiGNNwI4yytxJPIqn81iIWtX61qf0A/L4FlxxcgjsAAAAASUVORK5CYII="
    static let pillowRGBA = "iVBORw0KGgoAAAANSUhEUgAAAAYAAAAFCAYAAABmWJ3mAAAAUUlEQVR4nG3JsQqAMAwE0JMKR8nQqVkCQrcMTv7/J2W/UVcR3/o24LizobKjcqByojJQOy+IzcRu4jBxmhimV7g4XJwuhn9jiXOJsf7iFOPUAyHbIlrkXOZPAAAAAElFTkSuQmCC"

    @Test("Pictures another encoder wrote, in dynamic codes with the Sub and Paeth filters, read to their pattern", arguments: [3, 4])
    func anotherEncoder(_ channels: Int) throws {
        let file = try #require(Data(base64Encoded: channels == 4 ? Self.pillowRGBA : Self.pillowRGB))

        let picture = try PNGPicture.read(file)

        #expect(picture.channels == channels)
        for y in 0..<5 {
            for x in 0..<6 {
                var expected = Self.pattern(x: x, y: y)
                if channels == 3 { expected.alpha = 255 }
                #expect(picture.pixel(x: x, y: y) == expected, "pixel (\(x), \(y))")
            }
        }
    }

    @Test("The top rows of a picture read alone, with the rows of the whole picture")
    func topRows() throws {
        let planted = Planted.noise(width: 5, height: 9, seed: 3)

        let top = try PNGPicture.readTop(PlantedPNG.file(planted, filters: [4, 3]), rows: 2)

        #expect(top.height == 2)
        for y in 0..<2 {
            for x in 0..<5 { #expect(top.pixel(x: x, y: y) == planted[x, y]) }
        }
    }

    // MARK: Forms it does not read

    static let unsupported: [(PlantedPNG.Header, PNGFailure)] = [
        (PlantedPNG.Header(colourType: 3), .unsupportedFormat(bitDepth: 8, colourType: 3, interlaced: false)),
        (PlantedPNG.Header(colourType: 0), .unsupportedFormat(bitDepth: 8, colourType: 0, interlaced: false)),
        (PlantedPNG.Header(bitDepth: 16), .unsupportedFormat(bitDepth: 16, colourType: 6, interlaced: false)),
        (PlantedPNG.Header(interlace: 1), .unsupportedFormat(bitDepth: 8, colourType: 6, interlaced: true)),
    ]

    @Test("A paletted, grey, 16-bit or interlaced picture is refused, naming its form", arguments: 0..<4)
    func unsupportedForms(_ index: Int) {
        let (header, failure) = Self.unsupported[index]
        let file = PlantedPNG.file(Planted(width: 2, height: 2, fill: Pixel(1, 2, 3)), header: header)

        #expect(throws: failure) { try PNGPicture.read(file) }
        #expect(throws: failure) { try PNGHeader.read(file) }
    }

    @Test("A picture larger than the reader takes is refused from its header, before its pixels are read")
    func tooLarge() {
        let file = PlantedPNG.file(Planted(width: 2, height: 2, fill: Pixel(1, 2, 3)), header: .init(width: 100_000, height: 100_000))

        #expect(throws: PNGFailure.tooLarge(width: 100_000, height: 100_000)) { try PNGPicture.read(file) }
    }

    @Test("A critical chunk the reader does not know is refused, naming it, first in the file or after its IHDR")
    func unknownCriticalChunk() {
        let picture = Planted(width: 2, height: 2, fill: Pixel(1, 2, 3))
        let file = PlantedPNG.file(picture)
        // CgBI, which Apple's tools put first in a crushed PNG, whose pixels are not standard
        let crushed = PlantedPNG.signature + PlantedPNG.chunk("CgBI", Data([0, 0, 0, 0])) + file.dropFirst(8)
        // After the signature and the IHDR chunk, 8 + 25 bytes
        let unknown = file.prefix(33) + PlantedPNG.chunk("ZZZZ", Data([1])) + file.dropFirst(33)

        #expect(throws: PNGFailure.unsupportedChunk("CgBI")) { try PNGPicture.read(crushed) }
        #expect(throws: PNGFailure.unsupportedChunk("CgBI")) { try PNGHeader.read(crushed) }
        #expect(throws: PNGFailure.unsupportedChunk("ZZZZ")) { try PNGPicture.read(unknown) }
    }

    @Test("Ancillary chunks before and after the pixels' chunks are skipped, and the pixels' chunks are joined")
    func ancillaryChunks() throws {
        let planted = Planted.noise(width: 3, height: 3, seed: 5)
        let scanlines = PlantedPNG.scanlines(planted, filters: [0])
        let stream = PlantedPNG.zlib(scanlines)
        let ihdr = PlantedPNG.be32(3) + PlantedPNG.be32(3) + Data([8, 6, 0, 0, 0])
        let file = PlantedPNG.signature + PlantedPNG.chunk("IHDR", ihdr) + PlantedPNG.chunk("sRGB", Data([0]))
            + PlantedPNG.chunk("IDAT", stream.prefix(10)) + PlantedPNG.chunk("IDAT", stream.dropFirst(10))
            + PlantedPNG.chunk("tEXt", Data("a\0b".utf8)) + PlantedPNG.chunk("IEND", Data())

        let picture = try PNGPicture.read(file)

        #expect(picture.pixel(x: 2, y: 2) == planted[2, 2])
    }

    // MARK: Damaged files

    static func damaged() -> [(String, Data, PNGFailure)] {
        let planted = Planted.noise(width: 4, height: 3, seed: 11)
        let file = PlantedPNG.file(planted, filters: [2])
        let scanlines = PlantedPNG.scanlines(planted, filters: [2])
        let ihdr = file[16..<29]
        func with(idat: Data, ihdr header: Data = ihdr) -> Data {
            PlantedPNG.signature + PlantedPNG.chunk("IHDR", header) + PlantedPNG.chunk("IDAT", idat) + PlantedPNG.chunk("IEND", Data())
        }
        var badCRC = file
        badCRC[29] ^= 1
        var badFilter = scanlines
        badFilter[0] = 5
        return [
            ("no PNG signature", Data("GIF89a".utf8) + file.dropFirst(6), .notPNG),
            ("an IHDR chunk whose CRC-32 is wrong", badCRC, .damaged(.checksum)),
            ("a file cut in its pixels", file.prefix(file.count - 20), .damaged(.chunks)),
            ("no IEND chunk", file.prefix(file.count - 12), .damaged(.chunks)),
            ("no IDAT chunk", PlantedPNG.signature + PlantedPNG.chunk("IHDR", ihdr) + PlantedPNG.chunk("IEND", Data()), .damaged(.chunks)),
            ("an IDAT before the IHDR", PlantedPNG.signature + PlantedPNG.chunk("IDAT", PlantedPNG.zlib(scanlines)), .damaged(.chunks)),
            ("an IHDR of 12 bytes", with(idat: PlantedPNG.zlib(scanlines), ihdr: ihdr.prefix(12)), .damaged(.header)),
            ("a width of 0", with(idat: PlantedPNG.zlib([]), ihdr: PlantedPNG.be32(0) + ihdr.dropFirst(4)), .damaged(.header)),
            ("a compression method that is not 0", with(idat: PlantedPNG.zlib(scanlines), ihdr: ihdr.prefix(10) + [1, 0, 0]), .damaged(.header)),
            ("a zlib header with a preset dictionary", with(idat: PlantedPNG.zlib(scanlines, header: [0x78, 0x20])), .damaged(.zlibHeader)),
            // Method 9 with check bits that hold: only the method is wrong
            ("a zlib header that is not deflate", with(idat: PlantedPNG.zlib(scanlines, header: [0x79, 0x18])), .damaged(.zlibHeader)),
            ("a zlib header whose check bits are wrong", with(idat: PlantedPNG.zlib(scanlines, header: [0x78, 0x02])), .damaged(.zlibHeader)),
            ("pixels a byte short", with(idat: PlantedPNG.zlib(Array(scanlines.dropLast()))), .damaged(.deflate)),
            ("a wrong Adler-32", with(idat: PlantedPNG.zlib(scanlines, adler: 7)), .damaged(.adler32)),
            ("a row in filter type 5", with(idat: PlantedPNG.zlib(badFilter)), .damaged(.filter)),
        ]
    }

    @Test("A damaged file is refused with what is damaged, and nothing traps", arguments: 0..<15)
    func damagedFiles(_ index: Int) throws {
        let cases = Self.damaged()
        let (what, file, failure) = try #require(index < cases.count ? cases[index] : nil)

        #expect(throws: failure, "\(what)") { try PNGPicture.read(file) }
    }
}
