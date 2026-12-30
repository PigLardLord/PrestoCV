import Crypto
import Foundation
import PhraseBankEdge
import PhraseBankPublishing
import PhraseBankUpdates
import Synchronization

// MARK: - A machine in memory

/// Folders, commits, a site and files in memory, with the real cryptography. Every private key of the tests lives here,
/// in the memory of one test: the tool under test never sees one.
final class World: PublishingEdge, Sendable {
    struct Failure: Error, Equatable { let words: String }

    private struct State {
        /// Every file by its whole path.
        var files: [String: Data] = [:]
        /// The files of the data repository at each merged commit.
        var commits: [String: [String: Data]] = [:]
        /// The files of the data repository on the merged branch; none before the first merge.
        var merged: [String: Data] = [:]
        /// What the live site serves.
        var served: [String: Data] = [:]
        var unreachable: Set<String> = []
        var asked: [String] = []
    }

    static let data = "/data"
    static let branch = "refs/remotes/origin/main"
    private let state = Mutex(State())
    let cryptography: any BankCryptography = SwiftCryptoBankCryptography()
    let recovery = P256.Signing.PrivateKey()

    init() {
        write(recovery.publicKey.x963Representation, "/recovery.pub")
    }

    // MARK: The edge

    private struct Tree: BankTree {
        let files: [String: Data]
        func paths(under folder: String) -> [String] {
            files.keys.filter { folder.isEmpty || $0.hasPrefix(folder + "/") }.sorted()
        }
        func listing(under folder: String) -> TreeListing { TreeListing(files: paths(under: folder)) }
        func bytes(of path: String, limit: Int) -> Data? { files[path].map { Data($0.prefix(limit + 1)) } }
    }

    private struct Site: PublishedSite {
        let world: World
        func answer(to path: String, limit: Int) async throws -> Data? {
            try world.state.withLock { state in
                state.asked.append(path)
                guard !state.unreachable.contains(path) else { throw Failure(words: "no answer") }
                return state.served[path].map { Data($0.prefix(limit + 1)) }
            }
        }
    }

    func folder(_ path: String) -> any BankTree { Tree(files: files(in: path)) }

    func commit(_ commit: String, of repository: String, on branch: String) throws -> any BankTree {
        guard repository == Self.data, branch == Self.branch, let files = state.withLock({ $0.commits[commit] })
        else { throw Failure(words: "\(commit) is not merged") }
        return Tree(files: files)
    }

    func branch(_ branch: String, of repository: String) throws -> any BankTree {
        guard repository == Self.data, branch == Self.branch else { throw Failure(words: "\(branch) is no branch") }
        return Tree(files: state.withLock { $0.merged })
    }

    func site(_ address: String) -> (any PublishedSite)? {
        address == "https://bank.example" ? Site(world: self) : nil
    }

    func file(at path: String, limit: Int) throws -> Data {
        guard let bytes = state.withLock({ $0.files[path] }) else { throw Failure(words: "\(path) is not there") }
        return Data(bytes.prefix(limit + 1))
    }

    func write(_ bytes: Data, to path: String, replacing: Bool) throws {
        try state.withLock { state in
            guard replacing || (state.files[path] ?? bytes) == bytes else {
                throw Failure(words: "\(path) is there")
            }
            state.files[path] = bytes
        }
    }

    // MARK: What a test does to it

    /// The files in a folder, by their paths in it.
    func files(in folder: String) -> [String: Data] {
        let start = folder + "/"
        return state.withLock { state in
            Dictionary(uniqueKeysWithValues: state.files.filter { $0.key.hasPrefix(start) }.map {
                (String($0.key.dropFirst(start.count)), $0.value)
            })
        }
    }

    subscript(path: String) -> Data? { state.withLock { $0.files[path] } }
    func write(_ bytes: Data?, _ path: String) { state.withLock { $0.files[path] = bytes } }

    /// Merges the data repository as it is now; gives the commit.
    func merge() -> String {
        let files = files(in: Self.data)
        return state.withLock { state in
            let number = String(state.commits.count + 1, radix: 16)
            let commit = String(repeating: "0", count: 40 - number.count) + number
            state.commits[commit] = files
            state.merged = files
            return commit
        }
    }

    /// Serves a folder, in place of what was served.
    func serve(_ folder: String) {
        let files = files(in: folder)
        state.withLock { $0.served = files }
    }

    func serve(_ bytes: Data?, at path: String) { state.withLock { $0.served[path] = bytes } }
    func fail(_ path: String) { _ = state.withLock { $0.unreachable.insert(path) } }
    var asked: [String] { state.withLock { $0.asked } }

