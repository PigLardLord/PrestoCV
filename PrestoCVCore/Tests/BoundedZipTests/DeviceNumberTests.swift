import Testing
@testable import BoundedZip

/// The archive's 32-bit numbers on a device whose `Int` is 32 bits (#831), stood for by `Int32`.
@Suite("Numbers of a ZIP archive that a device cannot hold")
struct DeviceNumberTests {

    @Test("A number, or a sum, that fits is itself")
    func fitting() throws {
        #expect(try deviceNumber(0x7FFF_FFFF, as: Int32.self) == Int32.max)
        #expect(try deviceNumber(0x7FFF_FFFE, plus: 1, as: Int32.self) == Int32.max)
        #expect(try deviceNumber(0xF000_0000, as: Int64.self) == 0xF000_0000)
    }

    @Test("A number that does not fit is a damaged archive", arguments: [0x8000_0000, 0xF000_0000, 0xFFFF_FFFF] as [UInt32])
    func tooLargeAlone(number: UInt32) {
        #expect(throws: ZipFailure.damaged) { try deviceNumber(number, as: Int32.self) }
    }

    @Test("A sum that does not fit is a damaged archive, though each number does")
    func tooLargeTogether() {
        #expect(throws: ZipFailure.damaged) { try deviceNumber(0x7000_0000, plus: 0x1000_0000, as: Int32.self) }
    }
}
