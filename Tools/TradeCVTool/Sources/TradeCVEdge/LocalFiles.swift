import Foundation
import TradeCVCommand
import TradeCVGeneration

/// The files of this machine. Every path is the user's, as given on the command line or in the inputs.
public struct LocalFiles: FileSystem {
    public init() {}

    /// The bytes of a file, at most one byte over the limit: a bigger file is never read whole, the command refuses it.
    public func read(_ path: String) throws -> Data {
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        return try handle.read(upToCount: TradeCVCommand.maximumFileBytes + 1) ?? Data()
    }

    public func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

    /// Makes the ledger's folder and the file when there are none, and opens it for append once, so that a ledger that
    /// cannot be written is known before the first call.
    public func prepareAppend(_ path: String) throws {
        let handle = try open(path, locked: false)
        try handle.close()
    }

    /// Adds a line at the end of the ledger and waits until it is on the disk, before the reply is read. The file is
    /// opened for append, so the line goes after whatever another run wrote, never over it, and the lock keeps a
    /// reader of the sum out meanwhile.
    public func append(_ data: Data, to path: String) throws {
        try appendDeciding(to: path) { _ in data }
    }

    /// Holds an exclusive `flock` on the ledger from reading it whole through writing the line `decide` returns, and
    /// puts the line on the disk before the lock is let go.
    public func appendDeciding(to path: String, _ decide: (Data) throws -> Data?) throws {
        let handle = try open(path, locked: true)
        defer { try? handle.close() }
        try handle.seek(toOffset: 0)
        let contents = try handle.readToEnd() ?? Data()
        guard let line = try decide(contents) else { return }
        try handle.write(contentsOf: line)
        try handle.synchronize()
    }

    public func write(_ data: Data, to path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// Makes the file with `O_CREAT | O_EXCL`, so that a file that is there, or appears meanwhile, is never touched.
    public func create(_ data: Data, at path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = Foundation.open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else {
            let reason = errno
            if reason == EEXIST { throw FileExists(path: path) }
            throw POSIXError(POSIXErrorCode(rawValue: reason) ?? .EIO)
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        try handle.write(contentsOf: data)
        try handle.synchronize()
    }

    /// The file open for reading and appending (every write goes to the end, whatever the position), made with its
    /// folder when there is none. With `locked`, an exclusive lock is held until the handle is closed.
    private func open(_ path: String, locked: Bool) throws -> FileHandle {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = Foundation.open(path, O_RDWR | O_APPEND | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard locked else { return handle }
        while flock(descriptor, LOCK_EX) != 0 {
            let reason = errno
            guard reason == EINTR else {
                try? handle.close()
                throw POSIXError(POSIXErrorCode(rawValue: reason) ?? .EIO)
            }
        }
        return handle
    }
}
