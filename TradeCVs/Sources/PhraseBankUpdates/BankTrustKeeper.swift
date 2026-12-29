import Foundation

// MARK: - What a load and a check of the site give

/// The trust state now, and what went wrong on the way to it. A fault never widens what the device trusts.
public struct BankTrustReport: Sendable, Equatable {
    public let trust: BankTrust
    public let faults: [BankTrustFault]
}

/// Something refused, missing or not kept, as a code for the log.
public enum BankTrustFault: Sendable, Equatable {
    /// The store, or one copy of the state, does not read.
    case stateUnreadable
    /// A copy of the state broke a rule, and was not used.
    case stateRefused(BankRefusal)
    /// The floor on the device is there and does not read. Without a list, the device waits for a manifest of the site.
    case floorDamaged
    /// The newest state is not on the disk. The keeper holds it and tries again at each call, with this fault until a
    /// save succeeds: a refresh that has it is not a successful one.
    case stateNotSaved
    /// The floor is not kept yet. Each call tries again, with this fault until it is.
    case floorNotSaved
    /// The site gave no answer.
    case siteUnreachable
    /// The root messages end before this one.
    case rootMessageRefused(epoch: Int, BankRefusal)
    /// The site answers that it has no manifest.
    case manifestMissing
    case manifestRefused(BankRefusal)
}

/// Why there is no trust state at all, hence no ready line.
public enum BankTrustError: Error, Sendable, Equatable {
    /// The bundled manifest is not there, breaks a rule (nil when it does not read), or is not of the release's epoch.
    /// The release's check refuses such a build.
    case bundle(BankRefusal?)
    /// There may be a floor, and it cannot be read now, or it is damaged and the state cannot be read now either: going
    /// on without it could take the device back.
    case floorUnreadable
    /// The floor is of a later generation of the recovery key than this version knows.
    case laterGeneration
}

// MARK: - Loading and refreshing

