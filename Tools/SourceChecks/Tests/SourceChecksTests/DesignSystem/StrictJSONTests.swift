import Testing

// MARK: - The JSON reader

/// `StrictJSON` reads a JSON text in one closed form: every kind of value with the line where it starts, and a
/// failure with its line for a key written twice, text after the value, and anything that is not JSON.
/// `ContrastPairsTests` reads `docs/design/contrast-pairs.json` with it.
@Suite("JSON - one closed form, with the line of each value")
struct StrictJSONTests {
    @Test("The JSON reader reads every kind of value, with the line where each starts")
    func jsonIsRead() throws {
        let text = "{\n  \"a\": [1, -2.5e1, 0.25],\n  \"b\": {\"c\": true, \"d\": false, \"e\": null},\n"
            + "  \"f\": \"x\\\"\\\\\\/\\b\\f\\n\\r\\t\\u00e9\\ud83d\\ude00\",\n  \"g\": {}, \"h\": []\n}\n"
        let read = try StrictJSON.read(text).get()

        #expect(read.line == 1)
        guard case .object(let members) = read.value else {
            Issue.record("the text is one object")
            return
        }
        #expect(members.map(\.key) == ["a", "b", "f", "g", "h"] && members.map(\.line) == [2, 3, 4, 5, 5])
        try #require(members.count == 5)
        #expect(members[0].value == .array([StrictJSON.Element(line: 2, value: .number(1)),
                                            StrictJSON.Element(line: 2, value: .number(-25)),
                                            StrictJSON.Element(line: 2, value: .number(0.25))]))
        #expect(members[1].value == .object([StrictJSON.Member(key: "c", line: 3, value: .bool(true)),
                                             StrictJSON.Member(key: "d", line: 3, value: .bool(false)),
                                             StrictJSON.Member(key: "e", line: 3, value: .null)]))
        #expect(members[2].value == .string("x\"\\/\u{8}\u{C}\n\r\t\u{E9}\u{1F600}"))
        #expect(members[3].value == .object([]) && members[4].value == .array([]))
    }

    static let jsonFailures: [(String, Int, String)] = [
        ("{\"a\": 1, \"a\": 2}", 1, "the key `a` is written twice in one object"),
        ("{\n\"a\": 1,\n}", 3, "a key in quotes is expected"),
        ("[1,\n]", 2, "a value is expected"),
        ("{\"a\": 1}\n{}", 2, "text after the value"),
        ("{\"a\": 1 \"b\": 2}", 1, "`,` or `}` is expected"),
        ("[1 2]", 1, "`,` or `]` is expected"),
        ("{\"a\" 1}", 1, "`:` is expected after a key"),
        ("{1: 2}", 1, "a key in quotes is expected"),
        ("{\"a\": \"b}", 1, "a string has no end"),
        ("{\"a\": \"b\nc\"}", 1, "a string holds a control character"),
        ("{\"a\": \"\\x\"}", 1, "`\\x` is no escape of JSON"),
        ("{\"a\": \"\\u00g0\"}", 1, "`\\u` takes four hexadecimal digits"),
        ("{\"a\": \"\\u+0a1\"}", 1, "`\\u` takes four hexadecimal digits"),
        ("{\"a\": \"\\u123", 1, "`\\u` takes four hexadecimal digits"),
        ("{\"a\": \"\\ud83d\"}", 1, "a lone surrogate"),
        ("{\"a\": \"\\ude00\"}", 1, "a lone surrogate"),
        ("{\"a\": \"\\ud83d\\u0041\"}", 1, "a lone surrogate"),
        ("{\"a\": 01}", 1, "`,` or `}` is expected"),
        ("{\"a\": 1.}", 1, "a digit is expected"),
        ("{\"a\": 1e}", 1, "a digit is expected"),
        ("{\"a\": -}", 1, "a digit is expected"),
        ("{\"a\": .5}", 1, "a value is expected"),
        ("{\"a\": tru}", 1, "a value is expected"),
        ("{\"a\": True}", 1, "a value is expected"),
        ("", 1, "a value is expected"),
    ]

    @Test("The JSON reader fails on what is not JSON, and on a key written twice, with the line",
          arguments: jsonFailures)
    func jsonFails(text: String, line: Int, reason: String) {
        #expect(StrictJSON.read(text).map(\.line) == .failure(StrictJSON.Failure(line: line, reason: reason)))
    }
}
