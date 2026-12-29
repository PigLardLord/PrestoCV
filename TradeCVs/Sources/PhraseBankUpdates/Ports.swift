import Foundation

// MARK: - The ports of the bank's trust (ADR 0048, section 10)

/// SHA-256 and the check of an ECDSA signature on P-256 with SHA-256. Quick and in memory.
public protocol BankCryptography: Sendable {
    /// Whether 65 bytes in X9.63 form are a point of the curve.
    func isOnCurve(_ publicKey: Data) -> Bool
    /// Whether `signature`, 64 raw bytes (r, s), is that of `message` by the key.
    func isValid(signature: Data, of message: Data, by publicKey: Data) -> Bool
    /// The 32 bytes of the hash.
    func sha256(_ bytes: Data) -> Data
}

/// The signed messages of the site, an untrusted channel. An answer is read up to `limit` plus one byte, so that a
/// larger one is seen and refused without being taken whole. Nil when the site answers that it does not have it; any
/// other failure throws, and a `CancellationError` passes through.
///
/// For the adapter: every request needs a timeout, since the keeper's calls wait in line and one refresh that hangs
/// holds them all. For whoever decides when to refresh: with no usable list a refresh is due, whatever the limits by
/// day and hour say, since only the site ends that.
public protocol BankSite: Sendable {
    func rootMessage(epoch: Int, limit: Int) async throws -> Data?
    func manifest(limit: Int) async throws -> Data?
}

/// The signed messages a device keeps, as they came. The epoch, the key and the list are derived from them at each
/// load, so none is written here on its own.
///
/// The files set aside and the times of the last check and success (ADR 0048, section 6) are not here, and must not be
/// added: each save replaces the whole state, and would erase them. They get a port and a file of their own with the
/// refresh of the files, which uses them first.
public struct StoredBankState: Sendable, Equatable {
    public let generation: Int
    public let rootMessages: [Data]
    public let manifest: Data?

    public init(generation: Int, rootMessages: [Data], manifest: Data?) {
        self.generation = generation
        self.rootMessages = rootMessages
        self.manifest = manifest
    }
}

/// A copy of the state, as the store finds it.
public enum StoredBankCopy: Sendable, Equatable {
    case state(StoredBankState)
    /// The file is there and does not read as a state.
    case unreadable
}

/// The state's copies on the disk. A `CancellationError` passes through, but a write that has started ignores the
/// cancellation and ends: whether it was done is never in doubt.
public protocol BankStateStore: Sendable {
    /// The copies, the newest first; none before the first is written.
    func load() async throws -> [StoredBankCopy]
    /// Writes a new copy whole, or leaves the ones there as they are.
    func save(_ state: StoredBankState) async throws
}

/// The floor, with the generation it belongs to.
public struct KeptBankFloor: Sendable, Equatable {
    public let generation: Int
    public let floor: BankFloor

    public init(generation: Int, floor: BankFloor) {
        self.generation = generation
        self.floor = floor
    }
}

/// The floor, kept apart from the state so that it outlives it. A `CancellationError` passes through, but a write that
/// has started ignores the cancellation and ends.
///
/// For the adapter: it must tell a floor that is locked now, which a later call reads, from one that is there and does
/// not read, which no call will. Both throw today, and the second leaves the device without lines for good: what it
/// gives is an open point of ADR 0048 (section 6), for the pull request that brings the keychain.
public protocol BankFloorStore: Sendable {
    /// Nil only when none was ever kept: a floor that cannot be read throws, or the device could go back.
    func load() async throws -> KeptBankFloor?
    func save(_ floor: KeptBankFloor) async throws
}

/// The bank inside the app.
public protocol BankBaseline: Sendable {
    /// The envelope of the bundled manifest.
    func manifest() async throws -> Data
}
