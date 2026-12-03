import Foundation

/// Writes a file that a test then runs, without this process ever holding it open for writing.
///
/// A process another test starts on its own thread holds a copy of every file this process has open until it execs. A file
/// this process wrote and made executable could be held that way at the moment the test runs it, and running it then fails
/// with "Text file busy" (exit 126, or error 26). `install` is a process of its own that has ended when `write` returns, so
/// the one open for writing is never in this process.
enum ExecutableFile {
    /// Writes `text` to `destination` with the permissions `mode` (for example `0o755`), making its folder first.
    static func write(_ text: String, to destination: URL, mode: Int = 0o755) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let sourceFolder = fileManager.temporaryDirectory.appendingPathComponent("install-source-\(UUID().uuidString)")
        try fileManager.createDirectory(at: sourceFolder, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: sourceFolder) }
        let source = sourceFolder.appendingPathComponent("source")
        try text.write(to: source, atomically: false, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/install")
        process.arguments = ["-m", String(mode, radix: 8), source.path, destination.path]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let printed = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw InstallError(text: printed) }
    }

    struct InstallError: Error, CustomStringConvertible {
        let text: String
        var description: String { "install failed: \(text)" }
    }
}
