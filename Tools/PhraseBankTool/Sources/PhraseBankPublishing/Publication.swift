import Foundation
import PhraseBankUpdates
import TradeCVs

// MARK: - What a step writes

/// A file a step makes, by its path in the folder the step writes in.
public struct WrittenFile: Sendable, Equatable {
    public let path: String
    public let bytes: Data
    /// Whether it may take the place of another: only the approved list does.
    public let replaces: Bool

    init(_ path: String, _ bytes: Data, replaces: Bool = false) {
        self.path = path
        self.bytes = bytes
        self.replaces = replaces
    }
}

// MARK: - The build, for the content pull request

extension DataRepository {
    /// Builds every text, and lists each new file above the ones approved before (ADR 0048, section 8, step 1). The
    /// older revisions stay until `dropping` names them: a person decides when no app version needs one. A revision is
    /// final once merged or signed; until then dropping a file moves the later ones down, so that none is skipped.
    func build(
        dropping: Set<BankHash>, after merged: MergedBranch
    ) throws -> (approved: ApprovedBankFiles, files: [WrittenFile]) {
        let list = try approved(), texts = try texts(), history = try history(), known = try known(history, merged)
        try checkRevisions(of: list, after: known)
        if let hash = dropping.subtracting(list.files.map(\.hash)).min(by: { $0.hex < $1.hex }) {
            throw PublishingRefusal.notApproved(hash)
        }
        var highest = HighestRevisions(of: known), entries: [BankEntry] = []
        func add(_ entry: BankEntry) {
            highest.add([entry])
            entries.insert(entry, at: 0)
        }
        for entry in list.files.reversed() where !dropping.contains(entry.hash) {
            add(known.contains { $0.hash == entry.hash }
                ? entry : entry.with(revision: highest.next(entry.market, entry.part)))
        }
        for text in texts {
            guard !dropping.contains(text.hash) else { throw PublishingRefusal.droppedButBuilt(text.path) }
            let market = text.file.market.rawValue, part = text.file.part.rawValue
            let kept = entries.filter { $0.market == market && $0.part == part }
            guard kept.first?.hash != text.hash else { continue }
            guard !kept.contains(where: { $0.hash == text.hash }) else {
                throw PublishingRefusal.olderRevision(text.path)
            }
            // The merged and the signed ones count, dropped or not: a revision of theirs never names two files.
            let revision = known.first { $0.hash == text.hash }?.revision ?? highest.next(market, part)
            add(BankEntry(
                market: market, part: part, revision: revision, schema: PhraseBankFile.schema, hash: text.hash,
                bytes: text.bytes.count))
        }
        let paths = Set(texts.map(\.path))
        if let entry = entries.first(where: { !paths.contains(Self.text($0.market, $0.part)) }) {
            throw PublishingRefusal.noText(Self.text(entry.market, entry.part))
        }
        // Read back from its bytes: a list that its own reader refuses is never written.
        let approved = try naming(Self.approved) { () throws(BankRefusal) in
            try ApprovedBankFiles(try ApprovedBankFiles(entries).written())
        }
        try check(approved, after: history, merged)
        for text in texts where approved.newest(text.file.market.rawValue, text.file.part.rawValue)?.hash != text.hash {
            // It was signed under its own revision, and a newer one is still listed.
            throw PublishingRefusal.olderRevision(text.path)
        }
        let files = texts.map { WrittenFile(Self.file($0.hash), $0.bytes) }
        return (approved, files + [WrittenFile(Self.approved, approved.written(), replaces: true)])
    }
}

private extension BankEntry {
    func with(revision: Int) -> BankEntry {
        BankEntry(market: market, part: part, revision: revision, schema: schema, hash: hash, bytes: bytes)
    }
}

// MARK: - The rebuild and the envelope

/// What a merged commit publishes: the payload to sign and its signing file (section 8, step 2).
struct Rebuild {
    let content: BankManifestContent
    let signingFile: SigningFile
    let fingerprint: BankHash
}

extension DataRepository {
    /// Rebuilds the next manifest from the files of the commit `source`, which `tree` reads. Everything comes from that
    /// commit, the last signed manifest too, so the same commit gives the same bytes at every run.
    func rebuild(source: String) throws -> Rebuild {
        let history = try history(), files = try approvedFiles()
        guard history.chain.signingKey != nil else { throw PublishingRefusal.noSigningKey }
        let content = try naming(Self.approved) { () throws(BankRefusal) in
            let content = try BankManifestContent(
                epoch: history.chain.epoch, version: (history.last?.version ?? 0) + 1,
                previous: history.last?.fingerprint, source: source, files: files.map(\.entry))
            try content.checkEntries(after: history.signed)
            return content
        }
        let bytes = Dictionary(uniqueKeysWithValues: files.map { ($0.entry.hash, $0.bytes) })
        do throws(SigningFileRefusal) {
            let file = try SigningFile(of: content, after: history.last, cryptography: cryptography) { bytes[$0.hash] }
            try file.check(epoch: history.chain.epoch, after: history.last, signed: history.highest)
            return Rebuild(content: content, signingFile: file, fingerprint: file.message.fingerprint(by: cryptography))
        } catch {
            throw PublishingRefusal.signingFile(error)
        }
    }

