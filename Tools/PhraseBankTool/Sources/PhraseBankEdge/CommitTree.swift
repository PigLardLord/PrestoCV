import Foundation
import PhraseBankPublishing

/// The files of one commit of a clone, read from git's own store: what the folder holds beside it changes nothing.
public struct CommitTree: BankTree {
    private let repository: String
    private let commit: String
    /// The variables of the process that runs the tool.
    private let environment: [String: String]
    private let files: Set<String>
    private let links: Set<String>
    private let misnamed: Set<String>

    /// The files at the tip of a branch: `tip(of:in:)`.
    public init(tipOf branch: String, of repository: String) throws {
        let environment = ProcessInfo.processInfo.environment
        try self.init(
            filesOf: try Self.tip(of: branch, in: repository, environment), of: repository, environment: environment)
    }

    /// Throws unless `commit` is 40 lowercase hexadecimal digits, names a commit of the clone, and `branch` holds it.
    public init(_ commit: String, of repository: String, on branch: String) throws {
        try self.init(commit, of: repository, on: branch, environment: ProcessInfo.processInfo.environment)
    }

    init(_ commit: String, of repository: String, on branch: String, environment: [String: String]) throws {
        guard commit.wholeMatch(of: /[0-9a-f]{40}/) != nil else { throw EdgeFailure("\(commit): not a full commit") }
        let kind = try Self.git(["cat-file", "-t", commit], in: repository, environment)
        guard kind.status == 0, String(decoding: kind.output, as: UTF8.self) == "commit\n" else {
            throw EdgeFailure("\(commit): no commit of \(repository)")
        }
        let head = try Self.tip(of: branch, in: repository, environment)
        let merged = try Self.git(["merge-base", "--is-ancestor", commit, head], in: repository, environment)
        guard merged.status == 0 else {
            throw EdgeFailure("\(commit): not merged in \(branch)")
        }
        try self.init(filesOf: commit, of: repository, environment: environment)
    }

    /// The commit at the tip of a branch, given by its full name. git reads a short one as a tag first, and a tag
    /// may be called `origin/main`, or `refs/heads/main` whole; `show-ref --verify` takes a name as it is, and nothing
    /// near it.
    private static func tip(
        of branch: String, in repository: String, _ environment: [String: String]
    ) throws -> String {
        guard branch.hasPrefix("refs/heads/") || branch.hasPrefix("refs/remotes/") else {
            throw EdgeFailure("\(branch): not the full name of a branch, such as refs/remotes/origin/main")
        }
        let tip = try git(["show-ref", "--verify", "--hash", branch], in: repository, environment)
        guard tip.status == 0 else { throw EdgeFailure("\(branch): no branch of \(repository)") }
        return String(decoding: tip.output, as: UTF8.self).filter { !$0.isNewline }
    }

    private init(filesOf commit: String, of repository: String, environment: [String: String]) throws {
        self.repository = repository
        self.commit = commit
        self.environment = environment
        let listing = try Self.git(["ls-tree", "-r", "-z", "--full-tree", commit], in: repository, environment)
        guard listing.status == 0 else { throw EdgeFailure("\(commit): git cannot list its files") }
        var files: Set<String> = [], links: Set<String> = [], misnamed: Set<String> = []
        for entry in listing.output.split(separator: 0) {
            // `<mode> <type> <hash>`, a tab, and the path.
            let parts = entry.split(separator: 0x09, maxSplits: 1)
            guard parts.count == 2 else { throw EdgeFailure("\(commit): git's list of its files cannot be read") }
            // Nothing odd throws here: only a listing of the folder that has it knows whether it matters.
            if let path = String(validating: parts[1], as: UTF8.self) {
                // Only a file's mode starts with 100.
                if parts[0].starts(with: Array("100".utf8)) { files.insert(path) } else { links.insert(path) }
            } else {
                misnamed.insert(String(decoding: parts[1], as: UTF8.self))
            }
        }
        self.files = files
        self.links = links
        self.misnamed = misnamed
    }

    public func paths(under folder: String) throws -> [String] {
        let listing = listing(under: folder)
        if let odd = (listing.links + listing.misnamed).first { throw EdgeFailure("\(commit):\(odd): not a file") }
        return listing.files
    }

    public func listing(under folder: String) -> TreeListing {
        func here(_ paths: Set<String>) -> [String] {
            paths.filter { folder.isEmpty || $0 == folder || $0.hasPrefix(folder + "/") }
        }
        return TreeListing(files: here(files), links: here(links), misnamed: here(misnamed))
    }

    public func bytes(of path: String, limit: Int) throws -> Data? {
        guard files.contains(path) else { return nil }
        let blob = try Self.git(["cat-file", "blob", "\(commit):\(path)"], in: repository, environment, limit: limit)
        guard blob.status == 0 || blob.output.count > limit else { throw EdgeFailure("\(commit):\(path): unreadable") }
        return blob.output
    }

    /// Runs git without what a hook or a shell may have set for another repository, and without replaced objects.
    /// Its output is read up to `limit` plus one byte; past that git is ended.
    private static func git(
        _ arguments: [String], in repository: String, _ environment: [String: String],
        limit: Int = 64 * 1_024 * 1_024
    ) throws -> (status: Int32, output: Data) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "--no-replace-objects", "-C", repository] + arguments
        process.environment = environment.filter { !$0.key.hasPrefix("GIT_") }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        var output = Data()
        while output.count <= limit,
              let piece = try pipe.fileHandleForReading.read(upToCount: limit + 1 - output.count), !piece.isEmpty {
            output.append(piece)
        }
        if output.count > limit { process.terminate() }
        process.waitUntilExit()
        return (process.terminationStatus, output)
    }
}
