import Foundation
@testable import PhraseBankUpdates
import Synchronization
import TradeCVs

struct Broken: Error {}

/// Counts the writes of a process, and ends it before one of them: from then on nothing it does reaches a store.
final class Lifetime: Sendable {
    /// The writes left; nil for a process that nothing ends.
    let left = Mutex<Int?>(nil)

    func write() throws {
        try left.withLock { left in
            guard let writes = left else { return }
            guard writes > 0 else { throw CancellationError() }
            left = writes - 1
        }
    }
}

final class ManualClock: BankClock {
    let time = Mutex(Date(timeIntervalSince1970: 1_800_000_000))
    func now() -> Date { time.withLock { $0 } }
    func advance(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
}

// MARK: - The ports in memory

/// The site: what it serves, and what was asked of it.
final class InMemorySite: BankSite {
    struct State {
        var roots: [Int: Data] = [:]
        var manifest: Data?
        var files: [BankHash: Data] = [:]
        /// Thrown in place of the answer to a request, by its name.
        var failures: [String: any Error] = [:]
        var requests: [String] = []
    }

    let state = Mutex(State())
    /// Holds the first answer with a manifest, already read from the site, until it is opened.
    let gate = Mutex<Gate?>(nil)
    /// Holds the first answer with a file.
    let fileGate = Mutex<Gate?>(nil)
    /// Thrown in place of an answer that a gate held.
    let failsOnceHeld = Mutex<(any Error)?>(nil)

    func rootMessage(epoch: Int, limit: Int) async throws -> Data? {
        try answer("root \(epoch)", limit) { $0.roots[epoch] }
    }

    func manifest(limit: Int) async throws -> Data? {
        let answer = try answer("manifest", limit) { $0.manifest }
        try await hold(gate)
        return answer
    }

    func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        let answer = try answer("file \(hash.hex)", limit) { $0.files[hash] }
        try await hold(fileGate)
        return answer
    }

    private func hold(_ gate: borrowing Mutex<Gate?>) async throws {
        let held = gate.withLock { gate in
            defer { gate = nil }
            return gate
        }
        guard let held else { return }
        await held.pass()
        if let error = failsOnceHeld.withLock({ $0 }) { throw error }
    }

    private func answer(_ name: String, _ limit: Int, _ read: (State) -> Data?) throws -> Data? {
        try state.withLock { state in
            state.requests.append(name)
            if let failure = state.failures[name] { throw failure }
            return read(state)?.prefix(limit + 1)
        }
    }

    func serve(root epoch: Int, _ message: Data) { state.withLock { $0.roots[epoch] = message } }
    func serve(_ file: ServedFile) { state.withLock { $0.files[file.hash] = file.bytes } }
    func serve(manifest: Data?) { state.withLock { $0.manifest = manifest } }
    func fail(_ request: String, _ error: any Error) { state.withLock { $0.failures[request] = error } }
    var requests: [String] { state.withLock { $0.requests } }
    /// The requests since the last time they were taken.
    func takeRequests() -> [String] {
        state.withLock { state in
            defer { state.requests = [] }
            return state.requests
        }
    }
}

/// A place where one caller stops until the test opens it.
actor Gate {
    private var isOpen = false
    private var held: CheckedContinuation<Void, Never>?
    private var arrival: CheckedContinuation<Void, Never>?

    func pass() async {
        await withCheckedContinuation { continuation in
            guard !isOpen else { return continuation.resume() }
            held = continuation
            arrival?.resume()
            arrival = nil
        }
    }

    func arrived() async {
        guard held == nil else { return }
        await withCheckedContinuation { arrival = $0 }
    }

    func open() {
        isOpen = true
        held?.resume()
        held = nil
    }
}

/// The state's two files, written in turn.
final class InMemoryStates: BankStateStore {
    let lifetime: Lifetime
    let copies = Mutex<[StoredBankCopy]>([])
    /// Every state given to `save`, written or not.
    let attempts = Mutex<[StoredBankState]>([])
    let failure = Mutex<(any Error)?>(nil)
    let saveFailure = Mutex<(any Error)?>(nil)
    /// The places of the copies that cannot be read now.
    let hidden = Mutex<Set<Int>>([])

