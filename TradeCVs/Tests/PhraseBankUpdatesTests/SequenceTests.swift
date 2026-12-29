import Foundation
@testable import PhraseBankUpdates
import Synchronization
import Testing

/// SplitMix64: the same numbers for the same seed, on every platform.
private struct Seeded: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// True once in `count` times.
    mutating func oneIn(_ count: Int) -> Bool { Int.random(in: 0..<count, using: &self) == 0 }
}

private struct Place: Comparable {
    var epoch: Int
    var version: Int

    static func < (left: Place, right: Place) -> Bool {
        (left.epoch, left.version) < (right.epoch, right.version)
    }
}

/// A device, its site and its storage over a random run, with what the device must never go back on.
private struct Run {
    let device: Device
    var random: Seeded
    var keeper: BankTrustKeeper
    /// The place of the last message published, and the one of each message by its bytes.
    var newest = Place(epoch: 1, version: 5)
    var places: [Data: Place] = [:]
    var manifests: [Data] = []
    /// The files withdrawn by the stop of an epoch, and those that no stop has withdrawn.
    var withdrawn: [Int: Set<Int>] = [:]
    var approved = Set(Device.bundledFiles)
    var lastFile = 2
    /// The highest place the keeper has taken, whether or not it could write it.
    var taken = Place(epoch: 1, version: 5)
    /// The highest place this launch has tried to write.
    var attempted = Place(epoch: 1, version: 5)
    /// Whether this launch has read or written the floor, and whether it has offered lines without one.
    var knowsTheFloor = false
    var hasTakenAManifest = false

    init(seed: UInt64) throws {
        device = try Device()
        random = Seeded(state: seed)
        keeper = device.keeper
        publish()
    }

    // MARK: The site

    var signs: Bool { newest.version > 0 }

    /// A manifest of the next version, with one file more and perhaps one less.
    mutating func publish() {
        lastFile += 1
        approved.insert(lastFile)
        newest.version += 1
        let files = approved.sorted().dropFirst(random.oneIn(2) && approved.count > 1 ? 1 : 0)
        let manifest = device.manifest(epoch: newest.epoch, version: newest.version, Array(files))
        places[manifest] = newest
        manifests.append(manifest)
        device.site.serve(manifest: manifest)
    }

    mutating func stop() {
        newest = Place(epoch: newest.epoch + 1, version: 0)
        let kept = Set(approved.sorted().filter { _ in random.oneIn(2) })
        withdrawn[newest.epoch] = approved.subtracting(kept)
        approved = kept
        let message = device.recovery.root(Payload.stop(epoch: newest.epoch, approved: approved.sorted()))
        places[message] = newest
        device.site.serve(root: newest.epoch, message)
    }

    /// The key after a stop, with its first manifest.
    mutating func restart() {
        newest.epoch += 1
        device.serveKey(epoch: newest.epoch)
        publish()
    }

    mutating func publishSomething() {
        if signs, random.oneIn(3), newest.epoch < 6 {
            stop()
        } else if !signs {
            restart()
        } else if signs {
            publish()
        }
    }

    // MARK: The storage

    private mutating func failure() -> (any Error)? {
        guard random.oneIn(3) else { return nil }
        return random.oneIn(2) ? Broken() as any Error : CancellationError()
    }

    mutating func disturb() {
        let failures = (state: failure(), floor: failure())
        device.states.saveFailure.withLock { $0 = failures.state }
        device.floors.saveFailure.withLock { $0 = failures.floor }
        let unreadable = (state: random.oneIn(4), floor: random.oneIn(12))
        device.states.failure.withLock { $0 = unreadable.state ? Broken() : nil }
        device.floors.failure.withLock { $0 = unreadable.floor ? Broken() : nil }
        if random.oneIn(15) {
            let hasFloor = device.floors.kept.withLock { $0 != nil }
            device.floors.isDamaged.withLock { $0 = $0 || hasFloor }
            // A floor that this launch has not read yet is lost to it.
            if hasFloor, !knowsTheFloor { taken = attempted }
        }
        if random.oneIn(10) { device.loseState() }
        if random.oneIn(10) {
            device.states.copies.withLock { if !$0.isEmpty { $0[0] = .damaged } }
        }
        let hidden: Set<Int> = random.oneIn(6) ? (random.oneIn(3) ? [0, 1] : [0]) : []
        device.states.hidden.withLock { $0 = hidden }
        let replayed = random.oneIn(3) ? manifests.randomElement(using: &random) : manifests.last
        device.site.serve(manifest: replayed)
        let siteFails = random.oneIn(6)
        device.site.state.withLock { $0.failures = siteFails ? ["manifest": Broken()] : [:] }
    }

    func heal() {
        device.states.saveFailure.withLock { $0 = nil }
        device.floors.saveFailure.withLock { $0 = nil }
        device.states.failure.withLock { $0 = nil }
        device.states.hidden.withLock { $0 = [] }
        device.floors.failure.withLock { $0 = nil }
        device.site.serve(manifest: manifests.last)
        device.site.state.withLock { $0.failures = [:] }
    }

