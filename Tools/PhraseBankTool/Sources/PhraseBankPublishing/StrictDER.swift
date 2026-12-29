import Foundation

// MARK: - The signature OpenSSL writes

/// ECDSA's signature in DER, as OpenSSL writes it, made the 64 raw bytes (r, s) of an envelope (ADR 0048, section 8).
enum StrictDER {
    /// Refuses all but one sequence of two minimal positive integers of 256 bits at most, with nothing after them.
    static func raw(_ der: Data) throws(PublishingRefusal) -> Data {
        var rest = Array(der)[...]
        // Two integers of 33 bytes with their heads take 70, so every length is one byte below 0x80.
        guard rest.popFirst() == 0x30, let length = rest.popFirst(), length < 0x80, Int(length) == rest.count else {
            throw .notStrictDER
        }
        let raw = try integer(&rest) + integer(&rest)
        guard rest.isEmpty else { throw .notStrictDER }
        return Data(raw)
    }

    private static func integer(_ rest: inout ArraySlice<UInt8>) throws(PublishingRefusal) -> [UInt8] {
        guard rest.popFirst() == 0x02, let length = rest.popFirst(), (1...33).contains(length), length <= rest.count
        else { throw .notStrictDER }
        var digits = rest.prefix(Int(length))
        rest = rest.dropFirst(Int(length))
        // A high first bit is a negative number, and a zero in front is there only to keep the next one from being it.
        guard let first = digits.first, first < 0x80 else { throw .notStrictDER }
        if first == 0 {
            digits = digits.dropFirst()
            guard let next = digits.first, next >= 0x80 else { throw .notStrictDER }
        }
        guard digits.count <= 32 else { throw .notStrictDER }
        return [UInt8](repeating: 0, count: 32 - digits.count) + digits
    }
}
