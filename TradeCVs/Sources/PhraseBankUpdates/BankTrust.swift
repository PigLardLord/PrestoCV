import Foundation

// MARK: - The current list

/// The files a device may use, and nothing else (ADR 0048, section 3): newest first within a market and part.
public struct BankList: Sendable, Equatable {
    public let entries: [BankEntry]
}

// MARK: - The trust state

/// What a device trusts: the root messages above its release's epoch, the manifest it accepted, and its floor. All else
/// is derived from them. It changes only through `applying(_:)` and `accepting(_:after:)`, and never goes back.
public struct BankTrust: Sendable, Equatable {
    let pins: BankPins
    let bundled: BankManifest
    /// Each one epoch above the one before, the first above the release's.
    let messages: [RootMessage]
    /// Of the device's epoch whenever it is there.
    let accepted: BankManifest?
    /// The highest place the device accepted, never below the bundle's.
    public let floor: BankFloor
    /// Whether the newest that the device has stands at its floor.
    let standsAtFloor: Bool
    /// Whether the floor the device kept is lost, so that `floor` may be below it: only a manifest that the site gives
    /// ends that (row 7).
    let awaitsManifest: Bool
    /// The current list; nil while the device knows its floor and has nothing that stands at it, or has lost its floor.
    /// It then offers no line until the site is read again (row 7).
    public let list: BankList?

    /// The state a device starts from with its release alone (row 1), over the floor it kept, if any.
    init(pins: BankPins, bundled: BankManifest, kept: BankFloor?, floorIsLost: Bool) {
        self.init(
            pins: pins, bundled: bundled, messages: [], accepted: nil, kept: kept, awaitsManifest: floorIsLost)
    }

    private init(
        pins: BankPins, bundled: BankManifest, messages: [RootMessage], accepted: BankManifest?, kept: BankFloor?,
        awaitsManifest: Bool
    ) {
        self.pins = pins
        self.bundled = bundled
        self.messages = messages
        self.accepted = accepted
        // The newest of the three a list can come from. Messages are above the release's epoch, which is the bundle's,
        // and an accepted manifest is above the bundle and of the last message's epoch: this order is that of age.
        let newest: (place: BankFloor, entries: [BankEntry])
        if let accepted {
            newest = (BankFloor(of: accepted), accepted.files)
        } else if let stop = messages.last(where: { $0.approved != nil }), let approved = stop.approved {
            newest = (BankFloor(ofStop: stop), bundled.files.filter { approved.contains($0.hash) })
        } else {
            newest = (BankFloor(of: bundled), bundled.files)
        }
        let floor = if let kept, !kept.isBelow(newest.place) { kept } else { newest.place }
        self.floor = floor
        standsAtFloor = newest.place == floor
        self.awaitsManifest = awaitsManifest
        list = standsAtFloor && !awaitsManifest ? BankList(entries: newest.entries) : nil
    }

    // MARK: What the device is at

    public var epoch: Int { messages.last?.epoch ?? pins.epoch }

    /// The key that signs the manifests of the device's epoch; nil after a `stop`.
    var signingKey: BankKey? {
        switch messages.last?.action {
        case .key(let key): key
        case .stop: nil
        case nil: pins.signingKey
        }
    }

    /// The size of the root messages the device keeps.
    var chainBytes: Int { messages.reduce(0) { $0 + $1.envelope.count } }

    // MARK: Events

    /// Takes a `stop` at once, with the messages before it (rows 4 and 6): nothing downloaded is used any more.
    func applying(_ messages: [RootMessage]) -> BankTrust {
        BankTrust(
            pins: pins, bundled: bundled, messages: self.messages + messages, accepted: nil, kept: floor,
            awaitsManifest: awaitsManifest)
    }

    /// Takes a verified manifest (row 2), in one switch with the `key`s that lead to its epoch, if any (rows 3 and 6).
    /// It takes the place of a floor that was lost (row 7).
    func accepting(_ manifest: BankManifest, after keys: [RootMessage]) throws(BankRefusal) -> BankTrust {
        guard manifest.epoch == keys.last?.epoch ?? epoch else { throw .epoch }
        guard floor.admits(BankFloor(of: manifest)) else { throw .belowFloor }
        return BankTrust(
            pins: pins, bundled: bundled, messages: messages + keys, accepted: manifest, kept: floor,
            awaitsManifest: false)
    }

    /// The same once the device's floor reads again, which the caller compares it with.
    func withFloorRead() -> BankTrust {
        BankTrust(
            pins: pins, bundled: bundled, messages: messages, accepted: accepted, kept: floor, awaitsManifest: false)
    }

    // MARK: Keeping and restoring

    /// What the device keeps of it.
    var stored: StoredBankState {
        StoredBankState(
            generation: pins.generation, rootMessages: messages.map(\.envelope), manifest: accepted?.envelope)
    }

    /// The state a device kept, with every envelope verified again. The release may have moved on since: its epoch
    /// replaces the messages up to it, and its bundle a manifest below it.
    init(
        restoring stored: StoredBankState, pins: BankPins, bundled: BankManifest, kept: BankFloor?,
        floorIsLost: Bool, fileLimit: Int, cryptography: some BankCryptography
    ) throws(BankRefusal) {
        var bytes = 0
        var messages: [RootMessage] = []
        for envelope in stored.rootMessages {
            bytes += envelope.count
            guard bytes <= BankLimits.chain else { throw .chainTooLong }
            let message = try RootMessage(verifying: envelope, by: pins.recoveryKey, cryptography: cryptography)
            guard messages.last.map({ $0.epoch + 1 == message.epoch }) ?? true else { throw .epoch }
            messages.append(message)
        }
        messages.removeAll { $0.epoch <= pins.epoch }
        guard messages.first.map({ $0.epoch == pins.epoch + 1 }) ?? true else { throw .epoch }

        let release = BankTrust(
            pins: pins, bundled: bundled, messages: messages, accepted: nil, kept: nil, awaitsManifest: floorIsLost)
        var accepted: BankManifest?
        if let envelope = stored.manifest {
            guard let key = release.signingKey else { throw .incomplete }
            do throws(BankRefusal) {
                let manifest = try BankManifest(
                    verifying: envelope, by: key, fileLimit: fileLimit, cryptography: cryptography)
                guard manifest.epoch == release.epoch else { throw .epoch }
                let place = BankFloor(of: manifest), base = BankFloor(of: bundled)
                guard place.isBelow(base) || base.admits(place) else { throw .belowFloor }
                accepted = place.isBelow(base) ? nil : manifest
            } catch {
                // With no message above the release, the manifest may be of the key before the release's, whose epoch
                // the bundle ends: it is left, and the floor says whether the bundle may take its place.
                guard error == .signature, messages.isEmpty else { throw error }
            }
        } else if case .key = messages.last?.action {
            throw .incomplete
        }
        self.init(
            pins: pins, bundled: bundled, messages: messages, accepted: accepted, kept: kept,
            awaitsManifest: floorIsLost)
    }
}
