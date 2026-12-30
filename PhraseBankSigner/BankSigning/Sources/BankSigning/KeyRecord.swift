import Foundation
import PhraseBankUpdates

// MARK: - The recovery key the app pins

/// The recovery key this build of the app pins, with its generation (ADR 0048, section 3). Neither is secret.
public struct RecoveryPin: Sendable, Equatable {
    public let generation: Int
    public let key: BankKey

    /// Refuses a generation below 1 and bytes that are no key.
    public init(generation: Int, publicKey: Data, cryptography: some BankCryptography) throws(BankRefusal) {
        guard generation >= 1 else { throw .generation }
        self.generation = generation
        key = try BankKey(publicKey: publicKey, cryptography: cryptography)
    }
}

// MARK: - The record in the keychain

/// All the app keeps of its key, in one item: the wrapped key, the highest root message it was shown before one named
/// it, the one that named it, the one that ended it, and the last manifest it signed. A change of any of them is one
/// write, so the wrapped key and what it signed never part.
struct KeyRecord: Codable, Equatable {
    /// Where a root message stands: signed by which recovery key, and of which epoch.
    struct RootPlace: Codable, Equatable {
        let generation: Int
        let recoveryKey: String
        let epoch: Int

        var isWhole: Bool { generation >= 1 && epoch >= 1 && BankHash(recoveryKey) != nil }

        func isOf(_ pin: RecoveryPin) -> Bool {
            generation == pin.generation && recoveryKey == pin.key.fingerprint.hex
        }
    }

    /// The last manifest signed. Its bytes and its files are on the disk, under the hashes that this one leads to.
    struct Signed: Codable, Equatable {
        let version: Int
        let fingerprint: String
        /// Of this manifest and of every one before it.
        let revisions: HighestRevisions
    }

    static let schema = 1

    let schemaVersion: Int
    let privateKey: Data
    let publicKey: Data
    /// The highest valid root message that this key was shown while it waited: one that names it is above it. Nil once
    /// it is named.
    var seen: RootPlace?
    /// The `key` message that named this key.
    var naming: RootPlace?
    /// The epoch of the message that stopped this key, or named another in its place.
    var endedAt: Int?
    var signed: Signed?

    init(_ made: MadeKey) {
        schemaVersion = Self.schema
        privateKey = made.privateKey
        publicKey = made.publicKey
    }

    // MARK: Its stored form

    enum Read: Equatable {
        case record(KeyRecord)
        /// It is there and no version of the app will read it.
        case damaged
        /// A newer version of the app wrote it.
        case newer
    }

    /// Reads only the exact bytes that `bytes()` writes.
    static func read(_ bytes: Data) -> Read {
        do {
            guard try JSONDecoder().decode(Schema.self, from: bytes).schemaVersion <= schema else { return .newer }
            let record = try JSONDecoder().decode(KeyRecord.self, from: bytes)
            guard record.isWhole, try record.bytes() == bytes else { return .damaged }
            return .record(record)
        } catch {
            return .damaged
        }
    }

    func bytes() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Whether its parts can stand together: only a named key ends or signs.
    private var isWhole: Bool {
        guard schemaVersion == Self.schema, !privateKey.isEmpty else { return false }
        guard let naming else { return seen?.isWhole ?? true && endedAt == nil && signed == nil }
        return seen == nil && naming.isWhole
            && endedAt.map { $0 > naming.epoch } ?? true
            && signed.map { $0.version >= 1 && BankHash($0.fingerprint) != nil } ?? true
    }

    /// The part that no later version changes.
    private struct Schema: Decodable {
        let schemaVersion: Int
    }
}
