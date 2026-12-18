import Foundation
import Testing
@testable import ScreenWalkTools

/// The two checksums of a PNG file: the CRC-32 of each chunk and the Adler-32 of the zlib stream. The values are zlib's
/// (`python3 -I -c 'import zlib; print(hex(zlib.crc32(b"\xff" * 100000)), hex(zlib.adler32(b"\xff" * 100000)))'`).
@Suite("The CRC-32 and Adler-32 checksums")
struct ChecksumTests {

    static let ones = Data(repeating: 0xFF, count: 100_000)

    @Test("The CRC-32 of the standard check string, of nothing and of 100,000 bytes of 0xFF are zlib's")
    func crc32() {
        #expect(Checksum.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
        #expect(Checksum.crc32(Data()) == 0)
        #expect(Checksum.crc32(Self.ones) == 0x68C6_CEC4)
    }

    @Test("A CRC-32 continued from the CRC-32 of the bytes before is the CRC-32 of all the bytes")
    func crc32Continued() {
        let first = Checksum.crc32(Data("12345".utf8))

        #expect(Checksum.crc32(Data("6789".utf8), continuing: first) == 0xCBF4_3926)
    }

    @Test("The Adler-32 of a word, of nothing and of 100,000 bytes of 0xFF, past the sums' modulo, are zlib's")
    func adler32() {
        #expect(Checksum.adler32(Data("Wikipedia".utf8)) == 0x11E6_0398)
        #expect(Checksum.adler32(Data()) == 1)
        #expect(Checksum.adler32(Self.ones) == 0x149A_302C)
    }
}