    init(_ lifetime: Lifetime) { self.lifetime = lifetime }

    func load() async throws -> [StoredBankCopy] {
        if let error = failure.withLock({ $0 }) { throw error }
        let hidden = hidden.withLock { $0 }
        return copies.withLock { $0 }.enumerated().map { hidden.contains($0.offset) ? .unreadable : $0.element }
    }

    func save(_ state: StoredBankState) async throws {
        attempts.withLock { $0.append(state) }
        if let error = saveFailure.withLock({ $0 }) { throw error }
        try lifetime.write()
        copies.withLock { $0 = [.state(state)] + $0.prefix(1) }
    }
}

final class InMemoryFloors: BankFloorStore {
    let lifetime: Lifetime
    let kept = Mutex<KeptBankFloor?>(nil)
    /// Whether the floor is there and does not read. A save ends it.
    let isDamaged = Mutex(false)
    /// Every floor written, in order.
    let saved = Mutex<[KeptBankFloor]>([])
    let failure = Mutex<(any Error)?>(nil)
    let saveFailure = Mutex<(any Error)?>(nil)

    init(_ lifetime: Lifetime) { self.lifetime = lifetime }

    func load() async throws -> StoredBankFloor? {
        if let error = failure.withLock({ $0 }) { throw error }
        if isDamaged.withLock({ $0 }) { return .damaged }
        return kept.withLock { $0 }.map { .kept($0) }
    }

    func save(_ floor: KeptBankFloor) async throws {
        if let error = saveFailure.withLock({ $0 }) { throw error }
        try lifetime.write()
        kept.withLock { $0 = floor }
        isDamaged.withLock { $0 = false }
        saved.withLock { $0.append(floor) }
    }
}

final class InMemoryBaseline: BankBaseline {
    let envelope: Data?
    let files: [ServedFile]
    /// Holds the first read until it is opened.
    let gate: Mutex<Gate?>
    /// How many reads fail before one gives the envelope.
    let failures: Mutex<Int>

    init(envelope: Data?, files: [ServedFile], gate: Gate?, failures: Int) {
        self.envelope = envelope
        self.files = files
        self.gate = Mutex(gate)
        self.failures = Mutex(failures)
    }

    func manifest() async throws -> Data {
        await gate.withLock { gate in
            defer { gate = nil }
            return gate
        }?.pass()
        let fails = failures.withLock { left in
            defer { left = max(0, left - 1) }
            return left > 0
        }
        guard let envelope, !fails else { throw Broken() }
        return envelope
    }

    func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        files.first { $0.hash == hash }?.bytes.prefix(limit + 1)
    }
}

/// The downloaded files, in memory.
final class InMemoryFiles: BankFileStore {
    let lifetime: Lifetime
    let held = Mutex<[BankHash: Data]>([:])
    /// The hashes read, in order.
    let reads = Mutex<[BankHash]>([])
    /// Thrown by the reads, by the writes of a file, and by the removals.
    let failure = Mutex<(any Error)?>(nil)
    let saveFailures = Mutex<[BankHash: any Error]>([:])
    let removeFailure = Mutex<(any Error)?>(nil)
    /// Holds the next write of a file, once.
    let saveGate = Mutex<Gate?>(nil)
    /// Runs once, before the next read.
    let beforeRead = Mutex<(@Sendable () -> Void)?>(nil)

    init(_ lifetime: Lifetime) { self.lifetime = lifetime }

    func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        let action = beforeRead.withLock { action in
            defer { action = nil }
            return action
        }
        action?()
        reads.withLock { $0.append(hash) }
        if let error = failure.withLock({ $0 }) { throw error }
        return held.withLock { $0[hash]?.prefix(limit + 1) }
    }

    func save(_ bytes: Data, as hash: BankHash) async throws {
        let gate = saveGate.withLock { gate in
            defer { gate = nil }
            return gate
        }
        await gate?.pass()
        if let error = saveFailures.withLock({ $0[hash] }) { throw error }
        try lifetime.write()
        held.withLock { $0[hash] = bytes }
    }

    func keepOnly(_ hashes: Set<BankHash>) async throws {
        if let error = removeFailure.withLock({ $0 }) { throw error }
        try lifetime.write()
        held.withLock { held in held = held.filter { hashes.contains($0.key) } }
    }

    func put(_ files: ServedFile...) { held.withLock { held in for file in files { held[file.hash] = file.bytes } } }
}

