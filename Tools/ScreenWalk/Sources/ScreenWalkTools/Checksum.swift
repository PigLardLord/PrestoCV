import Foundation

/// The two checksums of a PNG file, as zlib computes them: the CRC-32 of each chunk (PNG specification, 5.5) and the
/// Adler-32 of the zlib stream around the pixels (RFC 1950, 8.2).
enum Checksum {

    /// The CRC-32 of `bytes`; given the CRC-32 of the bytes before them, the CRC-32 of all of them.
    static func crc32(_ bytes: Data, continuing crc: UInt32 = 0) -> UInt32 {
        var value = crc ^ 0xFFFF_FFFF
        table.withUnsafeBufferPointer { table in
            bytes.withUnsafeBytes { buffer in
                for byte in buffer { value = table[Int((value ^ UInt32(byte)) & 0xFF)] ^ (value >> 8) }
            }
        }
        return value ^ 0xFFFF_FFFF
    }

    /// The Adler-32 of `bytes`: two sums modulo 65,521, the bytes' and the running total's, taken modulo only every
    /// 5,552 bytes, the most before the second sum could pass 32 bits.
    static func adler32(_ bytes: Data) -> UInt32 {
        var low: UInt32 = 1, high: UInt32 = 0
        bytes.withUnsafeBytes { buffer in
            var start = 0
            while start < buffer.count {
                let end = min(start + adlerRun, buffer.count)
                for index in start..<end {
                    low &+= UInt32(buffer[index])
                    high &+= low
                }
                low %= adlerModulo
                high %= adlerModulo
                start = end
            }
        }
        return high << 16 | low
    }

    // MARK: Constants

    /// The CRC-32 of each byte value, for the reflected polynomial 0xEDB88320.
    private static let table: [UInt32] = (0..<256).map { byte in
        var value = UInt32(byte)
        for _ in 0..<8 { value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
        return value
    }
    private static let adlerModulo: UInt32 = 65_521
    private static let adlerRun = 5_552
}