/// Holds the trust state of the device and brings it up to the site's (ADR 0048, section 3). No caller hands it a trust
/// state: each call reads what the device keeps. A process has one keeper for its stores (R4).
///
/// **One call at a time.** Each `load` and `refresh` runs alone, in the order they came, so none works on a state that
/// another is replacing. A cancelled call that is still waiting ends without touching anything, once the one before it
/// ends. Only a `load` made during a refresh never waits for the site: it answers with the state the keeper has already
/// verified, and until it has verified one it waits for the load step of each refresh in turn.
///
/// **The guards of a refresh, in order.** The first two are those of a load.
/// 1. The device: the bundled manifest reads strictly and is of the release's epoch; the floor reads, and is not of a
///    later generation. Otherwise the call throws. An earlier generation's floor and copies are dropped. A damaged
///    floor is the one this process last knew, or else it is lost (below).
/// 2. The state: the newest copy of this generation of which every envelope verifies and which does not stand below the
///    floor, else the bundle under the same floor. What an earlier call took and could not write whole
///    comes before both, unless it is below them.
/// 3. Each root message above the device's epoch: its size, the chain's 8 MiB, its envelope, the recovery key's
///    signature, its payload, its epoch the next one. The first that fails or is missing ends the chain.
/// 4. A `stop` is taken, and kept unless it stands below the floor, before the next message is asked for. A `key`
///    waits.
/// 5. The manifest, asked for only when a key signs: its size, its envelope, the signature by the last `key` waiting or
///    else by the device's key, its payload.
/// 6. Its epoch is that key's, and it is above the floor, or at it with the floor's fingerprint. Only then is it taken,
///    in one switch with the `key`s that waited; otherwise they are forgotten, and read again by the next refresh.
/// 7. The state is written first and then the floor, which is written only when it is above the one the call read. The
///    keeper holds what it took until both are written.
///
/// **A state that cannot be written still raises the floor.** The next launch then finds an old state below the floor
/// and offers no line, where it would bring back what a `stop` or a newer manifest withdrew. That lasts until a
/// refresh: the site's messages lead to that same floor, or above it, so it locks no device out.
///
/// **A lost floor** gives no line until a refresh takes a manifest, over a chain of root messages none of which was
/// refused. The guards are the same, with the newest state that verifies, or else the bundle, for a floor: the manifest
/// is that one or above it, and becomes the new floor. A `stop` is taken and kept, and ends nothing. No floor is
/// written before that, so that the next launch waits too.
public actor BankTrustKeeper {
    private let pins: BankPins
    private let fileLimit: Int
    private let baseline: any BankBaseline
    private let states: any BankStateStore
    private let floors: any BankFloorStore
    private let site: any BankSite
    private let cryptography: any BankCryptography

    /// The last call in line, which the next one waits for.
    private var last: Task<Void, Never>?
    /// The load step of each refresh running or waiting, by the order they came.
    private(set) var openings: [Int: Task<Void, Never>] = [:]
    private var refreshCount = 0
    /// What the keeper last verified.
    private var latest: BankTrustReport?
    /// What the keeper has taken, until both its state and its floor are written.
    private var held: BankTrust?
    /// The floor this process last read or wrote.
    private var known: BankFloor?

    /// `fileLimit` is the most bytes a file of the bank may have.
    public init(
        pins: BankPins, fileLimit: Int, baseline: any BankBaseline, states: any BankStateStore,
        floors: any BankFloorStore, site: any BankSite, cryptography: any BankCryptography
    ) {
        self.pins = pins
        self.fileLimit = fileLimit
        self.baseline = baseline
        self.states = states
        self.floors = floors
        self.site = site
        self.cryptography = cryptography
    }

    /// The state the device is in, without the site. Throws `BankTrustError` or a cancellation.
    public func load() async throws -> BankTrustReport {
        if !openings.isEmpty {
            // Looked up again after each wait: another refresh may have come meanwhile, and this call's own load step
            // would wait behind the whole of it.
            var awaited = 0
            while latest == nil, let next = openings.keys.filter({ $0 > awaited }).min(), let opening = openings[next] {
                await opening.value
                awaited = next
            }
            try Task.checkCancellation()
            // Nil when no refresh got past its load step: this call then does its own.
            if let latest { return latest }
        }
        let turn = loading()
        last = Task { _ = await turn.result }
        return try await withTaskCancellationHandler { try await turn.value } onCancel: { turn.cancel() }.report
    }

    /// The state once the site is read. What fails a guard changes nothing and is a fault. Throws `BankTrustError`, or
    /// a cancellation, which undoes no `stop` already taken.
    public func refresh() async throws -> BankTrustReport {
        let opening = loading()
        let turn = Task { try await refreshed(from: try await opening.value) }
        last = Task { _ = await turn.result }
        refreshCount += 1
        let number = refreshCount
        openings[number] = Task { _ = await opening.result }
        defer { openings[number] = nil }
        return try await withTaskCancellationHandler {
            try await turn.value
        } onCancel: {
            opening.cancel()
            turn.cancel()
        }
    }

    /// A load once every call before it has ended. Each waits only for the one before it, which keeps the order.
    private func loading() -> Task<Progress, any Error> {
        let before = last
        return Task {
            await before?.value
            try Task.checkCancellation()
            return try await loaded()
        }
    }

    // MARK: A call's work

    /// What one call has reached.
    private struct Progress {
        var trust: BankTrust
        /// The floor on the device, as this call read or wrote it.
        var kept: BankFloor?
        var faults: [BankTrustFault]

        var report: BankTrustReport { BankTrustReport(trust: trust, faults: faults) }
    }

    private func loaded() async throws -> Progress {
        let bundled = try await bundledManifest()
        let floor = try await storedFloor()
        let kept = floor.isDamaged ? known : floor.kept
        let isLost = floor.isDamaged && known == nil
        var faults: [BankTrustFault] = floor.isDamaged ? [.floorDamaged] : []
        var restored: BankTrust?
        let copies = try await copies(&faults)
        // With neither, nothing says how far the device had come. The state may read at a later call.
        guard !isLost || !faults.contains(.stateUnreadable) else { throw BankTrustError.floorUnreadable }
        for copy in copies {
            guard restored == nil else { break }
            guard case .state(let state) = copy else {
                // With the floor lost nothing else tells how far this newer copy had come, which a later call may read.
                guard !isLost || copy == .damaged else { throw BankTrustError.floorUnreadable }
                faults.append(.stateUnreadable)
                continue
            }
            // A state of an earlier generation is dropped (row 8).
            guard state.generation >= pins.generation else { continue }
            do throws(BankRefusal) {
                // Nothing in the copy proves the number, so it refuses the copy and not the bundle.
                guard state.generation == pins.generation else { throw .generation }
                let trust = try BankTrust(
                    restoring: state, pins: pins, bundled: bundled, kept: kept, floorIsLost: isLost,
                    fileLimit: fileLimit, cryptography: cryptography)
                guard trust.standsAtFloor else { throw .belowFloor }
                restored = trust
            } catch {
                faults.append(.stateRefused(error))
            }
        }
        var progress = Progress(
            trust: restored ?? BankTrust(pins: pins, bundled: bundled, kept: kept, floorIsLost: isLost),
            kept: floor.kept, faults: faults)
        if let held, !held.floor.isBelow(progress.trust.floor) {
            progress.trust = isLost ? held : held.withFloorRead()
        }
        // The release alone is no state to write: it could push out a copy that is only unreadable now.
        let stored = progress.trust.stored
        let isRelease = stored.rootMessages.isEmpty && stored.manifest == nil
        try await keep(&progress, stateIsKept: isRelease || stored == restored?.stored)
        latest = progress.report
        return progress
    }

    /// Goes on from the refresh's own load step.
    private func refreshed(from loaded: Progress) async throws -> BankTrustReport {
        var progress = loaded
        // The keys after the last stop, which wait for a manifest.
        var keys: [RootMessage] = []
        var bytes = progress.trust.chainBytes
        while true {
            let epoch = (keys.last?.epoch ?? progress.trust.epoch) + 1
            let answer: Data?
            do {
                answer = try await site.rootMessage(epoch: epoch, limit: BankLimits.rootMessage)
            } catch let cancellation as CancellationError {
                throw cancellation
            } catch {
                return finish(progress, .siteUnreachable)
            }
            guard let answer else { break }
            do throws(BankRefusal) {
                guard bytes + answer.count <= BankLimits.chain else { throw .chainTooLong }
                let message = try RootMessage(
                    verifying: answer, by: pins.recoveryKey, epoch: epoch, cryptography: cryptography)
                bytes += answer.count
                keys.append(message)
            } catch {
                progress.faults.append(.rootMessageRefused(epoch: epoch, error))
                break
            }
            if keys.last?.approved != nil {
                progress.trust = progress.trust.applying(keys)
                keys = []
                try await keep(&progress)
            }
        }
        // With the floor lost, a broken chain could hide a `stop` that the device had taken.
        let isChainRefused = progress.faults.contains { if case .rootMessageRefused = $0 { true } else { false } }
        guard !progress.trust.awaitsManifest || !isChainRefused else { return finish(progress) }
        // After a stop no key signs, so there is no manifest to ask for until the next `key`.
        let key: BankKey? = if case .key(let key) = keys.last?.action { key } else { progress.trust.signingKey }
        guard let key else { return finish(progress) }
        let answer: Data?
        do {
            answer = try await site.manifest(limit: BankLimits.manifest)
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            return finish(progress, .siteUnreachable)
        }
        guard let answer else { return finish(progress, .manifestMissing) }
        let updated: BankTrust
        do throws(BankRefusal) {
            let manifest = try BankManifest(
                verifying: answer, by: key, fileLimit: fileLimit, cryptography: cryptography)
            updated = try progress.trust.accepting(manifest, after: keys)
        } catch {
            return finish(progress, .manifestRefused(error))
        }
        if updated != progress.trust {
            // A lost floor may come back with the manifest that the disk already has.
            let isStateKept = updated.stored == progress.trust.stored && !progress.faults.contains(.stateNotSaved)
            progress.trust = updated
            try await keep(&progress, stateIsKept: isStateKept)
        }
        return finish(progress)
    }

    private func finish(_ progress: Progress, _ fault: BankTrustFault? = nil) -> BankTrustReport {
        let report = BankTrustReport(trust: progress.trust, faults: progress.faults + (fault.map { [$0] } ?? []))
        latest = report
        return report
    }

    // MARK: Writing

    /// Writes what the device lacks of the trust: the state, unless `stateIsKept`, and then the floor when it is above
    /// the one this call read, never otherwise. The keeper holds the trust from before the first write until both are
    /// done, so neither a failure nor a cancellation, nor a store that cannot be read next, makes this process go back.
    /// While the floor is lost only the state is written, and the keeper goes on holding the trust.
    private func keep(_ progress: inout Progress, stateIsKept: Bool = false) async throws {
        // What stands below the floor would be refused at the next load, and would push a good copy out.
        guard progress.trust.standsAtFloor else { return }
        let trust = progress.trust
        held = trust
        progress.faults.removeAll { $0 == .stateNotSaved || $0 == .floorNotSaved }
        let floorIsKept = trust.awaitsManifest || progress.kept.map { !$0.isBelow(trust.floor) } ?? false
        // Until a write succeeds it is a fault, whatever ends it.
        if !stateIsKept { progress.faults.append(.stateNotSaved) }
        if !floorIsKept { progress.faults.append(.floorNotSaved) }
        latest = progress.report
        if !stateIsKept, try await succeeds({ try await states.save(trust.stored) }) {
            progress.faults.removeAll { $0 == .stateNotSaved }
            latest = progress.report
        }
        let floor = KeptBankFloor(generation: pins.generation, floor: trust.floor)
        if !floorIsKept, try await succeeds({ try await floors.save(floor) }) {
            progress.kept = trust.floor
            known = trust.floor
            progress.faults.removeAll { $0 == .floorNotSaved }
            latest = progress.report
        }
        guard !trust.awaitsManifest else { return }
        if !progress.faults.contains(.stateNotSaved), !progress.faults.contains(.floorNotSaved) { held = nil }
    }

    private func succeeds(_ write: () async throws -> Void) async throws -> Bool {
        do {
            try await write()
            return true
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            return false
        }
    }

    // MARK: Reading

    private func bundledManifest() async throws -> BankManifest {
        let envelope: Data
        do {
            envelope = try await baseline.manifest()
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            throw BankTrustError.bundle(nil)
        }
        do throws(BankRefusal) {
            let manifest = try BankManifest(bundled: envelope, fileLimit: fileLimit, cryptography: cryptography)
            guard manifest.epoch == pins.epoch else { throw .epoch }
            return manifest
        } catch {
            throw BankTrustError.bundle(error)
        }
    }

    /// The floor of this generation, if any, and whether the device has one that does not read. That of an earlier
    /// generation is dropped (row 8).
    private func storedFloor() async throws -> (kept: BankFloor?, isDamaged: Bool) {
        let stored: StoredBankFloor?
        do {
            stored = try await floors.load()
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            throw BankTrustError.floorUnreadable
        }
        switch stored {
        case nil: return (nil, false)
        case .damaged: return (nil, true)
        case .kept(let kept):
            guard kept.generation <= pins.generation else { throw BankTrustError.laterGeneration }
            guard kept.generation == pins.generation else { return (nil, false) }
            known = kept.floor
            return (kept.floor, false)
        }
    }

    private func copies(_ faults: inout [BankTrustFault]) async throws -> [StoredBankCopy] {
        do {
            return try await states.load()
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            faults.append(.stateUnreadable)
            return []
        }
    }
}
