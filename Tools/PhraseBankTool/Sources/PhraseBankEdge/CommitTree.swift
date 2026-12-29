import Foundation
import PhraseBankPublishing

/// The files of one commit of a clone, read from git's own store: what the folder holds beside it changes nothing.
public struct CommitTree: BankTree {
    private let repository: String
    private let commit: String
    /// Every file of the commit.
    private let files: Set<String>

    /// Throws unless `commit` is 40 lowercase hexadecimal digits, names a commit of the clone, and `branch` holds it.
    public init(_ commit: String, of repository: String, on branch: String) throws {
        guard commit.wholeMatch(of: /[0-9a-f]{40}/) != nil else { throw EdgeFailure("\(commit): not a full commit") }
        self.repository = repository
        self.commit = commit
        let kind = try Self.git(["cat-file", "-t", commit], in: repository)
        guard kind.status == 0, String(decoding: kind.output, as: UTF8.self) == "commit\n" else {
            throw EdgeFailure("\(commit): no commit of \(repository)")
        }
        // One word that git reads as a revision and never as an option.
        let tip = try Self.git(
            ["rev-parse", "--verify", "--quiet", "--end-of-options", branch + "^{commit}"], in: repository)
        guard tip.status == 0 else { throw EdgeFailure("\(branch): no branch of \(repository)") }
        let head = String(decoding: tip.output, as: UTF8.self).filter { !$0.isNewline }
        guard try Self.git(["merge-base", "--is-ancestor", commit, head], in: repository).status == 0 else {
            throw EdgeFailure("\(commit): not merged in \(branch)")
        }
        let listing = try Self.git(["ls-tree", "-r", "-z", "--full-tree", commit], in: repository)
        guard listing.status == 0 else { throw EdgeFailure("\(commit): git cannot list its files") }
        var files: Set<String> = []
        for entry in listing.output.split(separator: 0) {
            // `<mode> <type> <hash>`, a tab, and the path.
            let parts = entry.split(separator: 0x09, maxSplits: 1)
            guard parts.count == 2, let path = String(validating: parts[1], as: UTF8.self) else {
                throw EdgeFailure("\(commit): git's list of its files cannot be read")
            }
            // Only a file's mode starts with 100. A link is left out of the files, and listing its folder refuses it.
            files.insert(parts[0].starts(with: Array("100".utf8)) ? path : Self.notAFile + path)
        }
        self.files = files
    }

    /// Marks a path that is no file; no path of a commit starts with a slash.
    private static let notAFile = "/"

    public func paths(under folder: String) throws -> [String] {
        let start = folder.isEmpty ? "" : folder + "/"
        if let other = files.first(where: { $0.hasPrefix(Self.notAFile + start) }) {
            throw EdgeFailure("\(commit):\(other.dropFirst()): not a file")
        }
        return files.filter { $0.hasPrefix(start) }.sorted()
    }

    public func bytes(of path: String, limit: Int) throws -> Data? {
        guard files.contains(path) else { return nil }
        let blob = try Self.git(["cat-file", "blob", "\(commit):\(path)"], in: repository, limit: limit)
        guard blob.status == 0 || blob.output.count > limit else { throw EdgeFailure("\(commit):\(path): unreadable") }
        return blob.output
    }

    /// Runs git without what a hook or a shell may have set for another repository, and without replaced objects.
    /// Its output is read up to `limit` plus one byte; past that git is ended.
    private static func git(
        _ arguments: [String], in repository: String, limit: Int = 64 * 1_024 * 1_024
    ) throws -> (status: Int32, output: Data) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "--no-replace-objects", "-C", repository] + arguments
        process.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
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
