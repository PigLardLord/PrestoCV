import Foundation

/// A folder of one test, which goes with it.
final class Scratch {
    let path: String

    init() throws {
        path = NSTemporaryDirectory() + "phrase-bank-" + UUID().uuidString
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    deinit {
        do {
            try FileManager.default.removeItem(atPath: path)
        } catch {
            print("\(path) stays: \(error)")
        }
    }

    func write(_ text: String, _ name: String) throws { try write(Data(text.utf8), name) }

    func write(_ bytes: Data, _ name: String) throws {
        let url = URL(fileURLWithPath: path + "/" + name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: url)
    }

    struct GitFailure: Error { let arguments: [String] }

    /// Runs git in the folder, with nothing of the machine's own settings; gives what it prints, without line ends.
    @discardableResult
    func git(_ arguments: String...) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        let identity = ["-c", "user.name=Test", "-c", "user.email=test@example.invalid"]
        process.arguments = ["git", "-C", path] + identity + arguments
        var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        process.environment = environment
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw GitFailure(arguments: arguments) }
        return String(decoding: output, as: UTF8.self).filter { !$0.isNewline }
    }

    /// Commits everything in the folder; gives the commit.
    func commit() throws -> String {
        try git("add", "-A")
        try git("commit", "-q", "--allow-empty", "-m", "Test")
        return try git("rev-parse", "HEAD")
    }
}