/// The refresh's record, in memory.
final class InMemoryRecords: BankRecordStore {
    let lifetime: Lifetime
    let kept = Mutex<BankRefreshRecord?>(nil)
    let failure = Mutex<(any Error)?>(nil)
    let saveFailure = Mutex<(any Error)?>(nil)

    init(_ lifetime: Lifetime) { self.lifetime = lifetime }

    func load() async throws -> BankRefreshRecord? {
        if let error = failure.withLock({ $0 }) { throw error }
        return kept.withLock { $0 }
    }

    func save(_ record: BankRefreshRecord) async throws {
        if let error = saveFailure.withLock({ $0 }) { throw error }
        try lifetime.write()
        kept.withLock { $0 = record }
    }

    func remove() async throws {
        if let error = saveFailure.withLock({ $0 }) { throw error }
        kept.withLock { $0 = nil }
    }
}

/// A file of the bank as the site serves it, with the entry a manifest writes for it.
struct ServedFile {
    let bytes: Data
    let hash: BankHash
    let entry: WrittenEntry
    /// The request for it, as the site notes it.
    var request: String { "file \(hash.hex)" }

    /// A file whose one line is `text`, so that another text is another file.
    init(
        _ text: String, revision: Int = 1, market: Market = .italy, part: PhraseBankFile.Part = .curated, build: Int = 7
    ) {
        self.init(
            bankFile(text, market: market.rawValue, part: part.rawValue, build: build), revision: revision,
            market: market, part: part)
    }

    /// Other bytes under the hash of `entry`.
    init(damaged entry: WrittenEntry, _ bytes: Data) {
        self.bytes = bytes
        hash = BankHash(entry.sha256)!
        self.entry = entry
    }

    init(_ bytes: Data, revision: Int = 1, market: Market = .italy, part: PhraseBankFile.Part = .curated) {
        self.bytes = bytes
        hash = BankHash(of: bytes, by: StandInCryptography())
        entry = WrittenEntry(
            market: market.rawValue, part: part.rawValue, revision: revision, sha256: hash.hex, bytes: bytes.count)
    }
}

// MARK: - A device

/// A device and the site it reads. Its release is at epoch 1, with a bundle at version 5 that names the files 1 and 2.
/// Another release over the same stores is another `Device` made from this one.
struct Device {
    static let bundledFiles = [1, 2]

    let recovery: Signer
    /// The signing keys by epoch.
    let signers: [Signer]
    var generation = 1
    var releaseEpoch = 1
    var bundle: Data?
    /// The files beside the bundled manifest.
    var bundledContent: [ServedFile] = []
    /// The app's own build.
    var build = 7
    /// Given to the keepers made after it is set.
    var baselineGate: Gate?
    /// How many reads of the baseline fail first, in the keepers made after it is set.
    var baselineFailures = 0
    let site = InMemorySite()
    let clock = ManualClock()
    let lifetime: Lifetime
    let states: InMemoryStates
    let floors: InMemoryFloors
    let files: InMemoryFiles
    let records: InMemoryRecords

    init() throws {
        lifetime = Lifetime()
        states = InMemoryStates(lifetime)
        floors = InMemoryFloors(lifetime)
        files = InMemoryFiles(lifetime)
        records = InMemoryRecords(lifetime)
        recovery = try Signer(100)
        signers = try (0..<8).map { try Signer($0) }
        bundle = manifest(epoch: 1, version: 5, Self.bundledFiles)
    }

    /// A new keeper over the device's stores, as each launch of the app makes.
    var keeper: BankTrustKeeper { keeper(states: states, floors: floors) }

