// MARK: - The strict JSON of the signed messages

/// A value of a manifest, a root message or their envelope. The formats have no fraction and no boolean, so the reader
/// knows none.
enum JSONValue: Equatable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case integer(Int)
    case null
}

/// Reads the JSON of ADR 0048 strictly. `JSONDecoder` keeps one of two equal keys without a word, and reads `1.0` as a
/// whole number; here one text has one reading, the same on every platform. The caller has already bounded the size.
struct StrictJSON {
    /// The deepest nesting a format of the bank has is three; anything deeper is refused before it is read.
    private static let maximumDepth = 4

    private let bytes: [UInt8]
    private var position = 0

    private init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    static func value(of bytes: some Sequence<UInt8>) throws(BankRefusal) -> JSONValue {
        var reader = StrictJSON(Array(bytes))
        let value = try reader.value(depth: 1)
        reader.skipSpace()
        guard reader.next == nil else { throw .syntax }
        return value
    }

    // MARK: Reading

    private var next: UInt8? { position < bytes.count ? bytes[position] : nil }

    private mutating func skipSpace() {
        while let byte = next, [0x20, 0x09, 0x0A, 0x0D].contains(byte) { position += 1 }
    }

    /// Goes past `byte` if it comes next.
    private mutating func skip(_ byte: Character) -> Bool {
        guard next == byte.asciiValue else { return false }
        position += 1
        return true
    }

    private mutating func expect(_ byte: Character) throws(BankRefusal) {
        guard skip(byte) else { throw .syntax }
    }

    private mutating func value(depth: Int) throws(BankRefusal) -> JSONValue {
        guard depth <= Self.maximumDepth else { throw .syntax }
        skipSpace()
        if skip("{") { return .object(try members(depth: depth)) }
        if skip("[") { return .array(try elements(depth: depth)) }
        if skip("\"") { return .string(try string()) }
        if skip("n") {
            for letter in "ull" { try expect(letter) }
            return .null
        }
        return .integer(try integer())
    }

    private mutating func members(depth: Int) throws(BankRefusal) -> [String: JSONValue] {
        var members: [String: JSONValue] = [:]
        skipSpace()
        if skip("}") { return members }
        repeat {
            skipSpace()
            try expect("\"")
            let key = try string()
            // Swift holds the Kelvin sign equal to the letter K, so only ASCII makes equal keys the same bytes.
            guard key.utf8.allSatisfy({ $0 < 0x80 }) else { throw .unknownKey }
            skipSpace()
            try expect(":")
            guard members.updateValue(try value(depth: depth + 1), forKey: key) == nil else { throw .repeatedKey }
            skipSpace()
        } while skip(",")
        try expect("}")
        return members
    }

    private mutating func elements(depth: Int) throws(BankRefusal) -> [JSONValue] {
        var elements: [JSONValue] = []
        skipSpace()
        if skip("]") { return elements }
        repeat {
            elements.append(try value(depth: depth + 1))
            skipSpace()
        } while skip(",")
        try expect("]")
        return elements
    }

    /// A whole number in the one way JSON writes it: no leading zero, no fraction, no exponent.
    private mutating func integer() throws(BankRefusal) -> Int {
        let start = position
        _ = skip("-")
        let digits = position
        while let byte = next, (0x30...0x39).contains(byte) { position += 1 }
        guard position > digits, position == digits + 1 || bytes[digits] != 0x30,
              let number = Int(String(decoding: bytes[start..<position], as: UTF8.self))
        else { throw .syntax }
        return number
    }

    // MARK: Strings

    /// The rest of a string whose opening quote was read, with exactly the scalars it writes.
    private mutating func string() throws(BankRefusal) -> String {
        var text: [UInt8] = []
        while let byte = next {
            position += 1
            switch byte {
            case 0x22:
                guard let string = String(validating: text, as: UTF8.self) else { throw .syntax }
                return string
            case 0x5C: text += try escaped()
            case 0x00..<0x20: throw .syntax
            default: text.append(byte)
            }
        }
        throw .syntax
    }

    private mutating func escaped() throws(BankRefusal) -> [UInt8] {
        guard let byte = next else { throw .syntax }
        position += 1
        switch byte {
        case 0x22, 0x5C, 0x2F: return [byte]
        case 0x62: return [0x08]
        case 0x66: return [0x0C]
        case 0x6E: return [0x0A]
        case 0x72: return [0x0D]
        case 0x74: return [0x09]
        case 0x75: return Array(String(Character(try unicode())).utf8)
        default: throw .syntax
        }
    }

    /// The scalar of `\uXXXX`, or of two of them that make a surrogate pair. Half a pair is refused.
    private mutating func unicode() throws(BankRefusal) -> Unicode.Scalar {
        let first = try codeUnit()
        if let scalar = Unicode.Scalar(first) { return scalar }
        guard (0xD800..<0xDC00).contains(first) else { throw .syntax }
        try expect("\\")
        try expect("u")
        let second = try codeUnit()
        guard (0xDC00..<0xE000).contains(second),
              let scalar = Unicode.Scalar(0x10000 + (first - 0xD800) * 0x400 + (second - 0xDC00))
        else { throw .syntax }
        return scalar
    }

    private mutating func codeUnit() throws(BankRefusal) -> UInt32 {
        var unit: UInt32 = 0
        for _ in 0..<4 {
            guard let byte = next, let digit = Character(Unicode.Scalar(byte)).hexDigitValue else { throw .syntax }
            unit = unit * 16 + UInt32(digit)
            position += 1
        }
        return unit
    }
}

// MARK: - The fields of an object

/// An object that holds exactly the keys its format names.
struct JSONFields {
    private let members: [String: JSONValue]

    init(_ value: JSONValue, keys: Set<String>) throws(BankRefusal) {
        guard case .object(let members) = value else { throw .syntax }
        guard keys.isSuperset(of: members.keys) else { throw .unknownKey }
        for key in keys.sorted() where members[key] == nil { throw .field(key) }
        self.members = members
    }

    func value(_ key: String) throws(BankRefusal) -> JSONValue {
        guard let value = members[key] else { throw .field(key) }
        return value
    }

    func string(_ key: String) throws(BankRefusal) -> String {
        guard case .string(let string) = try value(key) else { throw .field(key) }
        return string
    }

    func string(_ key: String, where holds: (String) -> Bool) throws(BankRefusal) -> String {
        let string = try string(key)
        guard holds(string) else { throw .field(key) }
        return string
    }

    func integer(_ key: String, in range: ClosedRange<Int>) throws(BankRefusal) -> Int {
        guard case .integer(let number) = try value(key), range.contains(number) else { throw .field(key) }
        return number
    }

    func array(_ key: String, atMost count: Int) throws(BankRefusal) -> [JSONValue] {
        guard case .array(let elements) = try value(key), elements.count <= count else { throw .field(key) }
        return elements
    }

    func hash(_ key: String) throws(BankRefusal) -> BankHash {
        guard let hash = BankHash(try string(key)) else { throw .field(key) }
        return hash
    }
}
