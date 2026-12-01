import Foundation

/// A git repository in a temporary folder, cut off from the caller's: no global or system configuration, none of the
/// variables that bind git to a repository (a hook that runs the tests sets `GIT_DIR` and `GIT_INDEX_FILE`), and no search
/// for a repository above the folder. Remove it with `remove()`.
struct ScratchRepository {
    let folder: URL
    let environment: [String: String]

    /// With `initialized` false the folder is not a repository, and git run in it finds none.
    init(initialized: Bool = true) throws {
        let parent = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("secret-scan-tests-\(UUID().uuidString)")
        folder = parent.appendingPathComponent("repository")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let inherited = ProcessInfo.processInfo.environment
        var environment = Repository.removing(try Repository.repositoryVariables(environment: inherited), from: inherited)
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        environment["GIT_CEILING_DIRECTORIES"] = parent.path
        for role in ["AUTHOR", "COMMITTER"] {
            environment["GIT_\(role)_NAME"] = "test"
            environment["GIT_\(role)_EMAIL"] = "test@example.invalid"
        }
        self.environment = environment
        if initialized { try git("init", "-q", "-b", "main") }
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    /// A path outside the repository, beside it: for a second index or stand-in tools.
    func outside(_ name: String) -> URL {
        folder.deletingLastPathComponent().appendingPathComponent(name)
    }

    func write(_ path: String, _ text: String) throws {
        try write(path, Data(text.utf8))
    }

    func write(_ path: String, _ data: Data) throws {
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
    }

    /// Runs git in the repository and returns what it printed, without the last newline. It throws when git ends with a
    /// status not in `statuses`.
    @discardableResult
    func git(_ arguments: String..., adding extra: [String: String] = [:], statuses: Set<Int32> = [0]) throws -> String {
        try git(arguments, adding: extra, statuses: statuses)
    }

    @discardableResult
    func git(_ arguments: [String], adding extra: [String: String] = [:], statuses: Set<Int32> = [0]) throws -> String {
        let result = try run(["git"] + arguments, adding: extra)
        guard statuses.contains(result.status) else {
            throw ScratchRepositoryError.gitFailed(arguments: arguments, status: result.status, message: result.errors)
        }
        var text = result.output
        if text.hasSuffix("\n") { text.removeLast() }
        return text
    }

    /// Runs a command, found on the `PATH`, in the repository with its environment, and returns its status and what it
    /// printed. Its errors go to a file beside the repository, so that a command that writes many of them never blocks on a
    /// pipe that nobody reads while its output is read.
    func run(_ command: [String], adding extra: [String: String] = [:]) throws -> (status: Int32, output: String, errors: String) {
        let errorsFile = outside("errors-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: errorsFile.path, contents: nil) else {
            throw ScratchRepositoryError.cannotCreate(path: errorsFile.path)
        }
        defer { try? FileManager.default.removeItem(at: errorsFile) }
        let errors = try FileHandle(forWritingTo: errorsFile)
        defer { try? errors.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = command
        process.currentDirectoryURL = folder
        process.environment = environment.merging(extra) { $1 }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let message = try Data(contentsOf: errorsFile)
        return (process.terminationStatus, String(decoding: data, as: UTF8.self), String(decoding: message, as: UTF8.self))
    }
}

enum ScratchRepositoryError: Error, CustomStringConvertible {
    case gitFailed(arguments: [String], status: Int32, message: String)
    case cannotCreate(path: String)

    var description: String {
        switch self {
        case let .gitFailed(arguments, status, message): "`git \(arguments.joined(separator: " "))` ended with \(status): \(message)"
        case let .cannotCreate(path): "cannot create \(path)"
        }
    }
}