    func keeper(states: any BankStateStore, floors: any BankFloorStore) -> BankTrustKeeper {
        BankTrustKeeper(
            pins: BankPins(
                generation: generation, recoveryKey: recovery.key, epoch: releaseEpoch,
                signingKey: signers[releaseEpoch].key),
            fileLimit: 1_000_000, baseline: baseline,
            states: states, floors: floors, site: site, cryptography: StandInCryptography())
    }

    var baseline: InMemoryBaseline {
        InMemoryBaseline(envelope: bundle, files: bundledContent, gate: baselineGate, failures: baselineFailures)
    }

    /// The reading side of a launch of the app.
    func reader(_ keeper: BankTrustKeeper) -> PhraseBankReader {
        PhraseBankReader(
            keeper: keeper, files: files, baseline: baseline, build: build, cryptography: StandInCryptography())
    }

    /// The refresh of a launch of the app.
    func refresher(_ keeper: BankTrustKeeper) -> PhraseBankRefresher {
        PhraseBankRefresher(
            keeper: keeper, site: site, files: files, records: records, baseline: baseline, clock: clock, build: build,
            cryptography: StandInCryptography())
    }

    /// The app ships these files, under a manifest of its epoch.
    mutating func bundle(version: Int = 5, _ files: ServedFile...) {
        bundle = manifest(epoch: releaseEpoch, version: version, files)
        bundledContent = files
    }

    func manifest(epoch: Int, version: Int, _ files: [ServedFile]) -> Data {
        signers[epoch].manifest(Payload.manifest(epoch: epoch, version: version, files.map(\.entry)))
    }

    func manifest(epoch: Int, version: Int, _ files: [Int]) -> Data {
        signers[epoch].manifest(Payload.manifest(epoch: epoch, version: version, hashes: files))
    }

    // MARK: The site

    func publish(epoch: Int, version: Int, _ files: [Int]) {
        site.serve(manifest: manifest(epoch: epoch, version: version, files))
    }

    /// A manifest of these files, and the files themselves.
    func publish(epoch: Int = 1, version: Int, _ files: ServedFile...) {
        site.serve(manifest: manifest(epoch: epoch, version: version, files))
        for file in files { site.serve(file) }
    }

    func serveStop(epoch: Int, approving files: ServedFile...) {
        let hashes = files.map { "\"\($0.hash.hex)\"" }.joined(separator: ",")
        site.serve(root: epoch, recovery.root(
            "{\"format\":1,\"epoch\":\(epoch),\"action\":\"stop\",\"approved\":[\(hashes)]}"))
    }

    func serveKey(epoch: Int) {
        site.serve(root: epoch, recovery.root(Payload.key(epoch: epoch, signers[epoch])))
    }

    func serveStop(epoch: Int, approved: [Int]) {
        site.serve(root: epoch, recovery.root(Payload.stop(epoch: epoch, approved: approved)))
    }

    // MARK: The person's use

    /// A refresh by a new launch of the app: the keeper is made anew, and knows only what the stores have.
    @discardableResult
    func start() async throws -> BankTrustReport { try await keeper.refresh() }

    /// A load by a new launch of the app.
    func load() async throws -> BankTrustReport { try await keeper.load() }

    /// Loses the state's files, as a reinstall does; the keychain's floor stays.
    func loseState() { states.copies.withLock { $0 = [] } }

    func keepFloor(epoch: Int, version: Int, fingerprint: String?, generation: Int = 1) throws {
        let floor = BankFloor(epoch: epoch, version: version, fingerprint: fingerprint.flatMap(BankHash.init))
        floors.kept.withLock { $0 = floor.map { KeptBankFloor(generation: generation, floor: $0) } }
    }
}

extension BankTrustReport {
    /// The files the device may use, by the tests' numbers; nil while it waits for the site.
    var files: [Int]? { trust.list?.entries.compactMap { Int($0.hash.hex, radix: 16) } }
    /// The place it is at, as `epoch.version`.
    var place: String { "\(trust.floor.epoch).\(trust.floor.version)" }
}
