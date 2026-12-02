import Foundation
import TradeCVCommand
import TradeCVGeneration

/// The files of this machine. Every path is the user's, as given on the command line or in the inputs.
public struct LocalFiles: FileSystem {
    /// Writes all the bytes to an open descriptor and puts them on the disk. A seam of the tests: a write that fails.
    typealias Writer = @Sendable (_ descriptor: Int32, _ data: Data) throws -> Void

    /// Links a file to a second name and returns 0, or the error code of link(2). A seam of the tests: a filesystem
    /// that has no hard links.
    typealias Linker = @Sendable (_ existing: String, _ new: String) -> Int32

    private let writeAndSync: Writer
    private let linkFile: Linker

    public init() {
        writeAndSync = LocalFiles.writeAndSync
        linkFile = LocalFiles.linkFile
    }

    init(writing writer: @escaping Writer) {
        writeAndSync = writer
        linkFile = LocalFiles.linkFile
    }

    init(writing writer: @escaping Writer, linking linker: @escaping Linker) {
        writeAndSync = writer
        linkFile = linker
    }

    private static let linkFile: Linker = { existing, new in
        link(existing, new) == 0 ? 0 : errno
    }

    static let writeAndSync: Writer = { descriptor, data in
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        try handle.write(contentsOf: data)
        try handle.synchronize()
    }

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

    /// Makes the file whole or not at all, and never over a file that is there. The bytes go to a temporary file made
    /// exclusively in the same folder (mode 0644 less the umask), are put on the disk, and the file is then linked to
    /// its name with link(2), which fails when something is there or appears meanwhile; so a write that fails leaves
    /// nothing at the name, and the temporary file is removed on every path. A run that is killed may leave a hidden
    /// `.<name>.<uuid>.tmp` file in the folder. When link(2) fails with anything but
    /// EEXIST (for example on a filesystem without hard links), the final name is made exclusively instead and written
    /// there, so a run killed mid-write may leave a partial file; a write that fails there removes the name only if it
    /// still is the file this call made.
    public func create(_ data: Data, at path: String) throws {
        let url = URL(fileURLWithPath: path)
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp").path
        let descriptor = Foundation.open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o644)
        guard descriptor >= 0 else { throw posixError(errno) }
        defer { unlink(temporary) }
        do {
            defer { close(descriptor) }
            try writeAndSync(descriptor, data)
        }
        let reason = linkFile(temporary, path)
        if reason == 0 { return }
        if reason == EEXIST { throw FileExists(path: path) }
        try createExclusively(data, at: path)
    }

    /// The fallback of `create` when link(2) fails with anything but EEXIST: the final name is made with `O_EXCL`,
    /// written and put on the disk; when the write fails, the name is removed only if it is still this call's file.
    private func createExclusively(_ data: Data, at path: String) throws {
        let descriptor = Foundation.open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o644)
        guard descriptor >= 0 else {
            let reason = errno
            if reason == EEXIST { throw FileExists(path: path) }
            throw posixError(reason)
        }
        do {
            try writeAndSync(descriptor, data)
        } catch {
            removeIfStillOurs(path, descriptor: descriptor)
            close(descriptor)
            throw error
        }
        close(descriptor)
    }

    /// Removes the name only when it still is the file this call made (same device and inode as the open descriptor):
    /// a file another run renamed over the name meanwhile is left alone.
    private func removeIfStillOurs(_ path: String, descriptor: Int32) {
        var mine = stat()
        var named = stat()
        guard fstat(descriptor, &mine) == 0, lstat(path, &named) == 0 else { return }
        if mine.st_dev == named.st_dev && mine.st_ino == named.st_ino { unlink(path) }
    }

    private func posixError(_ code: Int32) -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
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
