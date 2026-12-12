// MARK: - JSON read in one closed form

/// A JSON text read strictly: each value with the line where it starts, the members of an object in their order. A
/// key written twice in one object, anything after the value, and anything that is not JSON fail, with the line.
/// `JSONDecoder` and `JSONSerialization` keep one of two members of the same key and say nothing.
enum StrictJSON {
    indirect enum Value: Equatable, Sendable {
        case object([Member])
        case array([Element])
        case string(String)
        case number(Double)
        case bool(Bool)
        case null
    }

    struct Member: Equatable, Sendable {
        let key: String
        let line: Int
        let value: Value
    }

    struct Element: Equatable, Sendable {
        let line: Int
        let value: Value
    }

    struct Failure: Error, Equatable, Sendable {
        let line: Int
        let reason: String
    }

    static func read(_ text: String) -> Result<Element, Failure> {
        var reader = Reader(scalars: Array(text.unicodeScalars))
        do throws(Failure) {
            reader.skipSpace()
            let line = reader.line
            let value = try reader.value()
            reader.skipSpace()
            guard reader.atEnd else { throw Failure(line: reader.line, reason: "text after the value") }
            return .success(Element(line: line, value: value))
        } catch {
            return .failure(error)
        }
    }

    private struct Reader {
        let scalars: [Unicode.Scalar]
        var index = 0
        var line = 1

        var atEnd: Bool { index >= scalars.count }
        var current: Unicode.Scalar? { atEnd ? nil : scalars[index] }

        mutating func skipSpace() {
            while let scalar = current, scalar == " " || scalar == "\t" || scalar == "\n" || scalar == "\r" {
                if scalar == "\n" { line += 1 }
                index += 1
            }
        }

        func failure(_ reason: String) -> Failure {
            Failure(line: line, reason: reason)
        }

        mutating func value() throws(Failure) -> Value {
            guard let scalar = current else { throw failure("a value is expected") }
            switch scalar {
            case "{": return try object()
            case "[": return try array()
            case "\"": return .string(try string())
            case "t":
                try word("true")
                return .bool(true)
            case "f":
                try word("false")
                return .bool(false)
            case "n":
                try word("null")
                return .null
            case "-", "0"..."9": return .number(try number())
            default: throw failure("a value is expected")
            }
        }

        mutating func object() throws(Failure) -> Value {
            index += 1
            var members: [Member] = []
            skipSpace()
            if current == "}" {
                index += 1
                return .object(members)
            }
            while true {
                skipSpace()
                guard current == "\"" else { throw failure("a key in quotes is expected") }
                let start = line
                let key = try string()
                if members.contains(where: { $0.key == key }) {
                    throw Failure(line: start, reason: "the key `\(key)` is written twice in one object")
                }
                skipSpace()
                guard current == ":" else { throw failure("`:` is expected after a key") }
                index += 1
                skipSpace()
                let value = try value()
                members.append(Member(key: key, line: start, value: value))
                skipSpace()
                switch current {
                case ",": index += 1
                case "}":
                    index += 1
                    return .object(members)
                default: throw failure("`,` or `}` is expected")
                }
            }
        }

        mutating func array() throws(Failure) -> Value {
            index += 1
            var elements: [Element] = []
            skipSpace()
            if current == "]" {
                index += 1
                return .array(elements)
            }
            while true {
                skipSpace()
                let start = line
                let value = try value()
                elements.append(Element(line: start, value: value))
                skipSpace()
                switch current {
                case ",": index += 1
                case "]":
                    index += 1
                    return .array(elements)
                default: throw failure("`,` or `]` is expected")
                }
            }
        }

        mutating func string() throws(Failure) -> String {
            index += 1
            var text = String.UnicodeScalarView()
            while true {
                guard let scalar = current else { throw failure("a string has no end") }
                index += 1
                switch scalar {
                case "\"":
                    return String(text)
                case "\\":
                    guard let escape = current else { throw failure("a string has no end") }
                    index += 1
                    switch escape {
                    case "\"", "\\", "/": text.append(escape)
                    case "b": text.append("\u{8}")
                    case "f": text.append("\u{C}")
                    case "n": text.append("\n")
                    case "r": text.append("\r")
                    case "t": text.append("\t")
                    case "u": text.append(try escaped())
                    default: throw failure("`\\\(escape)` is no escape of JSON")
                    }
                default:
                    guard scalar.value >= 0x20 else { throw failure("a string holds a control character") }
                    text.append(scalar)
                }
            }
        }

        /// The scalar of `\uXXXX`, after the `u`; a high surrogate takes the low one that follows it.
        mutating func escaped() throws(Failure) -> Unicode.Scalar {
            let unit = try hexUnit()
            if (0xDC00...0xDFFF).contains(unit) { throw failure("a lone surrogate") }
            guard (0xD800...0xDBFF).contains(unit) else {
                guard let scalar = Unicode.Scalar(unit) else { throw failure("a lone surrogate") }
                return scalar
            }
            guard current == "\\", index + 1 < scalars.count, scalars[index + 1] == "u" else {
                throw failure("a lone surrogate")
            }
            index += 2
            let low = try hexUnit()
            guard (0xDC00...0xDFFF).contains(low),
                  let scalar = Unicode.Scalar(0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)) else {
                throw failure("a lone surrogate")
            }
            return scalar
        }

        mutating func hexUnit() throws(Failure) -> UInt32 {
            guard index + 4 <= scalars.count else { throw failure("`\\u` takes four hexadecimal digits") }
            let digits = scalars[index..<index + 4]
            guard digits.allSatisfy({ $0.properties.isASCIIHexDigit }),
                  let unit = UInt32(String(String.UnicodeScalarView(digits)), radix: 16) else {
                throw failure("`\\u` takes four hexadecimal digits")
            }
            index += 4
            return unit
        }

        mutating func number() throws(Failure) -> Double {
            let start = index
            if current == "-" { index += 1 }
            guard let first = current, Self.isDigit(first) else { throw failure("a digit is expected") }
            index += 1
            if first != "0" { skipDigits() }
            if current == "." {
                index += 1
                try digits()
            }
            if current == "e" || current == "E" {
                index += 1
                if current == "+" || current == "-" { index += 1 }
                try digits()
            }
            guard let value = Double(String(String.UnicodeScalarView(scalars[start..<index]))) else {
                throw failure("a number is expected")
            }
            return value
        }

        mutating func digits() throws(Failure) {
            guard let digit = current, Self.isDigit(digit) else { throw failure("a digit is expected") }
            skipDigits()
        }

        mutating func skipDigits() {
            while let digit = current, Self.isDigit(digit) { index += 1 }
        }

        mutating func word(_ wanted: String) throws(Failure) {
            let expected = Array(wanted.unicodeScalars)
            guard index + expected.count <= scalars.count,
                  Array(scalars[index..<index + expected.count]) == expected else {
                throw failure("a value is expected")
            }
            index += expected.count
        }

        static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
            scalar.value >= 0x30 && scalar.value <= 0x39
        }
    }
}
