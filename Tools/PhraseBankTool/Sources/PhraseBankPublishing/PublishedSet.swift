import Foundation
import PhraseBankUpdates

// MARK: - The published set

/// What the monitor finds wrong.
public enum MonitorFinding: Sendable, Equatable {
    /// A file the set needs is not there, or not served.
    case missing(String)
    /// A file no signed message names, a root message above the last or a manifest after a `stop` is there or served.
    case unnamed(String)
    /// What is there breaks a rule a device holds it to.
    case refused(String, PublishingRefusal)
    /// The site serves other bytes.
    case otherBytes(String)
    /// The site gave no answer, or one that says neither yes nor no.
    case unreachable(String)
}

extension MonitorFinding: CustomStringConvertible {
    public var description: String {
        switch self {
        case .missing(let path): "\(path): missing"
        case .unnamed(let path): "\(path): there, and no signed message names it"
        case .refused(let path, let refusal): "\(path): a device refuses it: \(refusal)"
        case .otherBytes(let path): "\(path): served with other bytes"
        case .unreachable(let path): "\(path): no answer"
        }
    }
}

/// The files the site holds for a generation, exactly (ADR 0048, section 1): the ones the manifest names, the root
/// messages and the manifest, in the order a publication adds them.
struct PublishedSet {
    /// By their paths on the site.
    let files: [WrittenFile]
    let paths: BankPaths
    let epoch: Int
    /// Nil after a `stop`, when the site serves none.
    let manifest: BankManifest?

    // MARK: Made from the data repository

    /// The set of the last signed messages, none of which the branch has and the clone lost: without its `stop` the
    /// site would serve again what was stopped.
    init(of repository: DataRepository, holding merged: MergedBranch) throws {
        try repository.checkHolds(merged)
        let history = try repository.history()
        guard history.chain.epoch > 0 else { throw PublishingRefusal.missing(repository.rootMessage(1)) }
        guard history.chain.signingKey == nil || history.last != nil else {
            throw PublishingRefusal.noManifest(epoch: history.chain.epoch)
        }
        paths = BankPaths(generation: repository.generation)
        epoch = history.chain.epoch
        manifest = history.last
        var files: [WrittenFile] = []
        for entry in history.last?.files ?? [] {
            files.append(WrittenFile(paths.file(entry.hash), try repository.built(entry).bytes))
        }
        for message in history.chain.messages {
            files.append(WrittenFile(paths.rootMessage(epoch: message.epoch), message.envelope))
        }
        if let last = history.last { files.append(WrittenFile(paths.manifest, last.envelope)) }
        self.files = files
    }

    // MARK: Read from the folder that is copied to the site

    /// Reads the set in a folder with the rules of a device, and names everything wrong with it. The set is nil when
    /// anything is.
    static func read(
        _ tree: any BankTree, generation: Int, recoveryKey: BankKey, cryptography: any BankCryptography
    ) throws -> (set: PublishedSet?, findings: [MonitorFinding]) {
        let paths = BankPaths(generation: generation)
        // The whole folder is copied to the site, so a file beside the generation's is named too.
        var rest = Set(try tree.paths(under: ""))
        var files: [WrittenFile] = [], findings: [MonitorFinding] = []
        func unnamed() -> [MonitorFinding] { rest.sorted().map(MonitorFinding.unnamed) }

        let chain: RootChain
        do {
            chain = try RootChain(
                recoveryKey: recoveryKey, cryptography: cryptography, path: { paths.rootMessage(epoch: $0) },
                read: { epoch in
                    let path = paths.rootMessage(epoch: epoch)
                    let bytes = try tree.bytes(of: path, limit: BankLimits.rootMessage)
                    if bytes != nil { rest.remove(path) }
                    return bytes
                })
        } catch let refusal as PublishingRefusal {
            return (nil, [.refused(paths.folder + "/root", refusal)])
        }
        guard chain.epoch > 0 else { return (nil, [.missing(paths.rootMessage(epoch: 1))] + unnamed()) }

        var manifest: BankManifest?
        // After a stop a manifest that is there stays in `rest`, unnamed.
        if let key = chain.signingKey {
            rest.remove(paths.manifest)
            guard let envelope = try tree.bytes(of: paths.manifest, limit: BankLimits.manifest) else {
                return (nil, [.missing(paths.manifest)])
            }
            let read: BankManifest
            do throws(BankRefusal) {
                read = try BankManifest(
                    verifying: envelope, by: key, fileLimit: BankLimits.file, cryptography: cryptography)
                guard read.epoch == chain.epoch else { throw .epoch }
            } catch {
                return (nil, [.refused(paths.manifest, .message(paths.manifest, error))])
            }
            manifest = read
            for entry in read.files {
                let path = paths.file(entry.hash)
                rest.remove(path)
                guard let bytes = try tree.bytes(of: path, limit: entry.bytes) else {
                    findings.append(.missing(path))
                    continue
                }
                do throws(BankFileRefusal) {
                    _ = try entry.file(from: bytes, cryptography: cryptography)
                    files.append(WrittenFile(path, bytes))
                } catch {
                    findings.append(.refused(path, .file(path, error)))
                }
            }
        }
        findings += unnamed()
        guard findings.isEmpty else { return (nil, findings) }
        files += chain.messages.map { WrittenFile(paths.rootMessage(epoch: $0.epoch), $0.envelope) }
        if let manifest { files.append(WrittenFile(paths.manifest, manifest.envelope)) }
        return (PublishedSet(files: files, paths: paths, epoch: chain.epoch, manifest: manifest), [])
    }

    private init(files: [WrittenFile], paths: BankPaths, epoch: Int, manifest: BankManifest?) {
        self.files = files
        self.paths = paths
        self.epoch = epoch
        self.manifest = manifest
    }

    // MARK: Compared with the live site

    /// What the live site serves otherwise than this set. It gives no list of its files, so beside the set only what
    /// must not be there is asked for: the next root message, and the manifest after a `stop`.
    func findings(on site: any PublishedSite) async throws -> [MonitorFinding] {
        var findings: [MonitorFinding] = []
        for file in files {
            switch try await answer(of: site, to: file.path, limit: file.bytes.count) {
            case .failure: findings.append(.unreachable(file.path))
            case .success(nil): findings.append(.missing(file.path))
            case .success(let bytes?): if bytes != file.bytes { findings.append(.otherBytes(file.path)) }
            }
        }
        for path in [paths.rootMessage(epoch: epoch + 1)] + (manifest == nil ? [paths.manifest] : []) {
            switch try await answer(of: site, to: path, limit: 0) {
            case .failure: findings.append(.unreachable(path))
            case .success(nil): break
            case .success: findings.append(.unnamed(path))
            }
        }
        return findings
    }

    private struct NoAnswer: Error {}

    private func answer(
        of site: any PublishedSite, to path: String, limit: Int
    ) async throws -> Result<Data?, NoAnswer> {
        do {
            return .success(try await site.answer(to: path, limit: limit))
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            return .failure(NoAnswer())
        }
    }
}
