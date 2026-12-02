import Foundation
import TradeCVCommand
import TradeCVGeneration

/// The files of this machine. Every path is the user's, as given on the command line or in the inputs.
struct LocalFiles: FileSystem {
    /// A file that cannot be made where the run writes.
    struct CannotCreate: Error, CustomStringConvertible {
        let path: String

        var description: String { "\(path) cannot be created" }
    }

    /// The bytes of a file, at most one byte over the limit: a bigger file is never read whole, the command refuses it.
    func read(_ path: String) throws -> Data {
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        return try handle.read(upToCount: TradeCVCommand.maximumFileBytes + 1) ?? Data()
    }

    /// The whole ledger: a ledger cut short would sum less than was spent.
    func readIfPresent(_ path: String) throws -> Data? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return try Data(contentsOf: URL(fileURLWithPath: path))
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

    /// Makes the ledger's folder and the file when there are none, and opens it for append once, so that a ledger that
    /// cannot be written is known before the first call.
    func prepareAppend(_ path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: path) {
            guard FileManager.default.createFile(atPath: path, contents: nil) else { throw CannotCreate(path: path) }
        }
        let handle = try FileHandle(forWritingTo: url)
        try handle.close()
    }

    /// Adds a line at the end of the ledger and waits until it is on the disk, before the reply is read.
    func append(_ data: Data, to path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: path) {
            guard FileManager.default.createFile(atPath: path, contents: nil) else { throw CannotCreate(path: path) }
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
        try handle.synchronize()
    }

    func write(_ data: Data, to path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
