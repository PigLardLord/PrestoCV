import BoundedZip
import Foundation

/// One pixel, 8 bits a channel. A picture without alpha reads with an alpha of 255.
public struct Pixel: Hashable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8
    public var alpha: UInt8

    public init(_ red: UInt8, _ green: UInt8, _ blue: UInt8, _ alpha: UInt8 = 255) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }
}

/// Why a PNG file gave no picture: a code, with the form it holds when the reader does not read that form.
public enum PNGFailure: Error, Hashable, Sendable, CustomStringConvertible {
    /// What is damaged.
    public enum Damage: Hashable, Sendable {
        /// A chunk cut short or of a type that is no ASCII letters, a first chunk that is not IHDR, a second IHDR, no
        /// IDAT or no IEND.
        case chunks
        /// A chunk whose CRC-32 does not match.
        case checksum
        /// An IHDR that is not 13 bytes, a width or height of 0 or over 2^31 - 1, a compression, filter or interlace
        /// method the specification does not define.
        case header
        /// Pixels that are not a zlib stream of DEFLATE with no preset dictionary.
        case zlibHeader
        /// A DEFLATE stream that breaks the format or does not hold exactly the picture's rows.
        case deflate
        /// An Adler-32 that does not match the rows.
        case adler32
        /// A row of a filter type over 4.
        case filter
    }

    /// No PNG signature.
    case notPNG
    case damaged(Damage)
    /// A form the reader does not read: it reads 8-bit RGB and RGBA, not interlaced.
    case unsupportedFormat(bitDepth: Int, colourType: Int, interlaced: Bool)
    /// A critical chunk the reader does not know (`CgBI` of a crushed PNG, for example), which may change what the
    /// pixels mean.
    case unsupportedChunk(String)
    /// A picture larger than `PNGHeader.maximumSide` on a side, or `PNGHeader.maximumPixels` in all.
    case tooLarge(width: Int, height: Int)

    public var description: String {
        switch self {
        case .notPNG: "not a PNG file"
        case .damaged(.chunks):
            "a damaged PNG file: a chunk is cut short or out of place, or IHDR, IDAT or IEND is missing"
        case .damaged(.checksum): "a damaged PNG file: a chunk's CRC-32 does not match"
        case .damaged(.header): "a damaged PNG file: its IHDR chunk holds a size or a method that cannot be"
        case .damaged(.zlibHeader): "a damaged PNG file: its pixels are not a zlib stream of DEFLATE"
        case .damaged(.deflate): "a damaged PNG file: its pixels' DEFLATE stream is damaged or of another size"
        case .damaged(.adler32): "a damaged PNG file: its pixels' Adler-32 does not match"
        case .damaged(.filter): "a damaged PNG file: a row has a filter type over 4"
        case .unsupportedFormat(let bitDepth, let colourType, let interlaced):
            "a PNG file of bit depth \(bitDepth), colour type \(colourType)\(interlaced ? ", interlaced" : ""): "
                + "only 8-bit RGB and RGBA, not interlaced, are read"
        case .unsupportedChunk(let type): "a PNG file with a critical chunk \(type) this reader does not know"
        case .tooLarge(let width, let height):
            "a PNG file of \(width)x\(height) pixels: the most read is \(PNGHeader.maximumSide) on a side and "
                + "\(PNGHeader.maximumPixels) pixels"
        }
    }
}

/// The size and channels of a PNG file, read from its IHDR chunk: only a form the reader reads has one.
public struct PNGHeader: Hashable, Sendable {
    public let width: Int
    public let height: Int
    /// 3 for RGB, 4 for RGBA.
    public let channels: Int

    /// The largest side and the most pixels the reader reads: a screen of a large display, and its rows decoded,
    /// 200 MB at most, held at once.
    static let maximumSide = 16_384
    static let maximumPixels = 50_000_000

    /// The header of `file`, after its signature and its IHDR chunk's CRC-32 are checked.
    public static func read(_ file: Data) throws(PNGFailure) -> PNGHeader {
        var chunks = try ChunkReader(file)
        return try PNGHeader(chunks.next())
    }

