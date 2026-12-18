import BoundedZipTestSupport
import Foundation
import Testing
// A plain import, not @testable: these tests reach the module only through its public entry.
import BoundedZip

/// The public entry for a raw DEFLATE stream outside a ZIP archive, of a size the caller knows (#731): the screen
/// walk's tool reads a PNG picture's pixels with it.
@Suite("Inflating a raw DEFLATE stream through the public entry")
struct RawDeflateTests {

    /// Three blocks, stored, fixed and dynamic, with copies that reach back into the blocks before.
    static func stream() -> (stream: Data, text: Data) {
        var writer = DeflateWriter()
        writer.stored(Array("Row 1, ".utf8), final: false)
        writer.fixed("Row 2".utf8.map { .literal($0) } + [.copy(length: 6, distance: 7)], final: false)
        let three = UInt8(ascii: "3"), four = UInt8(ascii: "4")
        writer.dynamic([.literal(three), .copy(length: 6, distance: 7), .literal(four)], final: true)
        return (writer.data, Data("Row 1, Row 2, Row 3, Row 4".utf8))
    }

    @Test("A stream inflates to its bytes, exactly the size the caller gives")
    func inflatesAStream() throws {
        let (stream, text) = Self.stream()

        let inflated = try RawDeflate.inflate(stream, size: text.count)

        #expect(inflated == text)
    }

    @Test("A stream that holds more than the size the caller gives is refused as damaged")
    func refusesAStreamPastItsSize() {
        let (stream, text) = Self.stream()

        #expect(throws: ZipFailure.damaged) { try RawDeflate.inflate(stream, size: text.count - 1) }
    }

    @Test("A stream that holds less than the size the caller gives, or a size under zero, is refused as damaged")
    func refusesAShortStreamAndANegativeSize() {
        let (stream, text) = Self.stream()

        #expect(throws: ZipFailure.damaged) { try RawDeflate.inflate(stream, size: text.count + 1) }
        #expect(throws: ZipFailure.damaged) { try RawDeflate.inflate(stream, size: -1) }
    }
}
