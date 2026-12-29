import Foundation
import PhraseBankUpdates
import TradeCVs

// MARK: - The desk

/// Every step of the app that signs the phrase bank (ADR 0048, sections 3 and 8). It does one at a time, and reads what
/// the phone keeps at the start of each, so no step works on something remembered.
///
/// **The order of a signature.** The Enclave signs; the desk verifies the signature and writes the new files and the
/// manifest beside the old set; then one write of the keychain item makes them the last signed set; the desk reads it
/// all back; and only then does the signature leave. So, when the app stops:
///
/// - before the write of the item, the old set is still the last one, and the signature was seen by nobody and is lost
///   with the app: the same version is signed again, whatever its content now;
/// - after it, the version is signed and its signature is in the set, to be sent from there (`SignedSet.signature`).
///
/// The other order could let a signature out and forget it, and the key would then sign two manifests of one version.
public actor SigningDesk {
    /// Nil in a build made before there is a recovery key.
    public nonisolated let recovery: RecoveryPin?
    private let cryptography: any BankCryptography
    private let custody: any KeyCustody
    private let item: any KeyRecordItem
    private let files: any SignedFiles
    private let draw: any SampleDraw
    private var isBusy = false

    public init(
        recovery: RecoveryPin?, cryptography: any BankCryptography, custody: any KeyCustody, item: any KeyRecordItem,
        files: any SignedFiles, draw: any SampleDraw
    ) {
        self.recovery = recovery
        self.cryptography = cryptography
        self.custody = custody
        self.item = item
        self.files = files
        self.draw = draw
    }

    // MARK: The key

    /// How the key stands. It also clears what a step that was cut short left on the disk.
    public func standing() async throws(DeskRefusal) -> KeyStanding {
        try begin()
        defer { isBusy = false }
        let standing = try await kept().standing
        await tidy(after: standing)
        return standing
    }

    /// Makes a key, which ends the one that is there: the phone holds one at a time.
    /// - Parameter shown: the fingerprint of the key that the owner was told would end; nil when there was none.
    public func makeKey(replacing shown: BankHash?) async throws(DeskRefusal) -> KeyStanding {
        try begin()
        defer { isBusy = false }
        guard try await kept().standing.key?.fingerprint == shown else { throw .otherKeyHere }
        let made: MadeKey, key: BankKey
        do {
            made = try await custody.makeKey()
            key = try BankKey(publicKey: made.publicKey, cryptography: cryptography)
        } catch {
            throw Self.custodyRefusal(error)
        }
        let standing = try await keep(KeyRecord(made))
        guard standing == .waiting(key) else { throw .notKept }
        await tidy(after: standing)
        return standing
    }

    /// Imports a root message: the `key` that names the phone's key, or a later one that ends it, a `stop` or the `key`
    /// of another (section 3, rows 1, 3 and 4). One that ends keys while this one waits is refused, and its epoch is
    /// kept: a message at or below it names the key no more.
    public func importRootMessage(_ envelope: Data) async throws(DeskRefusal) -> KeyStanding {
        try begin()
        defer { isBusy = false }
        guard let recovery else { throw .noRecoveryKey }
        let message: RootMessage
        do throws(BankRefusal) {
            message = try RootMessage(verifying: envelope, by: recovery.key, cryptography: cryptography)
        } catch {
            throw .rootMessage(error)
        }
        let (kept, standing) = try await kept()
        guard var record = kept, let key = standing.key else { throw .notReady }
        switch standing {
        case .waiting:
            let place = KeyRecord.RootPlace(
                generation: recovery.generation, recoveryKey: recovery.key.fingerprint.hex, epoch: message.epoch)
            let seen = record.seen.flatMap { $0.isOf(recovery) ? $0.epoch : nil } ?? 0
            guard message.action == .key(key) else {
                if message.epoch > seen {
                    record.seen = place
                    _ = try await keep(record)
                }
                if case .key(let named) = message.action { throw .namesAnotherKey(named.fingerprint) }
                throw .notReady
            }
            guard message.epoch > seen else { throw .olderRootMessage }
            record.seen = nil
            record.naming = place
        case .ready, .blocked(_, .signedSetLost):
            guard let epoch = record.naming?.epoch else { throw .notReady }
            if message.action == .key(key) {
                guard message.epoch == epoch else { throw .namedTwice }
                return standing
            }
            guard message.epoch > epoch else { throw .olderRootMessage }
            record.endedAt = message.epoch
        case .none, .damaged, .blocked:
            throw .notReady
        }
        return try await keep(record)
    }

    // MARK: A publication

    /// Reads a signing file and says what it changes, once it passed every check of `check(_:of:after:)`.
    public func review(_ signingFile: Data) async throws(DeskRefusal) -> Publication {
        try begin()
        defer { isBusy = false }
        guard case .ready(_, let epoch, let last) = try await kept().standing else { throw .notReady }
        let file: SigningFile
        do throws(SigningFileRefusal) {
            file = try SigningFile(signingFile, cryptography: cryptography)
        } catch {
            throw .signingFile(error)
        }
        try Self.check(file, of: epoch, after: last)
        return Publication(file, after: last, draw: draw, cryptography: cryptography)
    }

    /// Signs a publication that the owner reviewed, after one face check, and keeps it as the last signed set.
    /// - Parameter reason: what the face check says it is for.
    public func sign(_ publication: Publication, reason: String) async throws(DeskRefusal) -> SignedSet {
        try begin()
        defer { isBusy = false }
        let (kept, standing) = try await kept()
        guard var record = kept, case .ready(let key, let epoch, let last) = standing else { throw .notReady }
        // The key or its last set may have changed since the review.
        try Self.check(publication.file, of: epoch, after: last)
        let message = publication.file.message, manifest: BankManifest
        do {
            let signature = try await custody.signature(
                of: message.signedBytes, by: record.privateKey, reason: reason)
            let envelope = try message.envelope(signature: signature, by: key, cryptography: cryptography)
            manifest = try BankManifest(
                verifying: envelope, by: key, fileLimit: BankLimits.file, cryptography: cryptography)
        } catch {
            throw Self.custodyRefusal(error)
        }
        do {
            for file in publication.file.files { try await files.write(file.bytes, as: file.entry.hash) }
            try await files.write(manifest.envelope, as: manifest.fingerprint)
        } catch {
            throw .notKept
        }
        var revisions = last?.revisions ?? HighestRevisions()
        revisions.add(manifest.files)
        record.signed = KeyRecord.Signed(
            version: manifest.version, fingerprint: manifest.fingerprint.hex, revisions: revisions)
        let after = try await keep(record)
        guard case .ready(_, _, let set?) = after else { throw .notKept }
        await tidy(after: after)
        return set
    }

    /// Whether the key of `epoch` may sign this after `last`: rows 1 and 2 of section 3's table, no hash whose revision
    /// changed, no file under a revision the key signed before, and every listed file in the signing file or in the
    /// last signed set, never in both.
    private static func check(_ file: SigningFile, of epoch: Int, after last: SignedSet?) throws(DeskRefusal) {
        do throws(SigningFileRefusal) {
            try file.check(epoch: epoch, after: last?.manifest, signed: last?.revisions ?? HighestRevisions())
        } catch {
            throw .signingFile(error)
        }
        if let known = file.files.first(where: { last?.files[$0.entry.hash] != nil }) {
            throw .signedAlready(known.entry.hash)
        }
    }

    // MARK: What the phone keeps

    private func begin() throws(DeskRefusal) {
        guard !isBusy else { throw .busy }
        isBusy = true
    }

    /// Writes the record, and gives how the key stands by what is there afterwards.
    private func keep(_ record: KeyRecord) async throws(DeskRefusal) -> KeyStanding {
        do {
            try await item.save(try record.bytes())
        } catch {
            throw .notKept
        }
        let (kept, standing) = try await kept()
        guard kept == record else { throw .notKept }
        return standing
    }

    private func kept() async throws(DeskRefusal) -> (record: KeyRecord?, standing: KeyStanding) {
        let bytes: Data?
        do {
            bytes = try await item.load()
        } catch {
            throw .storeNotReadable
        }
        guard let bytes else { return (nil, .none) }
        let record: KeyRecord
        switch KeyRecord.read(bytes) {
        case .record(let read): record = read
        case .damaged: return (nil, .damaged)
        case .newer: throw .storeNotReadable
        }
        let key: BankKey
        do throws(BankRefusal) {
            key = try BankKey(publicKey: record.publicKey, cryptography: cryptography)
        } catch {
            return (nil, .damaged)
        }
        guard let naming = record.naming else { return (record, .waiting(key)) }
        guard let recovery else { return (record, .blocked(key, .noRecoveryKey)) }
        guard naming.isOf(recovery) else { return (record, .blocked(key, .otherRecoveryKey)) }
        if let epoch = record.endedAt { return (record, .blocked(key, .ended(epoch: epoch))) }
        guard let signed = record.signed else { return (record, .ready(key, epoch: naming.epoch, last: nil)) }
        guard let set = try await signedSet(signed, epoch: naming.epoch, by: key) else {
            return (record, .blocked(key, .signedSetLost))
        }
        return (record, .ready(key, epoch: naming.epoch, last: set))
    }

    /// The set that the record leads to, with the signature and every byte checked again; nil when it is not whole.
    private func signedSet(
        _ signed: KeyRecord.Signed, epoch: Int, by key: BankKey
    ) async throws(DeskRefusal) -> SignedSet? {
        guard let name = BankHash(signed.fingerprint),
              let envelope = try await bytes(of: name, limit: BankLimits.manifest)
        else { return nil }
        let manifest: BankManifest, signature: Data
        do {
            manifest = try BankManifest(
                verifying: envelope, by: key, fileLimit: BankLimits.file, cryptography: cryptography)
            signature = try JSONDecoder().decode(Signature.self, from: envelope).signature
        } catch {
            return nil
        }
        guard manifest.fingerprint == name, manifest.version == signed.version, manifest.epoch == epoch,
              manifest.files.allSatisfy(signed.revisions.reaches)
        else { return nil }
        var contents: [BankHash: PhraseBankFile] = [:]
        for entry in manifest.files {
            guard let bytes = try await bytes(of: entry.hash, limit: entry.bytes) else { return nil }
            do throws(BankFileRefusal) {
                contents[entry.hash] = try entry.file(from: bytes, cryptography: cryptography)
            } catch {
                return nil
            }
        }
        return SignedSet(
            manifest: manifest, signature: signature, files: contents, revisions: signed.revisions)
    }

    /// The signature of an envelope that has been verified.
    private struct Signature: Decodable {
        let signature: Data
    }

    private func bytes(of name: BankHash, limit: Int) async throws(DeskRefusal) -> Data? {
        do {
            return try await files.bytes(of: name, limit: limit)
        } catch {
            throw .storeNotReadable
        }
    }

    /// Removes the files that the last signed set does not name. One that stays does no harm: nothing leads to it, and
    /// the next step tries again. Of a set that is not whole, all is left as it is.
    private func tidy(after standing: KeyStanding) async {
        let names: Set<BankHash>
        switch standing {
        case .none, .waiting, .ready(_, _, nil): names = []
        case .ready(_, _, let set?): names = Set([set.manifest.fingerprint] + set.files.keys)
        case .damaged, .blocked: return
        }
        do {
            try await files.removeAll(but: names)
        } catch {
            return
        }
    }

    private static func custodyRefusal(_ error: any Error) -> DeskRefusal {
        switch error {
        case let failure as KeyCustodyFailure: .custody(failure)
        case is CancellationError: .custody(.cancelled)
        default: .custody(.notUsable)
        }
    }
}
