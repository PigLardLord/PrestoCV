import Foundation

/// A file as the next commit would record it: its path and the contents staged in the index, which can differ from the
/// file in the working tree.
public struct StagedFile: Equatable, Sendable {
    public let path: String
    public let contents: Data

    public init(path: String, contents: Data) {
        self.path = path
        self.contents = contents
    }
}

/// Reads the files that the next commit adds or changes, from git.
public enum StagedChanges {
    public enum Failure: Error, Equatable, CustomStringConvertible {
        case gitFailed(command: String, status: Int32, message: String)
        case unreadableOutput(command: String)

        public var description: String {
            switch self {
            case let .gitFailed(command, status, message):
                "`git \(command)` failed with status \(status): \(message)"
            case let .unreadableOutput(command):
                "`git \(command)` printed what this check cannot read"
            }
        }
    }

    /// The files added, copied, changed or retyped in the index of the repository at `directory`. A deleted file is not
    /// listed, nor a submodule, whose contents live in another repository.
    ///
    /// `environment` is passed to git as it is, so the index of a `git commit <paths>`, which git names in
    /// `GIT_INDEX_FILE`, is the one read. It works before the first commit too.
    public static func files(
        in directory: URL,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> [StagedFile] {
        let listing = try git(
            ["diff", "--cached", "--raw", "-z", "--no-abbrev", "--no-renames", "--diff-filter=ACMT"],
            in: directory,
            environment: environment
        )
        let entries = try stagedEntries(listing)
        guard !entries.isEmpty else { return [] }
        let contents = try blobs(entries.map(\.object), in: directory, environment: environment)
        return zip(entries, contents).map { StagedFile(path: $0.path, contents: $1) }
    }

    // MARK: Reading git's output

    struct Entry: Equatable {
        let path: String
        let object: String
    }

    private static let submoduleMode = "160000"

    /// The entries of `git diff --raw -z`: a field `:<old mode> <new mode> <old object> <new object> <status>`, then the path,
    /// each ended by a NUL.
    static func stagedEntries(_ listing: Data) throws -> [Entry] {
        var fields = listing.split(separator: 0, omittingEmptySubsequences: false)
        if fields.last?.isEmpty == true { fields.removeLast() }
        guard fields.count.isMultiple(of: 2) else { throw Failure.unreadableOutput(command: "diff --cached --raw") }
        return try stride(from: 0, to: fields.count, by: 2).compactMap { index in
            let header = String(decoding: fields[index], as: UTF8.self).split(separator: " ")
            guard header.count == 5, header[0].hasPrefix(":") else {
                throw Failure.unreadableOutput(command: "diff --cached --raw")
            }
            guard header[1] != submoduleMode else { return nil }
            return Entry(path: String(decoding: fields[index + 1], as: UTF8.self), object: String(header[3]))
        }
    }

    /// The contents of `objects`, in their order, through one `git cat-file --batch`. The names go in through a file:
    /// through a pipe, git would stop writing the contents while this process still writes names, and both would wait.
    private static func blobs(_ objects: [String], in directory: URL, environment: [String: String]) throws -> [Data] {
        let names = FileManager.default.temporaryDirectory.appendingPathComponent("secret-scan-\(UUID().uuidString)")
        try Data(objects.map { "\($0)\n" }.joined().utf8).write(to: names)
        defer { try? FileManager.default.removeItem(at: names) }
        let input = try FileHandle(forReadingFrom: names)
        defer { try? input.close() }
        let output = try git(["cat-file", "--batch"], in: directory, environment: environment, input: input)
        return try batchContents(output, count: objects.count)
    }

    /// The contents in the output of `git cat-file --batch`: for each object a line `<object> <type> <size>`, then `size`
    /// bytes and a newline. An object git cannot find prints `<object> missing`.
    static func batchContents(_ output: Data, count: Int) throws -> [Data] {
        let failure = Failure.unreadableOutput(command: "cat-file --batch")
        let bytes = [UInt8](output)
        var contents: [Data] = []
        var position = 0
        while contents.count < count {
            guard let lineEnd = bytes[position...].firstIndex(of: UInt8(ascii: "\n")) else { throw failure }
            let header = String(decoding: bytes[position..<lineEnd], as: UTF8.self).split(separator: " ")
            guard header.count == 3, let size = Int(header[2]), size >= 0 else { throw failure }
            let start = lineEnd + 1
            // Compared with what is left, so that a size near Int.max cannot overflow the sum.
            guard size < bytes.count - start else { throw failure }
            let end = start + size
            guard bytes[end] == UInt8(ascii: "\n") else { throw failure }
            contents.append(Data(bytes[start..<end]))
            position = end + 1
        }
        guard position == bytes.count else { throw failure }
        return contents
    }

    // MARK: Running git

    /// Runs git and returns its output. Its errors go to a temporary file, not to a second pipe: while this process reads
    /// the output to its end, git could fill an error pipe that nobody reads, and both would wait.
    private static func git(
        _ arguments: [String],
        in directory: URL,
        environment: [String: String],
        input: FileHandle? = nil
    ) throws -> Data {
        let errorsFile = FileManager.default.temporaryDirectory.appendingPathComponent("secret-scan-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: errorsFile.path, contents: nil) else {
            throw Failure.gitFailed(command: arguments.joined(separator: " "), status: -1, message: "cannot create \(errorsFile.path)")
        }
        defer { try? FileManager.default.removeItem(at: errorsFile) }
        let errors = try FileHandle(forWritingTo: errorsFile)
        defer { try? errors.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git"] + arguments
        process.currentDirectoryURL = directory
        process.environment = environment
        if let input { process.standardInput = input }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let message = (try? Data(contentsOf: errorsFile)) ?? Data()
        guard process.terminationStatus == 0 else {
            throw Failure.gitFailed(
                command: arguments.joined(separator: " "),
                status: process.terminationStatus,
                message: String(decoding: message, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return data
    }
}
