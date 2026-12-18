import Foundation
import Testing
@testable import ScreenWalkTools

// MARK: Planted pictures

/// A picture a test plants, pixel by pixel: 8-bit RGBA, or RGB when it has 3 channels.
struct Planted {
    let width: Int
    let height: Int
    let channels: Int
    private(set) var samples: [UInt8]

    init(width: Int, height: Int, channels: Int = 4, fill: Pixel) {
        self.width = width
        self.height = height
        self.channels = channels
        samples = Array(Self.bytes(of: fill, channels: channels), count: width * height)
    }

    /// Pixels that do not repeat soon, from a seed, so that every filter predicts each byte from different neighbours.
    static func noise(width: Int, height: Int, channels: Int = 4, seed: UInt32) -> Planted {
        var picture = Planted(width: width, height: height, channels: channels, fill: Pixel(0, 0, 0))
        var state = seed
        for index in picture.samples.indices {
            state = state &* 1_664_525 &+ 1_013_904_223
            picture.samples[index] = UInt8(truncatingIfNeeded: state >> 24)
        }
        return picture
    }

    subscript(x: Int, y: Int) -> Pixel {
        get {
            let start = (y * width + x) * channels
            return Pixel(samples[start], samples[start + 1], samples[start + 2], channels == 4 ? samples[start + 3] : 255)
        }
        set {
            let start = (y * width + x) * channels
            samples.replaceSubrange(start..<start + channels, with: Self.bytes(of: newValue, channels: channels))
        }
    }

    private static func bytes(of pixel: Pixel, channels: Int) -> [UInt8] {
        Array([pixel.red, pixel.green, pixel.blue, pixel.alpha].prefix(channels))
    }
}

extension Array {
    /// `pattern` repeated `count` times.
    init(_ pattern: [Element], count: Int) {
        self = Array((0..<count).map { _ in pattern }.joined())
    }
}

// MARK: Planted PNG files

/// Writes a planted picture as a PNG file, written here apart from the tool's own writer, from the PNG specification:
/// each row with the filter the test names, the rows in stored DEFLATE blocks inside a zlib stream, and every field of
/// the header with the value the test gives.
enum PlantedPNG {

    struct Header {
        var bitDepth: UInt8 = 8
        var colourType: UInt8? = nil
        var compression: UInt8 = 0
        var filterMethod: UInt8 = 0
        var interlace: UInt8 = 0
        var width: UInt32? = nil
        var height: UInt32? = nil
    }

    /// The file of `picture`, row `y` filtered with `filters[y % filters.count]` (0 None, 1 Sub, 2 Up, 3 Average, 4 Paeth).
    static func file(_ picture: Planted, filters: [UInt8] = [0], header: Header = Header()) -> Data {
        let colourType = header.colourType ?? (picture.channels == 4 ? 6 : 2)
        let ihdr = be32(header.width ?? UInt32(picture.width)) + be32(header.height ?? UInt32(picture.height))
            + Data([header.bitDepth, colourType, header.compression, header.filterMethod, header.interlace])
        return signature + chunk("IHDR", ihdr) + chunk("IDAT", zlib(scanlines(picture, filters: filters)))
            + chunk("IEND", Data())
    }

    static let signature = Data([137, 80, 78, 71, 13, 10, 26, 10])

    static func chunk(_ type: String, _ data: Data) -> Data {
        let typeBytes = Data(type.utf8)
        return be32(UInt32(data.count)) + typeBytes + data + be32(Checksum.crc32(typeBytes + data))
    }

    static func be32(_ value: UInt32) -> Data {
        Data([UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)])
    }

    /// A zlib stream (RFC 1950) of stored blocks: a header with no preset dictionary, the blocks, the Adler-32.
    static func zlib(_ bytes: [UInt8], header: [UInt8] = [0x78, 0x01], adler: UInt32? = nil) -> Data {
        var stream = Data(header)
        var start = 0
        repeat {
            let end = min(start + 65_535, bytes.count)
            let length = end - start
            stream.append(end == bytes.count ? 1 : 0)
            stream.append(contentsOf: [UInt8(length & 0xFF), UInt8(length >> 8), UInt8(length & 0xFF) ^ 0xFF, UInt8(length >> 8) ^ 0xFF])
            stream.append(contentsOf: bytes[start..<end])
            start = end
        } while start < bytes.count
        return stream + be32(adler ?? Checksum.adler32(Data(bytes)))
    }

    /// The rows of `picture`, each behind its filter type, filtered as the PNG specification defines each filter.
    static func scanlines(_ picture: Planted, filters: [UInt8]) -> [UInt8] {
        let stride = picture.width * picture.channels, bpp = picture.channels
        var out: [UInt8] = []
        for y in 0..<picture.height {
            let row = Array(picture.samples[y * stride..<(y + 1) * stride])
            let above = y > 0 ? Array(picture.samples[(y - 1) * stride..<y * stride]) : Array(repeating: 0, count: stride)
            let filter = filters[y % filters.count]
            out.append(filter)
            for i in 0..<stride {
                let a = i >= bpp ? Int(row[i - bpp]) : 0, b = Int(above[i]), c = i >= bpp ? Int(above[i - bpp]) : 0
                let prediction: Int
                switch filter {
                case 1: prediction = a
                case 2: prediction = b
                case 3: prediction = (a + b) / 2
                case 4: prediction = paeth(a, b, c)
                default: prediction = 0
                }
                out.append(UInt8(truncatingIfNeeded: Int(row[i]) - prediction))
            }
        }
        return out
    }

    /// The Paeth predictor as the specification writes it: the neighbour nearest to a + b - c, a first, then b.
    static func paeth(_ a: Int, _ b: Int, _ c: Int) -> Int {
        let p = a + b - c
        let pa = abs(p - a), pb = abs(p - b), pc = abs(p - c)
        if pa <= pb && pa <= pc { return a }
        return pb <= pc ? b : c
    }
}

// MARK: Folders

/// A new empty folder for one test, removed after it.
func withFolder(_ body: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("screen-walk-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer {
        do { try FileManager.default.removeItem(at: folder) } catch { Issue.record("could not remove \(folder.path): \(error)") }
    }
    try body(folder)
}

/// Writes `files` into `folder/name`, making the folder.
@discardableResult
func plant(_ files: [String: Data], in folder: URL, _ name: String) throws -> URL {
    let url = folder.appendingPathComponent(name)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    for (file, data) in files { try data.write(to: url.appendingPathComponent(file)) }
    return url
}
