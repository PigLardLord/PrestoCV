import Foundation
import PhraseBankUpdates
import TradeCVs

// MARK: - The data repository

/// The data repository as a publication reads it (ADR 0048, section 8), from a clone's folder or from a commit:
///
/// - `bank/<market>.<part>.json`, the lines as text a person reads and compares;
/// - `publication/approved.json`, the approved list;
/// - `publication/files/<sha256>.json`, the built files, those no longer listed too;
/// - `publication/r<generation>/root/<epoch>.json`, the signed root messages;
/// - `publication/r<generation>/manifests/<epoch>.<version>.json`, the signed manifests.
///
/// Nothing in it is trusted before it is checked, and no check changes it.
struct DataRepository {
    let tree: any BankTree
    let generation: Int
    /// The pinned key. Nil only before the first root message.
    let recoveryKey: BankKey?
    let cryptography: any BankCryptography

    static let texts = "bank"
    static let approved = "publication/approved.json"
    private static let files = "publication/files"
    static func file(_ hash: BankHash) -> String { "\(files)/\(hash.hex).json" }
    private var rootFolder: String { "publication/r\(generation)/root" }
    private var manifestFolder: String { "publication/r\(generation)/manifests" }
    func rootMessage(_ epoch: Int) -> String { "\(rootFolder)/\(epoch).json" }
    func manifest(_ epoch: Int, _ version: Int) -> String { "\(manifestFolder)/\(epoch).\(version).json" }

    /// A text has the file's words and the space that makes it readable.
    private static let textLimit = 8 * BankLimits.file

    // MARK: The texts and the list

    /// A text of the bank with the file it builds.
    struct Text {
        let path: String
        let file: PhraseBankFile
        let bytes: Data
        let hash: BankHash
    }

    static func text(_ market: String, _ part: String) -> String { "\(texts)/\(market).\(part).json" }

    /// Every text, by its path.
    func texts() throws -> [Text] {
        try tree.paths(under: Self.texts).map { path in
            guard let json = try tree.bytes(of: path, limit: Self.textLimit) else {
                throw PublishingRefusal.missing(path)
            }
            guard json.count <= Self.textLimit else { throw PublishingRefusal.message(path, .tooLarge) }
            let file: PhraseBankFile
            do throws(FormError) {
                file = try PhraseBankFile.decoded(from: json)
            } catch {
                throw PublishingRefusal.text(path, error)
            }
            guard path == Self.text(file.market.rawValue, file.part.rawValue) else {
                throw PublishingRefusal.unexpected(path)
            }
            let bytes = file.written()
            // A field that the reader has and the writer lost would be lost to every device, and nobody would see it.
            guard try PhraseBankFile.decoded(from: bytes) == file else { throw PublishingRefusal.otherForm(path) }
            guard bytes.count <= BankLimits.file else { throw PublishingRefusal.message(path, .tooLarge) }
            return Text(path: path, file: file, bytes: bytes, hash: BankHash(of: bytes, by: cryptography))
        }
    }

    /// The approved list; empty before the first one is written.
    func approved() throws -> ApprovedBankFiles {
        guard let json = try tree.bytes(of: Self.approved, limit: BankLimits.manifest) else {
            return try naming(Self.approved) { () throws(BankRefusal) in try ApprovedBankFiles([]) }
        }
        return try naming(Self.approved) { () throws(BankRefusal) in try ApprovedBankFiles(json) }
    }

    /// The built file of an entry, checked as a device checks it, and in the form the tool writes.
    func built(_ entry: BankEntry) throws -> (bytes: Data, file: PhraseBankFile) {
        let path = Self.file(entry.hash)
        guard let bytes = try tree.bytes(of: path, limit: entry.bytes) else { throw PublishingRefusal.missing(path) }
        let file: PhraseBankFile
        do throws(BankFileRefusal) {
            file = try entry.file(from: bytes, cryptography: cryptography)
        } catch {
            throw PublishingRefusal.file(path, error)
        }
        guard file.written() == bytes else { throw PublishingRefusal.otherForm(path) }
        return (bytes, file)
    }

