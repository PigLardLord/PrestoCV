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
    /// There may be a floor, and it cannot be read: going on without it could take the device back.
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
/// ends. Only a `load` made during a refresh does not wait: it answers with the state the keeper has already verified.
///
/// **The guards of a refresh, in order.** The first two are those of a load.
/// 1. The device: the bundled manifest reads strictly and is of the release's epoch; the floor reads, and is not of a
///    later generation. Otherwise the call throws. An earlier generation's floor and copies are dropped.
/// 2. The state: the newest copy of this generation of which every envelope verifies and which does not stand below the
///    floor, else the bundle under the same floor. A state an earlier call could not save comes before both.
/// 3. Each root message above the device's epoch: its size, the chain's 8 MiB, its envelope, the recovery key's
///    signature, its payload, its epoch the next one. The first that fails or is missing ends the chain.
/// 4. A `stop` is taken, and kept unless it stands below the floor, before the next message is asked for. A `key`
///    waits.
/// 5. The manifest, asked for only when a key signs: its size, its envelope, the signature by the last `key` waiting or
///    else by the device's key, its payload.
/// 6. Its epoch is that key's, and it is above the floor, or at it with the floor's fingerprint. Only then is it taken,
///    in one switch with the `key`s that waited; otherwise they are forgotten, and read again by the next refresh.
/// 7. The state is written first and then the floor, which is written only when it is above the one the call read.
///
/// **A state that cannot be written still raises the floor.** The next launch then finds an old state below the floor
/// and offers no line, where it would bring back what a `stop` or a newer manifest withdrew. That lasts until a
/// refresh: the site's messages lead to that same floor, or above it, so it locks no device out.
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
    /// The refreshes running or waiting.
    private(set) var refreshes = 0
    /// What the keeper last verified.
    private var latest: BankTrustReport?
    /// The newest state while the store does not have it.
    private var unsaved: BankTrust?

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
        if refreshes > 0, let latest { return latest }
        return try await inTurn { keeper in try await keeper.loaded().report }
    }

    /// The state once the site is read. What fails a guard changes nothing and is a fault. Throws `BankTrustError`, or
    /// a cancellation, which undoes no `stop` already taken.
    public func refresh() async throws -> BankTrustReport {
        refreshes += 1
        defer { refreshes -= 1 }
        return try await inTurn { keeper in try await keeper.refreshed() }
    }

    /// Runs `work` once every call before it has ended. Each waits only for the one before it, which keeps the order.
    private func inTurn(
        _ work: @escaping @Sendable (isolated BankTrustKeeper) async throws -> BankTrustReport
    ) async throws -> BankTrustReport {
        let before = last
        let turn = Task {
            await before?.value
            try Task.checkCancellation()
            return try await work(self)
        }
        last = Task { _ = await turn.result }
        return try await withTaskCancellationHandler { try await turn.value } onCancel: { turn.cancel() }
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
        let kept = try await keptFloor()
        var faults: [BankTrustFault] = []
        var restored: BankTrust?
        for copy in try await copies(&faults) {
            guard restored == nil else { break }
            guard case .state(let state) = copy else {
                faults.append(.stateUnreadable)
                continue
            }
            // A state of an earlier generation is dropped (row 8).
            guard state.generation >= pins.generation else { continue }
            do throws(BankRefusal) {
                // Nothing in the copy proves the number, so it refuses the copy and not the bundle.
                guard state.generation == pins.generation else { throw .generation }
                let trust = try BankTrust(
                    restoring: state, pins: pins, bundled: bundled, kept: kept, fileLimit: fileLimit,
                    cryptography: cryptography)
                guard trust.list != nil else { throw .belowFloor }
                restored = trust
            } catch {
                faults.append(.stateRefused(error))
            }
        }
        var progress = Progress(
            trust: restored ?? BankTrust(pins: pins, bundled: bundled, kept: kept), kept: kept, faults: faults)
        if let unsaved, !unsaved.floor.isBelow(progress.trust.floor) {
            progress.trust = unsaved
            try await keep(&progress)
        } else {
            unsaved = nil
            try await raiseFloor(&progress)
        }
        latest = progress.report
        return progress
    }

    private func refreshed() async throws -> BankTrustReport {
        var progress = try await loaded()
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
        if updated.stored != progress.trust.stored {
            progress.trust = updated
            try await keep(&progress)
        }
        return finish(progress)
    }

    private func finish(_ progress: Progress, _ fault: BankTrustFault? = nil) -> BankTrustReport {
        let report = BankTrustReport(trust: progress.trust, faults: progress.faults + (fault.map { [$0] } ?? []))
        latest = report
        return report
    }

    // MARK: Writing

    /// Writes the state and then the floor. The keeper holds the state from before the write until one succeeds, so
    /// neither a failure nor a cancellation makes this process forget a `stop`.
    private func keep(_ progress: inout Progress) async throws {
        // What stands below the floor would be refused at the next load, and would push a good copy out.
        guard progress.trust.list != nil else { return }
        unsaved = progress.trust
        progress.faults.removeAll { $0 == .stateNotSaved }
        // Until the write succeeds the state is not saved, whatever ends it.
        latest = BankTrustReport(trust: progress.trust, faults: progress.faults + [.stateNotSaved])
        do {
            try await states.save(progress.trust.stored)
            unsaved = nil
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            progress.faults.append(.stateNotSaved)
        }
        try await raiseFloor(&progress)
    }

    /// Writes the floor when it is above the one this call read, never otherwise.
    private func raiseFloor(_ progress: inout Progress) async throws {
        let floor = progress.trust.floor
        guard progress.kept.map({ $0.isBelow(floor) }) ?? true else { return }
        progress.faults.removeAll { $0 == .floorNotSaved }
        do {
            try await floors.save(KeptBankFloor(generation: pins.generation, floor: floor))
            progress.kept = floor
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            progress.faults.append(.floorNotSaved)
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

    /// The floor of this generation. That of an earlier one is dropped (row 8).
    private func keptFloor() async throws -> BankFloor? {
        let kept: KeptBankFloor?
        do {
            kept = try await floors.load()
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            throw BankTrustError.floorUnreadable
        }
        guard let kept else { return nil }
        guard kept.generation <= pins.generation else { throw BankTrustError.laterGeneration }
        return kept.generation == pins.generation ? kept.floor : nil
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