    /// Writes a text of the bank: one trade with a line for each pair of an id and its words, and with the
    /// qualifications that `names` gives a printed name. `trade` is the trade's names, in JSON.
    func text(
        _ lines: KeyValuePairs<String, String>, names: KeyValuePairs<String, String> = [:], market: String = "it-IT",
        part: String = "curated", trade: String = #"{"shown": "Cuoco/a", "aliases": []}"#, minimumBuild: Int = 1
    ) {
        let qualifications = names.map { "\"\($0.key)\"" }.joined(separator: ", ")
        let printed = names.map { "\"\($0.key)\": \"\($0.value)\"" }.joined(separator: ", ")
        let ids = lines.map { "\"\($0.key)\"" }.joined(separator: ", ")
        let table = lines.map {
            "  {\"id\": \"\($0.key)\", \"section\": \"duty\", \"texts\": [\"\($0.value)\"], \"source\": \"prestocv\"}"
        }.joined(separator: ",\n")
        write(Data("""
            {"schema": 1, "market": "\(market)", "part": "\(part)", "minimumBuild": \(minimumBuild),
             "trades": [{"id": "cook", "names": \(trade), "occupations": [],
              "qualifications": [\(qualifications)], "lines": [\(ids)]}],
             "qualificationNames": {\(printed)},
             "lines": [
            \(table)
            ]}

            """.utf8), "\(Self.data)/bank/\(market).\(part).json")
    }

    /// Puts the clone of the data repository back as it was, whatever came after.
    func restore(_ files: [String: Data]) {
        for path in self.files(in: Self.data).keys { write(nil, Self.data + "/" + path) }
        for (path, bytes) in files { write(bytes, Self.data + "/" + path) }
    }

    // MARK: The tool

    /// Runs a command line on the data repository with the recovery key.
    @discardableResult
    func run(_ command: String, _ arguments: String...) async -> CommandOutcome {
        let common = ["--generation", "1", "--recovery-key", "/recovery.pub"]
        let data = command == "monitor" ? [] : ["--data", Self.data]
        return await PhraseBankCommand.run([command] + common + data + arguments, edge: self)
    }

    func approved() throws -> ApprovedBankFiles {
        try ApprovedBankFiles(self[Self.data + "/publication/approved.json"] ?? Data())
    }

    /// The hash of the newest approved file of the Italian curated part.
    func newest() throws -> BankHash {
        guard let entry = try approved().files.first(where: { $0.part == "curated" }) else {
            throw Failure(words: "empty")
        }
        return entry.hash
    }

    /// What OpenSSL does with the paper key: signs the bytes of the runbook, and writes DER.
    func signRoot(_ path: String, as signature: String) throws {
        let payload = String(decoding: self[path] ?? Data(), as: UTF8.self)
        let message = Data("PrestoCV phrase bank root v1\n\(payload)".utf8)
        write(try recovery.signature(for: message).derRepresentation, signature)
    }

    /// Prepares, signs and commits the next `key`.
    @discardableResult
    func name(_ phone: Phone) async throws -> CommandOutcome {
        try await name(publicKey: phone.key.publicKey.x963Representation)
    }

    /// Prepares, signs and commits the next `key`, of a public key given in X9.63 form.
    @discardableResult
    func name(publicKey: Data) async throws -> CommandOutcome {
        write(publicKey, "/signing.pub")
        write(nil, "/root.json")
        let made = await run("root-key", "--public-key", "/signing.pub", "--out", "/root.json")
        guard made.status == 0 else { return made }
        try signRoot("/root.json", as: "/root.sig")
        return await run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig")
    }

    /// Builds, merges, rebuilds, signs with the phone and commits the signature, as a publication does.
    func publish(with phone: Phone) async throws {
        try expect(await run("build"))
        let commit = merge()
        try expect(await run("rebuild", "--commit", commit, "--out", "/out"))
        let name = "/out/\(phone.epoch).\((phone.last?.version ?? 0) + 1)"
        write(try phone.sign(self[name + ".signing.json"] ?? Data(), cryptography), "/manifest.sig")
        try expect(await run("envelope", "--payload", name + ".payload.json", "--signature", "/manifest.sig"))
    }

    func expect(_ outcome: CommandOutcome) throws {
        guard outcome.status == 0 else { throw Failure(words: outcome.standardError) }
    }
}

// MARK: - The phone

/// What the signing app does (ADR 0048, section 8, step 3): it reads the signing file with the domain's reader, holds
/// it to its last signed manifest, and signs the message's bytes.
final class Phone {
    let key = P256.Signing.PrivateKey()
    let epoch: Int
    private(set) var last: BankManifest?
    private var signed = HighestRevisions()

    init(epoch: Int = 1) { self.epoch = epoch }

    func sign(_ bytes: Data, _ cryptography: any BankCryptography) throws -> Data {
        let file = try SigningFile(bytes, cryptography: cryptography)
        try file.check(epoch: epoch, after: last, signed: signed)
        let signature = try key.signature(for: file.message.signedBytes).rawRepresentation
        let publicKey = try BankKey(publicKey: key.publicKey.x963Representation, cryptography: cryptography)
        let envelope = try file.message.envelope(signature: signature, by: publicKey, cryptography: cryptography)
        last = try BankManifest(
            verifying: envelope, by: publicKey, fileLimit: BankLimits.file, cryptography: cryptography)
        signed.add(file.manifest.files)
        return signature
    }
}