    // MARK: The device

    /// Raises `taken` to what the keeper tried to write and to the floor the device keeps.
    mutating func noteTaken() {
        for state in device.states.attempts.withLock({ attempts in
            defer { attempts = [] }
            return attempts
        }) {
            let messages = state.rootMessages + [state.manifest].compactMap { $0 }
            attempted = max(attempted, messages.compactMap { places[$0] }.max() ?? attempted)
        }
        taken = max(taken, attempted)
        if !floorIsDamaged, let floor = device.floors.kept.withLock({ $0?.floor }) {
            taken = max(taken, Place(epoch: floor.epoch, version: floor.version))
        }
    }

    var floorIsDamaged: Bool { device.floors.isDamaged.withLock { $0 } }

    /// The place of a state that verifies.
    func place(of state: StoredBankState) -> Place? {
        (state.rootMessages + [state.manifest].compactMap { $0 }).compactMap { places[$0] }.max()
    }

    /// A new launch of the app, which knows only what was written.
    mutating func relaunch() {
        keeper = device.keeper
        knowsTheFloor = false
        hasTakenAManifest = false
        attempted = Place(epoch: 1, version: 5)
        taken = attempted
        noteTaken()
    }

    /// With the floor lost, all that a launch can know is the newest state on the disk, which it waits for while it
    /// cannot be read, and it offers nothing before the site has given a manifest.
    mutating func checkLostFloor(_ report: BankTrustReport, refreshed: Bool, wasDamaged: Bool, onDisk: Place?) {
        guard wasDamaged, !knowsTheFloor else { return }
        if report.files != nil { #expect(refreshed || hasTakenAManifest) }
        hasTakenAManifest = hasTakenAManifest || report.files != nil
        let place = Place(epoch: report.trust.floor.epoch, version: report.trust.floor.version)
        if let onDisk { #expect(place >= onDisk) }
    }

    mutating func call() async throws {
        let refreshes = random.oneIn(2), wasDamaged = floorIsDamaged
        let onDisk = device.states.copies.withLock { copies in
            copies.compactMap { copy in if case .state(let state) = copy { place(of: state) } else { nil } }.max()
        }
        // A call that a write then ends has read the floor all the same.
        let readsTheFloor = !wasDamaged && device.floors.failure.withLock { $0 == nil }
        defer { knowsTheFloor = knowsTheFloor || readsTheFloor || wasDamaged && !floorIsDamaged }
        do {
            let report = try await refreshes ? keeper.refresh() : keeper.load()
            noteTaken()
            check(report)
            checkLostFloor(report, refreshed: refreshes, wasDamaged: wasDamaged, onDisk: onDisk)
        } catch is CancellationError {
            noteTaken()
            // It may have taken a manifest before it ended.
            if refreshes { hasTakenAManifest = true }
        } catch BankTrustError.floorUnreadable {
            noteTaken()
        }
    }

    func check(_ report: BankTrustReport) {
        guard let files = report.files else { return }
        let place = Place(epoch: report.trust.floor.epoch, version: report.trust.floor.version)
        #expect(place >= taken)
        for (epoch, gone) in withdrawn where epoch <= taken.epoch {
            #expect(gone.isDisjoint(with: files), "a file the stop of epoch \(epoch) withdrew")
        }
    }

    func checkRecovered(_ report: BankTrustReport) {
        #expect(report.files != nil)
        #expect(report.place == "\(newest.epoch).\(newest.version)")
        check(report)
    }
}

/// Random runs with fixed seeds: what no single case above thought of (ADR 0048, section 3).
@Suite("Phrase bank updates - random sequences")
struct SequenceTests {
    @Test("A device never goes back, whatever fails, and recovers once its storage and the site do", arguments: 0..<8)
    func neverGoesBack(block: Int) async throws {
        for seed in 0..<15 {
            var run = try Run(seed: UInt64(block * 1_000 + seed))
            for _ in 0..<30 {
                if run.random.oneIn(3) { run.publishSomething() }
                if run.random.oneIn(6) { run.relaunch() }
                run.disturb()
                try await run.call()
            }
            run.heal()
            // By the keeper that went through it, or by a new launch.
            if run.random.oneIn(2) { run.relaunch() }
            // A lost floor waits for a manifest, which a site that ends with a stop does not have yet.
            if run.floorIsDamaged, !run.signs {
                _ = try await run.keeper.refresh()
                if run.floorIsDamaged {
                    #expect(try await run.device.load().files == nil)
                    run.restart()
                }
            }
            run.checkRecovered(try await run.keeper.refresh())
            let next = try await run.device.load()
            run.checkRecovered(next)
            // A copy that does not read stays until the next save, and the other one is enough.
            #expect(next.faults.allSatisfy { $0 == .stateUnreadable })
        }
    }
}