    /// The approved files, once each is there and the newest of every market and part is what its text builds.
    func approvedFiles() throws -> [(entry: BankEntry, bytes: Data, file: PhraseBankFile)] {
        let list = try approved(), texts = try texts()
        for text in texts {
            guard list.newest(text.file.market.rawValue, text.file.part.rawValue)?.hash == text.hash else {
                throw PublishingRefusal.notWhatTheTextBuilds(text.path)
            }
        }
        return try list.files.map { entry in
            let path = Self.text(entry.market, entry.part)
            guard texts.contains(where: { $0.path == path }) else { throw PublishingRefusal.noText(path) }
            let (bytes, file) = try built(entry)
            return (entry, bytes, file)
        }
    }

    // MARK: What is signed

    /// The signed messages of the generation.
    struct History {
        var chain = RootChain()
        /// Of every epoch, the oldest first.
        var manifests: [BankManifest] = []

        /// The last manifest of the key that signs now.
        var last: BankManifest? { manifests.last { $0.epoch == chain.epoch } }
        /// Every entry ever signed.
        var signed: [BankEntry] { manifests.flatMap(\.files) }
    }

    /// Reads the whole history: every message verifies and follows the one before, and no file is there that is not
    /// one of them.
    func history() throws -> History {
        var rest = Set(try tree.paths(under: "publication/r\(generation)"))
        guard !rest.isEmpty else { return History() }
        guard let recoveryKey else { throw PublishingRefusal.noRecoveryKey }
        var history = History()
        history.chain = try RootChain(recoveryKey: recoveryKey, cryptography: cryptography, path: rootMessage) {
            rest.remove(rootMessage($0))
            return try tree.bytes(of: rootMessage($0), limit: BankLimits.rootMessage)
        }
        for epoch in 1...max(1, history.chain.epoch) {
            guard let key = history.chain.key(of: epoch) else { continue }
            var last: BankManifest?
            while true {
                let path = manifest(epoch, (last?.version ?? 0) + 1)
                guard let envelope = try tree.bytes(of: path, limit: BankLimits.manifest) else { break }
                rest.remove(path)
                let signed = history.signed
                let read = try naming(path) { () throws(BankRefusal) in
                    let read = try BankManifest(
                        verifying: envelope, by: key, fileLimit: BankLimits.file, cryptography: cryptography)
                    try read.content.check(epoch: epoch, after: last)
                    try read.content.checkEntries(after: signed)
                    return read
                }
                history.manifests.append(read)
                last = read
            }
        }
        if let path = rest.min() { throw PublishingRefusal.unexpected(path) }
        return history
    }
}

// MARK: - What is held to the signed history and to the branch

/// The branch that holds the merged commits, as the clone has it.
struct MergedBranch {
    let name: String
    let tree: any BankTree
}

extension DataRepository {
    /// Whether the next manifest may list these files: after every signed one, and after the last of the key in use, as
    /// the rebuild and the phone check it (ADR 0048, section 2).
    func check(_ list: ApprovedBankFiles, after history: History) throws {
        try naming(Self.approved) { () throws(BankRefusal) in try list.check(after: history.signed) }
        let last = history.last?.files ?? []
        do throws(BankRefusal) {
            try list.check(after: last)
        } catch {
            // The first check passed, so what the second refuses was signed, and not by the last manifest.
            let entry = list.files.first { entry in
                !last.contains(entry) && last.contains {
                    $0.market == entry.market && $0.part == entry.part && $0.revision > entry.revision
                }
            }
            throw entry.map(PublishingRefusal.leftOutBefore) ?? .message(Self.approved, error)
        }
    }

    /// Whether every signed message and every built file of the branch, of any generation, is here with its bytes. A
    /// branch with no publication yet asks for nothing.
    func checkHolds(_ merged: MergedBranch) throws {
        for path in try merged.tree.paths(under: "publication")
        where path.hasPrefix(Self.files + "/") || path.hasPrefix("publication/r") {
            let bytes = try merged.tree.bytes(of: path, limit: BankLimits.file)
            guard try tree.bytes(of: path, limit: BankLimits.file) == bytes else {
                throw PublishingRefusal.notAsMerged(path, branch: merged.name)
            }
        }
    }
}

extension ApprovedBankFiles {
    /// The entry a new device takes for a market and part.
    func newest(_ market: String, _ part: String) -> BankEntry? {
        files.first { $0.market == market && $0.part == part }
    }
}
