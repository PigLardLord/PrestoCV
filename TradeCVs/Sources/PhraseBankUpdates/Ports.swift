import Foundation

// MARK: - The ports of the bank's updates (ADR 0048, section 10)

/// SHA-256 and the check of an ECDSA signature on P-256 with SHA-256. Quick and in memory.
public protocol BankCryptography: Sendable {
    /// Whether 65 bytes in X9.63 form are a point of the curve.
    func isOnCurve(_ publicKey: Data) -> Bool
    /// Whether `signature`, 64 raw bytes (r, s), is that of `message` by the key.
    func isValid(signature: Data, of message: Data, by publicKey: Data) -> Bool
    /// The 32 bytes of the hash.
    func sha256(_ bytes: Data) -> Data
}

/// The site's answers, an untrusted channel: the signed messages and the files they name. An answer is read up to
/// `limit` plus one byte, so that a larger one is seen and refused without being taken whole. Nil when the site answers
/// that it does not have it; any other failure throws, and a `CancellationError` passes through.
///
/// For the adapter: every request needs a timeout, and ends when its task is cancelled, since the keeper's calls and
/// the refreshes wait in line and one that hangs holds them all. No call says which refresh it is part of, so what the
/// host sent for one request must not come back to it with another: a session for each request keeps the rule of
/// section 1. On a constrained path (Low Data Mode) every call throws.
public protocol BankSite: Sendable {
    func rootMessage(epoch: Int, limit: Int) async throws -> Data?
    func manifest(limit: Int) async throws -> Data?
    /// The file of this hash, which nothing has checked yet.
    func file(_ hash: BankHash, limit: Int) async throws -> Data?
}

/// The signed messages a device keeps, as they came. The epoch, the key and the list are derived from them at each
/// load, so none is written here on its own.
///
/// The files set aside and the times of the last check and success (ADR 0048, section 6) are not here, and must not be
/// added: each save replaces the whole state, and would erase them. They are a `BankRefreshRecord`.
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
    /// It is there and does not read as a state, and no later call will read it.
    case damaged
    /// It cannot be read now, or a newer version of the app wrote it: a later call may read it.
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

/// The floor as the store finds it.
public enum StoredBankFloor: Sendable, Equatable {
    case kept(KeptBankFloor)
    /// It is there and does not read as a floor, and no later call will read it. What it was is not known.
    case damaged
}

/// The floor, kept apart from the state so that it outlives it. A `CancellationError` passes through, but a write that
/// has started ignores the cancellation and ends.
public protocol BankFloorStore: Sendable {
    /// Nil only when none was ever kept, and `damaged` only when no later call could read it. One that is locked now,
    /// or that a newer version of the app wrote, throws, or the device could go back.
    func load() async throws -> StoredBankFloor?
    /// Writes the floor in place of the one there, a damaged one too, or leaves it as it is. One that `load` throws for
    /// is never written over.
    func save(_ floor: KeptBankFloor) async throws
}

/// The bank inside the app.
public protocol BankBaseline: Sendable {
    /// The envelope of the bundled manifest.
    func manifest() async throws -> Data
    /// The bundled file of this hash, read up to `limit` plus one byte; nil when the app ships none.
    func file(_ hash: BankHash, limit: Int) async throws -> Data?
}

// MARK: - The ports of the bank's files

/// The downloaded files on the disk, named by hash. It judges nothing: whoever reads a file checks its bytes. A
/// `CancellationError` passes through, but a write that has started ignores the cancellation and ends.
public protocol BankFileStore: Sendable {
    /// The file of this hash, read up to `limit` plus one byte; nil when it is not there.
    func file(_ hash: BankHash, limit: Int) async throws -> Data?
    /// Writes the file whole under its hash, or leaves what is there as it is.
    func save(_ bytes: Data, as hash: BankHash) async throws
    /// Removes everything but these files: other files, and what a write that did not end left behind. It goes on past
    /// one it cannot remove, and then throws.
    func keepOnly(_ hashes: Set<BankHash>) async throws
}

/// What the refresh notes for itself, apart from the trust state. It tells the moments the person used the coach, so
/// erasing their data removes it.
public struct BankRefreshRecord: Sendable, Equatable {
    /// When the site was last checked, whatever came of it.
    public var lastCheck: Date?
    /// When a check last succeeded.
    public var lastSuccess: Date?
    /// The files that match their hash and were refused, with the build of the app that refused them: the same bytes
    /// would fail again in it, and may pass in another.
    public var setAside: [BankHash: Int]

    public init(lastCheck: Date?, lastSuccess: Date?, setAside: [BankHash: Int]) {
        self.lastCheck = lastCheck
        self.lastSuccess = lastSuccess
        self.setAside = setAside
    }
}

/// The refresh's record on the disk. Losing it costs a check of the site and the download of a file set aside, never
/// more. A `CancellationError` passes through, but a write that has started ignores the cancellation and ends.
public protocol BankRecordStore: Sendable {
    /// Nil when none is there; one that does not read throws.
    func load() async throws -> BankRefreshRecord?
    /// Writes the record whole, or leaves the one there as it is.
    func save(_ record: BankRefreshRecord) async throws
    func remove() async throws
}

/// The time now.
public protocol BankClock: Sendable {
    func now() -> Date
}