    /// The envelope of a payload the phone signed (section 8, step 4), for the pull request of the signature. `self` is
    /// the clone as it is now, and `commit` gives the repository at the payload's source: the payload has to be its
    /// rebuild, and still the next one here.
    /// - Parameter signature: 64 raw bytes (r, s).
    func envelope(
        payload: Data, signature: Data, commit: (String) throws -> DataRepository
    ) throws -> (manifest: BankManifestContent, file: WrittenFile) {
        guard signature.count == 64 else { throw PublishingRefusal.notRawSignature }
        let name = "payload"
        guard let text = String(validating: payload, as: UTF8.self) else {
            throw PublishingRefusal.message(name, .syntax)
        }
        let content = try naming(name) { () throws(BankRefusal) in try BankManifestContent(payload: text) }
        let rebuilt = try commit(content.source).rebuild(source: content.source)
        guard rebuilt.content == content else { throw PublishingRefusal.notTheRebuild }
        let history = try history()
        guard let key = history.chain.signingKey else { throw PublishingRefusal.noSigningKey }
        let envelope = try naming(name) { () throws(BankRefusal) in
            try content.check(epoch: history.chain.epoch, after: history.last, signed: history.highest)
            try content.checkEntries(after: history.signed)
            return try rebuilt.signingFile.message.envelope(signature: signature, by: key, cryptography: cryptography)
        }
        return (content, WrittenFile(manifest(content.epoch, content.version), envelope))
    }

    /// The checks of a pull request: what the branch has signed and built, what has no place, the signed history, the
    /// list against its texts and its built files, and the last signed manifest against the rebuild of its source. It
    /// gives that manifest.
    func check(against merged: MergedBranch, commit: (String) throws -> DataRepository) throws -> BankManifest? {
        try checkHolds(merged)
        try checkPlaces(merged)
        let history = try history(), list = try approved()
        _ = try approvedFiles()
        try check(list, after: history, merged)
        guard let last = history.last else { return nil }
        let rebuilt = try commit(last.content.source).rebuild(source: last.content.source)
        guard rebuilt.fingerprint == last.fingerprint else { throw PublishingRefusal.notTheRebuild }
        return last
    }
}

// MARK: - The root messages

extension DataRepository {
    /// The payload of the next root message, which names a new signing key.
    func rootPayload(
        naming publicKey: Data, after merged: MergedBranch
    ) throws -> (content: RootMessageContent, key: BankKey) {
        let key = try naming("the public key") { () throws(BankRefusal) in
            try BankKey(publicKey: publicKey, cryptography: cryptography)
        }
        return (try rootPayload(.key(key), after: merged), key)
    }

    /// The payload of the next root message, a `stop` that leaves approved the files `keeping` names, all of the
    /// approved list when it is nil.
    func rootPayload(
        stoppingAllBut keeping: Set<BankHash>?, after merged: MergedBranch
    ) throws -> RootMessageContent {
        try rootPayload(.stop(approved: keeping ?? Set(try approved().files.map(\.hash))), after: merged)
    }

    private func rootPayload(
        _ action: RootMessageContent.Action, after merged: MergedBranch
    ) throws -> RootMessageContent {
        let chain = try history().chain
        let path = rootMessage(chain.epoch + 1)
        let content = try naming(path) { () throws(BankRefusal) in
            try RootMessageContent(epoch: chain.epoch + 1, action: action, cryptography: cryptography)
        }
        _ = try checked(content, after: chain, merged)
        return content
    }

    /// The envelope of a root payload that OpenSSL signed with the recovery key.
    func rootEnvelope(
        payload: Data, der: Data, after merged: MergedBranch
    ) throws -> (content: RootMessageContent, file: WrittenFile) {
        let name = "payload"
        guard let recoveryKey else { throw PublishingRefusal.noRecoveryKey }
        guard let text = String(validating: payload, as: UTF8.self) else {
            throw PublishingRefusal.message(name, .syntax)
        }
        let content = try naming(name) { () throws(BankRefusal) in
            try RootMessageContent(payload: text, cryptography: cryptography)
        }
        let unsigned = try checked(content, after: try history().chain, merged)
        let signature = try StrictDER.raw(der)
        let envelope = try naming(name) { () throws(BankRefusal) in
            try unsigned.envelope(signature: signature, by: recoveryKey, cryptography: cryptography)
        }
        return (content, WrittenFile(rootMessage(content.epoch), envelope))
    }

    /// The message to sign, once the chain may take it, the branch has none of its epoch, which a clone behind it would
    /// not show, and a `stop` names only files of the approved list.
    private func checked(
        _ content: RootMessageContent, after chain: RootChain, _ merged: MergedBranch
    ) throws -> UnsignedBankMessage {
        if case .stop(let approved) = content.action {
            let list = Set(try self.approved().files.map(\.hash))
            if let hash = approved.subtracting(list).min(by: { $0.hex < $1.hex }) {
                throw PublishingRefusal.notApproved(hash)
            }
        }
        let path = rootMessage(content.epoch)
        let unsigned = try naming(path) { () throws(BankRefusal) in
            try UnsignedBankMessage(content.payload, as: .rootMessage)
        }
        try chain.check(content, as: unsigned, at: path)
        guard try merged.tree.bytes(of: path, limit: 0) == nil else {
            throw PublishingRefusal.mergedAlready(path, branch: merged.name)
        }
        return unsigned
    }
}
