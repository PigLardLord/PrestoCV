import Foundation
@testable import PhraseBankUpdates
import Synchronization

struct Broken: Error {}

// MARK: - The ports in memory

/// The site: what it serves, and what was asked of it.
final class InMemorySite: BankSite {
    struct State {
        var roots: [Int: Data] = [:]
        var manifest: Data?
        /// Thrown in place of the answer to a request, by its name.
        var failures: [String: any Error] = [:]
        var requests: [String] = []
    }

    let state = Mutex(State())
    /// Holds the first answer with a manifest, already read from the site, until it is opened.
    let gate = Mutex<Gate?>(nil)

    func rootMessage(epoch: Int, limit: Int) async throws -> Data? {
        try answer("root \(epoch)", limit) { $0.roots[epoch] }
    }

    func manifest(limit: Int) async throws -> Data? {
        let answer = try answer("manifest", limit) { $0.manifest }
        await gate.withLock { gate in
            defer { gate = nil }
            return gate
        }?.pass()
        return answer
    }

    private func answer(_ name: String, _ limit: Int, _ read: (State) -> Data?) throws -> Data? {
        try state.withLock { state in
            state.requests.append(name)
            if let failure = state.failures[name] { throw failure }
            return read(state)?.prefix(limit + 1)
        }
    }

    func serve(root epoch: Int, _ message: Data) { state.withLock { $0.roots[epoch] = message } }
    func serve(manifest: Data?) { state.withLock { $0.manifest = manifest } }
    func fail(_ request: String, _ error: any Error) { state.withLock { $0.failures[request] = error } }
    var requests: [String] { state.withLock { $0.requests } }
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
    let copies = Mutex<[StoredBankCopy]>([])
    /// Every state given to `save`, written or not.
    let attempts = Mutex<[StoredBankState]>([])
    let failure = Mutex<(any Error)?>(nil)
    let saveFailure = Mutex<(any Error)?>(nil)

    func load() async throws -> [StoredBankCopy] {
        if let error = failure.withLock({ $0 }) { throw error }
        return copies.withLock { $0 }
    }

    func save(_ state: StoredBankState) async throws {
        attempts.withLock { $0.append(state) }
        if let error = saveFailure.withLock({ $0 }) { throw error }
        copies.withLock { $0 = [.state(state)] + $0.prefix(1) }
    }
}

final class InMemoryFloors: BankFloorStore {
    let kept = Mutex<KeptBankFloor?>(nil)
    /// Every floor written, in order.
    let saved = Mutex<[KeptBankFloor]>([])
    let failure = Mutex<(any Error)?>(nil)
    let saveFailure = Mutex<(any Error)?>(nil)

    func load() async throws -> KeptBankFloor? {
        if let error = failure.withLock({ $0 }) { throw error }
        return kept.withLock { $0 }
    }

    func save(_ floor: KeptBankFloor) async throws {
        if let error = saveFailure.withLock({ $0 }) { throw error }
        kept.withLock { $0 = floor }
        saved.withLock { $0.append(floor) }
    }
}

final class InMemoryBaseline: BankBaseline {
    let envelope: Data?
    /// Holds the first read until it is opened.
    let gate: Mutex<Gate?>
    /// How many reads fail before one gives the envelope.
    let failures: Mutex<Int>

    init(envelope: Data?, gate: Gate?, failures: Int) {
        self.envelope = envelope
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
    /// Given to the keepers made after it is set.
    var baselineGate: Gate?
    /// How many reads of the baseline fail first, in the keepers made after it is set.
    var baselineFailures = 0
    let site = InMemorySite()
    let states = InMemoryStates()
    let floors = InMemoryFloors()

    init() throws {
        recovery = try Signer(100)
        signers = try (0..<8).map { try Signer($0) }
        bundle = manifest(epoch: 1, version: 5, Self.bundledFiles)
    }

    /// A new keeper over the device's stores, as each launch of the app makes.
    var keeper: BankTrustKeeper {
        BankTrustKeeper(
            pins: BankPins(
                generation: generation, recoveryKey: recovery.key, epoch: releaseEpoch,
                signingKey: signers[releaseEpoch].key),
            fileLimit: 1_000_000, baseline: InMemoryBaseline(
                envelope: bundle, gate: baselineGate, failures: baselineFailures),
            states: states, floors: floors, site: site, cryptography: StandInCryptography())
    }

    func manifest(epoch: Int, version: Int, _ files: [Int]) -> Data {
        signers[epoch].manifest(Payload.manifest(epoch: epoch, version: version, hashes: files))
    }

    // MARK: The site

    func publish(epoch: Int, version: Int, _ files: [Int]) {
        site.serve(manifest: manifest(epoch: epoch, version: version, files))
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
