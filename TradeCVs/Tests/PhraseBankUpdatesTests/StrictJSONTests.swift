import Foundation
@testable import PhraseBankUpdates
import Testing

struct RefusedText: Sendable, CustomTestStringConvertible {
    let testDescription: String
    let text: String
    var refusal = BankRefusal.syntax

    init(_ name: String, _ text: String, _ refusal: BankRefusal = .syntax) {
        testDescription = name
        self.text = text
        self.refusal = refusal
    }

    static let rows = [
        RefusedText("nothing", ""),
        RefusedText("a second value", "1 1"),
        RefusedText("a comma at the end of an object", #"{"a":1,}"#),
        RefusedText("a comma at the end of a list", "[1,]"),
        RefusedText("a list left open", "[1"),
        RefusedText("a key with no quotes", "{a:1}"),
        RefusedText("a fraction", "1.0"),
        RefusedText("an exponent", "1e0"),
        RefusedText("a leading zero", "01"),
        RefusedText("a lone minus", "-"),
        RefusedText("a plus", "+1"),
        RefusedText("a number past 64 bits", "9223372036854775808"),
        RefusedText("a boolean", "true"),
        RefusedText("half a null", "nul"),
        RefusedText("a string left open", #""a"#),
        RefusedText("a raw line feed in a string", "\"a\nb\""),
        RefusedText("an escape of no meaning", #""\x""#),
        RefusedText("a short code", #""\u00e""#),
        RefusedText("a first surrogate alone", #""\ud83d""#),
        RefusedText("a second surrogate alone", #""\ude00""#),
        RefusedText("a first surrogate twice", #""\ud83d\ud83d""#),
        RefusedText("a byte-order mark", "\u{FEFF}1"),
        RefusedText("lists five deep", "[[[[[]]]]]"),
        RefusedText("a key twice", #"{"a":1,"a":1}"#, .repeatedKey),
        RefusedText("a key twice, once in escapes", #"{"a":1,"\u0061":1}"#, .repeatedKey),
        RefusedText("a key twice in an inner object", #"[{"a":1,"b":2,"a":3}]"#, .repeatedKey),
        RefusedText("a key Swift holds equal to `K`", "{\"\u{212A}\":1}", .unknownKey),
    ]
}

@Suite("Phrase bank updates - the strict JSON")
struct StrictJSONTests {
    @Test("Every value of the formats is read, with exactly the scalars it writes")
    func reads() throws {
        let text = #" {"a" : [ 1 , -20, 0, null ], "b" : "è\u00e8\n\"\\\/\b\f\r\t\ud83d\ude00" , "c" : { } , "d":[] } "#
        let value = try StrictJSON.value(of: text.utf8)
        #expect(value == .object([
            "a": .array([.integer(1), .integer(-20), .integer(0), .null]),
            "b": .string("èè\n\"\\/\u{8}\u{C}\r\t😀"), "c": .object([:]), "d": .array([]),
        ]))
    }

    @Test("A text that is not strict JSON is refused", arguments: RefusedText.rows)
    func refuses(row: RefusedText) {
        #expect(throws: row.refusal) { try StrictJSON.value(of: row.text.utf8) }
    }

    @Test("Bytes that are not UTF-8 are refused")
    func refusesBytes() {
        #expect(throws: BankRefusal.syntax) { try StrictJSON.value(of: [0x22, 0xC3, 0x22] as [UInt8]) }
    }
}