    /// The header an IHDR chunk holds (PNG specification, 11.2.2).
    init(_ chunk: Chunk?) throws(PNGFailure) {
        guard let chunk else { throw .damaged(.chunks) }
        guard chunk.type == "IHDR" else {
            // Before the IHDR, as in a crushed PNG: a critical chunk the reader does not know is named
            let unknown = chunk.isCritical && !Chunk.known.contains(chunk.type)
            throw unknown ? .unsupportedChunk(chunk.type) : .damaged(.chunks)
        }
        guard chunk.data.count == 13 else { throw .damaged(.header) }
        let fields = [UInt8](chunk.data)
        let width = Int(bigEndianBytes: fields[0..<4]), height = Int(bigEndianBytes: fields[4..<8])
        let bitDepth = Int(fields[8]), colourType = Int(fields[9]), interlace = fields[12]
        guard (1...Int(Int32.max)).contains(width), (1...Int(Int32.max)).contains(height), fields[10] == 0,
              fields[11] == 0, interlace <= 1 else { throw .damaged(.header) }
        guard bitDepth == 8, colourType == 2 || colourType == 6, interlace == 0 else {
            throw .unsupportedFormat(bitDepth: bitDepth, colourType: colourType, interlaced: interlace == 1)
        }
        guard width <= Self.maximumSide, height <= Self.maximumSide, width * height <= Self.maximumPixels else {
            throw .tooLarge(width: width, height: height)
        }
        self.init(width: width, height: height, channels: colourType == 6 ? 4 : 3)
    }

    init(width: Int, height: Int, channels: Int) {
        self.width = width
        self.height = height
        self.channels = channels
    }
}

/// A PNG picture's pixels: its rows as the file holds them, each behind its filter byte, with the filters undone.
public struct PNGPicture: Sendable {
    public let width: Int
    public let height: Int
    /// 3 for RGB, 4 for RGBA.
    public let channels: Int
    /// The bytes of a row, its filter byte included.
    let stride: Int
    /// The rows, `stride` bytes each; a row's first byte is its filter byte, 0 once the filter is undone.
    let rows: Data

    /// The picture of `file`: 8-bit RGB or RGBA, not interlaced (PNG specification, 11.2.2), with every chunk's CRC-32,
    /// the zlib header and the Adler-32 checked. Ancillary chunks are skipped, and so is a palette, which an RGB
    /// picture may suggest.
    public static func read(_ file: Data) throws(PNGFailure) -> PNGPicture {
        try read(file, rows: nil)
    }

    /// The picture of the first `rows` rows of `file`, read and checked as `read(_:)` does: the whole stream is
    /// inflated and checked, and only those rows are unfiltered.
    public static func readTop(_ file: Data, rows: Int) throws(PNGFailure) -> PNGPicture {
        try read(file, rows: rows)
    }

    /// The pixel at column `x` and row `y`, from the top left corner.
    public func pixel(x: Int, y: Int) -> Pixel {
        let start = rows.startIndex + y * stride + 1 + x * channels
        return Pixel(rows[start], rows[start + 1], rows[start + 2], channels == 4 ? rows[start + 3] : 255)
    }

    private init(header: PNGHeader, height: Int, rows: Data) {
        width = header.width
        self.height = height
        channels = header.channels
        stride = 1 + header.width * header.channels
        self.rows = rows
    }

    // MARK: Reading

    private static func read(_ file: Data, rows wanted: Int?) throws(PNGFailure) -> PNGPicture {
        var chunks = try ChunkReader(file)
        let header = try PNGHeader(chunks.next())
        var stream = Data()
        var ended = false
        while !ended, let chunk = try chunks.next() {
            switch chunk.type {
            case "IDAT": stream.append(chunk.data)
            case "IEND": ended = true
            case "IHDR": throw .damaged(.chunks)
            case "PLTE": break
            default: if chunk.isCritical { throw .unsupportedChunk(chunk.type) }
            }
        }
        guard ended, !stream.isEmpty else { throw .damaged(.chunks) }
        let stride = 1 + header.width * header.channels
        var rows = try inflate(zlib: stream, size: header.height * stride)
        let height = min(wanted ?? header.height, header.height)
        guard unfilter(&rows, stride: stride, height: height, bytesPerPixel: header.channels) else {
            throw .damaged(.filter)
        }
        return PNGPicture(header: header, height: height, rows: rows)
    }

    /// The bytes of a zlib stream (RFC 1950): a header that says DEFLATE with a window of 32 KB at most and no preset
    /// dictionary, the raw stream, inflated by BoundedZip to exactly `size` bytes, and their Adler-32.
    private static func inflate(zlib stream: Data, size: Int) throws(PNGFailure) -> Data {
        guard stream.count >= 2 else { throw .damaged(.zlibHeader) }
        let method = stream[0], flags = stream[1]
        guard method & 0x0F == 8, method >> 4 <= 7, (Int(method) << 8 | Int(flags)) % 31 == 0, flags & 0x20 == 0 else {
            throw .damaged(.zlibHeader)
        }
        guard stream.count >= 6 else { throw .damaged(.deflate) }
        let bytes: Data
        do {
            bytes = try RawDeflate.inflate(stream[2..<stream.count - 4], size: size)
        } catch {
            throw .damaged(.deflate)
        }
        guard Checksum.adler32(bytes) == UInt32(Int(bigEndianBytes: stream.suffix(4))) else { throw .damaged(.adler32) }
        return bytes
    }

