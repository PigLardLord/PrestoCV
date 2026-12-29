import Foundation
import PhraseBankUpdates

// MARK: - The floor in the keychain

/// Why the floor was not read or written. It tells no value of it.
public enum BankKeychainFailure: Error, Sendable, Equatable {
    /// The device has not been unlocked since it started: a later call reads the item.
    case locked
    /// A newer version of the app wrote it. It is left as it is.
    case newerSchema(Int)
    /// What was to be written would not read back as it is.
    case wouldNotReadBack
    /// The keychain refused, with its code.
    case refused(Int32)
}

/// The one item that holds the floor. Each call is a single operation of the keychain and gives its code; an update
/// changes the value of the item that is there, or nothing.
protocol KeychainItem: Sendable {
    func read() -> (status: Int32, value: Data?)
    func add(_ value: Data) -> Int32
    func update(_ value: Data) -> Int32
}

/// The codes of the keychain that mean something here, written as numbers so that their rules are tested on every
/// platform. A test on Apple's holds them to the names of the Security framework.
enum KeychainStatus {
    static let success: Int32 = 0
    static let notFound: Int32 = -25_300
    static let interactionNotAllowed: Int32 = -25_308
    static let decode: Int32 = -26_275
}

/// The adapter of `BankFloorStore`: one keychain item, of schema 1 (`BankFloorV1`), which outlives the app's files and
/// its removal (ADR 0048, section 6).
///
/// - An item that is there is `damaged` only when no later call could read a floor in it. One that is locked, that the
///   keychain refuses to give for any other reason, or that a newer version of the app wrote (R12) throws, and is
///   never written over.
/// - A write is one operation: it changes the item in place, or adds the first. Nothing is ever deleted, so a write
///   that fails or a process that ends leaves the floor that was there.
///
/// The composition makes one for the app, and the actor serves its calls one at a time.
public actor KeychainBankFloors: BankFloorStore {
    private let item: any KeychainItem

    init(item: any KeychainItem) {
        self.item = item
    }

    public func load() async throws -> StoredBankFloor? {
        try found()
    }

    public func save(_ floor: KeptBankFloor) async throws {
        let bytes = try BankFloorV1(floor).bytes()
        // What is there and may not be written over throws here.
        let isThere = try found() != nil
        let status = isThere ? item.update(bytes) : item.add(bytes)
        guard status == KeychainStatus.success else { throw Self.failure(status) }
    }

    private func found() throws(BankKeychainFailure) -> StoredBankFloor? {
        let (status, value) = item.read()
        switch status {
        case KeychainStatus.success: return try BankFloorV1.floor(in: value ?? Data())
        case KeychainStatus.notFound: return nil
        case KeychainStatus.decode: return .damaged
        default: throw Self.failure(status)
        }
    }

    private static func failure(_ status: Int32) -> BankKeychainFailure {
        status == KeychainStatus.interactionNotAllowed ? .locked : .refused(status)
    }
}

// MARK: - The stored form

/// The value of the item, schema 1, in JSON with its keys in order. Only the exact bytes that a save writes are read.
struct BankFloorV1: Codable, Equatable {
    static let version = 1

    let schemaVersion: Int
    let generation: Int
    let epoch: Int
    /// The manifest's version, not the schema's.
    let version: Int
    let fingerprint: String?

    init(_ kept: KeptBankFloor) {
        schemaVersion = Self.version
        generation = kept.generation
        epoch = kept.floor.epoch
        version = kept.floor.version
        fingerprint = kept.floor.fingerprint?.hex
    }

    /// The bytes to write; never some that would not read back as this floor.
    func bytes() throws(BankKeychainFailure) -> Data {
        guard let kept, let bytes = encoded(), try Self.floor(in: bytes) == .kept(kept) else {
            throw .wouldNotReadBack
        }
        return bytes
    }

    /// The floor in the bytes, or `damaged`. Those of a newer schema throw.
    static func floor(in bytes: Data) throws(BankKeychainFailure) -> StoredBankFloor {
        let schema: Int
        let stored: BankFloorV1
        do {
            schema = try JSONDecoder().decode(Schema.self, from: bytes).schemaVersion
        } catch {
            return .damaged
        }
        guard schema <= version else { throw .newerSchema(schema) }
        do {
            stored = try JSONDecoder().decode(BankFloorV1.self, from: bytes)
        } catch {
            return .damaged
        }
        guard schema == version, stored.encoded() == bytes, let kept = stored.kept else { return .damaged }
        return .kept(kept)
    }

    /// Nil when the numbers or the fingerprint are none of a floor's.
    private var kept: KeptBankFloor? {
        let hash = fingerprint.flatMap { BankHash($0) }
        guard generation >= 1, (hash == nil) == (fingerprint == nil),
              let floor = BankFloor(epoch: epoch, version: version, fingerprint: hash)
        else { return nil }
        return KeptBankFloor(generation: generation, floor: floor)
    }

    private func encoded() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        do {
            return try encoder.encode(self)
        } catch {
            return nil
        }
    }

    /// The part that no later version changes.
    private struct Schema: Decodable {
        let schemaVersion: Int
    }
}
