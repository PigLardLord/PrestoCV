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
    /// The new state holds only until the app ends: a check with this fault is not a successful one, or a `stop` could
    /// be forgotten until the next.
    case stateNotSaved
    /// The next load raises the floor from the state.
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
    /// The device was at a later generation of the recovery key than this version knows.
    case laterGeneration
}

// MARK: - Loading and checking

/// Loads the trust state and brings it up to the site's (ADR 0048, section 3). The caller runs one call at a time, and
/// after a cancelled one loads the state again.
public struct BankTrustKeeper: Sendable {
    private let pins: BankPins
    private let fileLimit: Int
    private let baseline: any BankBaseline
    private let states: any BankStateStore
    private let floors: any BankFloorStore
    private let site: any BankSite
    private let cryptography: any BankCryptography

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

    /// The state the device is in: the newest copy that verifies and stands at the floor or above it, else the
    /// bundle's, which offers nothing while it is below the floor (rows 1, 7 and 8). Throws `BankTrustError` or a
    /// cancellation.
    @concurrent
    public func load() async throws -> BankTrustReport {
        let bundled = try await bundledManifest()
        let kept = try await keptFloor()
        var faults: [BankTrustFault] = []
        var restored: BankTrust?
        for copy in try await copies(&faults) {
            guard case .state(let state) = copy else {
                faults.append(.stateUnreadable)
                continue
            }
            guard state.generation <= pins.generation else { throw BankTrustError.laterGeneration }
            // A state of an earlier generation is dropped (row 8).
            guard restored == nil, state.generation == pins.generation else { continue }
            do throws(BankRefusal) {
                let trust = try BankTrust(
                    restoring: state, pins: pins, bundled: bundled, kept: kept, fileLimit: fileLimit,
                    cryptography: cryptography)
                guard trust.list != nil else { throw .belowFloor }
                restored = trust
            } catch {
                faults.append(.stateRefused(error))
            }
        }
        let trust = restored ?? BankTrust(pins: pins, bundled: bundled, kept: kept)
        if trust.floor != kept { try await keepFloor(of: trust, &faults) }
        return BankTrustReport(trust: trust, faults: faults)
    }

    /// Reads the site's root messages above the device's epoch and then its manifest (rows 2, 3, 4 and 6). What fails a
    /// check changes nothing. Throws only a cancellation; a `stop` read before it was already kept.
    @concurrent
    public func check(_ current: BankTrust) async throws -> BankTrustReport {
        var trust = current
        var faults: [BankTrustFault] = []
        // The keys after the last stop, which wait for a manifest.
        var keys: [RootMessage] = []
        var bytes = trust.chainBytes
        while true {
            let epoch = (keys.last?.epoch ?? trust.epoch) + 1
            let answer: Data?
            do {
                answer = try await site.rootMessage(epoch: epoch, limit: BankLimits.rootMessage)
            } catch let cancellation as CancellationError {
                throw cancellation
            } catch {
                return BankTrustReport(trust: trust, faults: faults + [.siteUnreachable])
            }
            guard let answer else { break }
            do throws(BankRefusal) {
                guard bytes + answer.count <= BankLimits.chain else { throw .chainTooLong }
                let message = try RootMessage(
                    verifying: answer, by: pins.recoveryKey, epoch: epoch, cryptography: cryptography)
                bytes += answer.count
                keys.append(message)
            } catch {
                faults.append(.rootMessageRefused(epoch: epoch, error))
                break
            }
            if keys.last?.approved != nil {
                trust = trust.applying(keys)
                keys = []
                try await keep(trust, &faults)
            }
        }
        // After a stop no key signs, so there is no manifest to ask for until the next `key`.
        let key: BankKey? = if case .key(let key) = keys.last?.action { key } else { trust.signingKey }
        guard let key else { return BankTrustReport(trust: trust, faults: faults) }
        let answer: Data?
        do {
            answer = try await site.manifest(limit: BankLimits.manifest)
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            return BankTrustReport(trust: trust, faults: faults + [.siteUnreachable])
        }
        guard let answer else { return BankTrustReport(trust: trust, faults: faults + [.manifestMissing]) }
        let updated: BankTrust
        do throws(BankRefusal) {
            let manifest = try BankManifest(
                verifying: answer, by: key, fileLimit: fileLimit, cryptography: cryptography)
            updated = try trust.accepting(manifest, after: keys)
        } catch {
            return BankTrustReport(trust: trust, faults: faults + [.manifestRefused(error)])
        }
        if updated.stored != trust.stored { try await keep(updated, &faults) }
        return BankTrustReport(trust: updated, faults: faults)
    }

    // MARK: The ports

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

    /// Writes the state and then the floor. A floor above a state that was not written would take the lines away at the
    /// next load, so it is written only after it.
    private func keep(_ trust: BankTrust, _ faults: inout [BankTrustFault]) async throws {
        do {
            try await states.save(trust.stored)
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            faults.append(.stateNotSaved)
            return
        }
        try await keepFloor(of: trust, &faults)
    }

    private func keepFloor(of trust: BankTrust, _ faults: inout [BankTrustFault]) async throws {
        do {
            try await floors.save(KeptBankFloor(generation: pins.generation, floor: trust.floor))
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            faults.append(.floorNotSaved)
        }
    }
}