    /// Undoes the filter of the first `height` rows in place (PNG specification, 9.2), or tells of a filter type over
    /// 4. Each filter adds back a prediction from the byte `bytesPerPixel` before (a), the byte above (b) and the byte
    /// above that one (c), each 0 outside the picture.
    private static func unfilter(_ rows: inout Data, stride: Int, height: Int, bytesPerPixel bpp: Int) -> Bool {
        rows.withUnsafeMutableBytes { bytes in
            for y in 0..<height {
                let row = y * stride, first = row + 1, end = row + stride
                switch bytes[row] {
                case 0:
                    break
                case 1:
                    for i in first + bpp..<end { bytes[i] &+= bytes[i - bpp] }
                case 2:
                    if y > 0 { for i in first..<end { bytes[i] &+= bytes[i - stride] } }
                case 3:
                    for i in first..<first + bpp where y > 0 { bytes[i] &+= bytes[i - stride] >> 1 }
                    for i in first + bpp..<end {
                        let above = y > 0 ? UInt16(bytes[i - stride]) : 0
                        bytes[i] &+= UInt8((UInt16(bytes[i - bpp]) + above) >> 1)
                    }
                case 4:
                    // On the first row b and c are 0, so the predictor is a; in the first pixel a and c are, so it is b
                    if y == 0 {
                        for i in first + bpp..<end { bytes[i] &+= bytes[i - bpp] }
                    } else {
                        for i in first..<first + bpp { bytes[i] &+= bytes[i - stride] }
                        for i in first + bpp..<end {
                            bytes[i] &+= paeth(bytes[i - bpp], bytes[i - stride], bytes[i - stride - bpp])
                        }
                    }
                default:
                    return false
                }
                bytes[row] = 0
            }
            return true
        }
    }

    /// Of a, b and c, the one nearest to a + b - c, a first, then b (PNG specification, 9.4).
    @inline(__always)
    private static func paeth(_ a: UInt8, _ b: UInt8, _ c: UInt8) -> UInt8 {
        let left = Int(a), above = Int(b), corner = Int(c)
        let toLeft = abs(above - corner), toAbove = abs(left - corner), toCorner = abs(left + above - 2 * corner)
        if toLeft <= toAbove && toLeft <= toCorner { return a }
        return toAbove <= toCorner ? b : c
    }
}

// MARK: Chunks

/// One chunk of a PNG file: its type, four ASCII letters, and its data.
struct Chunk {
    let type: String
    let data: Data

    /// A chunk a reader must know to read the picture: its type's first letter is upper case.
    var isCritical: Bool { type.utf8.first.map { $0 & 0x20 == 0 } ?? true }

    /// The critical chunks of the specification.
    static let known: Set<String> = ["IHDR", "PLTE", "IDAT", "IEND"]
}

/// The chunks of a PNG file in order, after its signature, each with its CRC-32 checked (PNG specification, 5.3).
struct ChunkReader {
    private static let signature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
    private let file: Data
    private var position: Int

    init(_ file: Data) throws(PNGFailure) {
        guard file.starts(with: Self.signature) else { throw .notPNG }
        self.file = file
        position = file.startIndex + Self.signature.count
    }

    /// The next chunk, or nil at the end of the file.
    mutating func next() throws(PNGFailure) -> Chunk? {
        guard position < file.endIndex else { return nil }
        // A chunk is its length, its type, its data and its CRC-32
        guard file.endIndex - position >= 12 else { throw .damaged(.chunks) }
        let length = Int(bigEndianBytes: file[position..<position + 4])
        guard length <= Int(Int32.max), file.endIndex - position - 12 >= length else { throw .damaged(.chunks) }
        let type = position + 4..<position + 8, data = position + 8..<position + 8 + length
        guard file[type].allSatisfy({ (65...90).contains($0) || (97...122).contains($0) }) else {
            throw .damaged(.chunks)
        }
        let crc = UInt32(Int(bigEndianBytes: file[data.upperBound..<data.upperBound + 4]))
        guard Checksum.crc32(file[data], continuing: Checksum.crc32(file[type])) == crc else {
            throw .damaged(.checksum)
        }
        position = data.upperBound + 4
        return Chunk(type: String(decoding: file[type], as: UTF8.self), data: file[data])
    }
}

extension Int {
    /// The number four bytes hold, the most significant first, as PNG writes every number.
    init(bigEndianBytes bytes: some Collection<UInt8>) {
        self = bytes.reduce(0) { $0 << 8 | Int($1) }
    }
}
