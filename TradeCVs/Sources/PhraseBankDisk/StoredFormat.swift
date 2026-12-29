import Foundation

// MARK: - A stored file with a schema

/// What a store writes: a DTO with its `schemaVersion` at the top, read strictly (R12).
protocol StoredFormat: Codable, Equatable {
    static var version: Int { get }
    static var maxBytes: Int { get }
}

extension StoredFormat {
    /// The file at `url`; nil when none is there. A file over the limit is `damaged`, since no store writes one.
    static func read(_ url: URL) throws(BankDiskFailure) -> Self? {
        guard let bytes = try WholeFile.read(url, limit: maxBytes) else { return nil }
        return try decoded(bytes)
    }

    /// Writes the file whole, and nothing that would not read back as it is.
    func write(to url: URL) throws(BankDiskFailure) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let bytes: Data
        let readBack: Self
        do {
            bytes = try encoder.encode(self)
            readBack = try Self.decoded(bytes)
        } catch {
            throw .wouldNotReadBack
        }
        guard readBack == self else { throw .wouldNotReadBack }
        try WholeFile.write(bytes, to: url)
    }

    private static func decoded(_ bytes: Data) throws(BankDiskFailure) -> Self {
        guard bytes.count <= maxBytes else { throw .damaged }
        let schema: Int
        do {
            schema = try JSONDecoder().decode(StoredSchema.self, from: bytes).schemaVersion
        } catch {
            throw .damaged
        }
        guard schema <= version else { throw .newerSchema(schema) }
        guard schema == version else { throw .damaged }
        do {
            return try JSONDecoder().decode(Self.self, from: bytes)
        } catch {
            throw .damaged
        }
    }
}

/// The part of a stored file that no later version changes.
private struct StoredSchema: Decodable {
    let schemaVersion: Int
}

// MARK: - Strict fields

/// The fields of an object that holds no key but the ones its format names.
struct StrictFields<Key: CodingKey & CaseIterable> {
    private let container: KeyedDecodingContainer<Key>
    private let path: [any CodingKey]

    init(_ decoder: any Decoder) throws {
        container = try decoder.container(keyedBy: Key.self)
        path = decoder.codingPath
        let known = Set(Key.allCases.map(\.stringValue))
        let found = try decoder.container(keyedBy: AnyKey.self).allKeys
        guard found.allSatisfy({ known.contains($0.stringValue) }) else { throw invalid("a key that is not known") }
    }

    func value<Value: Decodable>(_ key: Key, _ type: Value.Type) throws -> Value {
        try container.decode(type, forKey: key)
    }

    /// Nil only for a key that is not there: a null is no value of the format.
    func optional<Value: Decodable>(_ key: Key, _ type: Value.Type) throws -> Value? {
        container.contains(key) ? try container.decode(type, forKey: key) : nil
    }

    func number(_ key: Key, in range: ClosedRange<Int>) throws -> Int {
        let number = try value(key, Int.self)
        guard range.contains(number) else { throw invalid("a number out of its range") }
        return number
    }

    func invalid(_ reason: String) -> DecodingError {
        DecodingError.dataCorrupted(DecodingError.Context(codingPath: path, debugDescription: reason))
    }
}

private struct AnyKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
