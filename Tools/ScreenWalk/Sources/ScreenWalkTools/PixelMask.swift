import Foundation

/// A set of a picture's pixels, one byte a pixel, row by row: 1 in the set, 0 out of it.
struct PixelMask {
    let width: Int
    let height: Int
    private(set) var bits: [UInt8]

    /// The pixels where two pictures of one size differ in red, green or blue; alpha is not compared.
    init(differencesOf first: PNGPicture, _ second: PNGPicture) {
        self.init(width: first.width, height: first.height, bits: Self.differences(first, second))
    }

    private init(width: Int, height: Int, bits: [UInt8]) {
        self.width = width
        self.height = height
        self.bits = bits
    }

    private static func differences(_ first: PNGPicture, _ second: PNGPicture) -> [UInt8] {
        let width = first.width, height = first.height
        var bits = [UInt8](repeating: 0, count: width * height)
        first.rows.withUnsafeBytes { a in
            second.rows.withUnsafeBytes { b in
                bits.withUnsafeMutableBufferPointer { bits in
                    for y in 0..<height {
                        var i = y * first.stride + 1, j = y * second.stride + 1
                        for x in y * width..<(y + 1) * width {
                            if a[i] != b[j] || a[i + 1] != b[j + 1] || a[i + 2] != b[j + 2] { bits[x] = 1 }
                            i += first.channels
                            j += second.channels
                        }
                    }
                }
            }
        }
        return bits
    }

    /// The number of pixels in the set.
    var count: Int {
        bits.withUnsafeBufferPointer { bits in bits.reduce(0) { $0 + Int($1) } }
    }

    /// The smallest box that holds the set, as Pillow's `getbbox` gives it: its left and top pixels, and the column and
    /// row after its right and bottom ones. Nil for an empty set.
    var box: (left: Int, top: Int, right: Int, bottom: Int)? {
        var left = width, top = height, right = 0, bottom = 0
        for y in 0..<height {
            for x in 0..<width where bits[y * width + x] != 0 {
                left = min(left, x)
                right = max(right, x + 1)
                top = min(top, y)
                bottom = y + 1
            }
        }
        return left < right ? (left, top, right, bottom) : nil
    }

    /// The set with every pixel up to `radius` pixels from it, across or along a diagonal (a square of 2 × radius + 1
    /// pixels around each, as Pillow's `MaxFilter(2 × radius + 1)`): grown along the rows, then along the columns.
    func grown(by radius: Int) -> PixelMask {
        let alongRows = Self.grown(bits, lines: height, length: width, step: 1, lineStep: width, radius: radius)
        let both = Self.grown(alongRows, lines: width, length: height, step: width, lineStep: 1, radius: radius)
        return PixelMask(width: width, height: height, bits: both)
    }

    /// The set without the pixels of `other`, a mask of the same size.
    mutating func remove(_ other: PixelMask) {
        for index in bits.indices where other.bits[index] != 0 { bits[index] = 0 }
    }

    /// Each line of `bits` (a row or a column) with every pixel up to `radius` from a pixel of the set: a pass forward
    /// that counts from the last pixel in the set, and one backward from the next.
    private static func grown(
        _ bits: [UInt8], lines: Int, length: Int, step: Int, lineStep: Int, radius: Int
    ) -> [UInt8] {
        var grown = [UInt8](repeating: 0, count: bits.count)
        for line in 0..<lines {
            let start = line * lineStep
            var sinceSet = radius + 1
            for position in 0..<length {
                let index = start + position * step
                sinceSet = bits[index] != 0 ? 0 : sinceSet + 1
                if sinceSet <= radius { grown[index] = 1 }
            }
            sinceSet = radius + 1
            for position in stride(from: length - 1, through: 0, by: -1) {
                let index = start + position * step
                sinceSet = bits[index] != 0 ? 0 : sinceSet + 1
                if sinceSet <= radius { grown[index] = 1 }
            }
        }
        return grown
    }
}
