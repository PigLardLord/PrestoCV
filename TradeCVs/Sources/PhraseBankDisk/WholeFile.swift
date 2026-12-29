import Foundation
#if canImport(Glibc)   // outbound adapter: platform code is allowed here (R11)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif

// MARK: - Failures

/// Why a store of the bank could not do what it was asked. It names no file and no value of one.
public enum BankDiskFailure: Error, Sendable, Equatable {
    /// A link, or anything but a folder, is in place of a folder of the store, which never goes through it.
    case notAFolder
    /// The folder could not be made, or kept out of the backup and protected.
    case folderNotPrepared
    /// It cannot be read now, or a link is in its place. It is left as it is.
    case unreadable
    /// It reads, and is not a file of this store's format; or a folder has its name.
    case damaged
    /// A newer version of the app wrote it. It is left as it is.
    case newerSchema(Int)
    /// What was to be written would not read back as it is.
    case wouldNotReadBack
    /// A write or a removal failed, with the system's code.
    case notWritten(Int32)
}

// MARK: - Whole files

/// Reads and writes whole files, and never follows a link in place of one.
enum WholeFile {
    /// The first bytes of a file, one more than `limit` at most, so that a larger one is seen without being taken
    /// whole. No size is asked of the system (ADR 0048, section 9). Nil when nothing is there.
    static func read(_ file: URL, limit: Int) throws(BankDiskFailure) -> Data? {
        let descriptor = open(file.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            guard errno == ENOENT else { throw .unreadable }
            return nil
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            return try handle.read(upToCount: limit + 1) ?? Data()
        } catch {
            // No store makes a folder with a file's name, and none is ever read: the next write clears it.
            throw kind(at: file) == .folder ? .damaged : .unreadable
        }
    }

    /// Puts the bytes in place of `file`, or leaves it as it is: they go to a file of their own, which is on the disk
    /// before it takes the name. What an ended process left halfway is removed first.
    static func write(_ bytes: Data, to file: URL) throws(BankDiskFailure) {
        let partial = partial(of: file)
        try remove(partial)
        do throws(BankDiskFailure) {
            try fill(partial, with: bytes)
            // No file takes the name of a folder. The names are the stores' own, and a link is no folder here.
            if kind(at: file) == .folder { try remove(file) }
            guard rename(partial.path, file.path) == 0 else { throw .notWritten(errno) }
        } catch {
            unlink(partial.path)
            throw error
        }
        try synchronize(folder: file.deletingLastPathComponent())
    }

    /// Where the bytes of a write wait until they are whole.
    static func partial(of file: URL) -> URL {
        file.deletingLastPathComponent().appendingPathComponent(file.lastPathComponent + ".partial")
    }

    private static func fill(_ partial: URL, with bytes: Data) throws(BankDiskFailure) {
        // Made here, never one that is there: a link in its place is not written through.
        let descriptor = open(partial.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw .notWritten(errno) }
        defer { close(descriptor) }
        let code = writeAll(bytes, to: descriptor)
        guard code == 0 else { throw .notWritten(code) }
        try synchronize(descriptor)
    }

    // MARK: Folders and the disk

    enum Kind { case folder, absent, other }

    /// What is at a path, without following a link.
    static func kind(at url: URL) -> Kind {
        let descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { return errno == ENOENT ? .absent : .other }
        close(descriptor)
        return .folder
    }

    /// Makes the names in a folder last: what was written there, and what was removed.
    static func synchronize(folder: URL) throws(BankDiskFailure) {
        let descriptor = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw .notWritten(errno) }
        defer { close(descriptor) }
        try synchronize(descriptor)
    }

    private static func synchronize(_ descriptor: Int32) throws(BankDiskFailure) {
        #if canImport(Darwin)
        // F_FULLFSYNC reaches the disk itself; some file systems cannot, and then fsync is what there is.
        if fcntl(descriptor, F_FULLFSYNC) == 0 { return }
        guard errno == ENOTSUP || errno == EINVAL else { throw .notWritten(errno) }
        #endif
        guard fsync(descriptor) == 0 else { throw .notWritten(errno) }
    }

    /// Removes what has this name, a link as itself and a folder with all it holds. Nothing there is no failure.
    static func remove(_ url: URL) throws(BankDiskFailure) {
        if unlink(url.path) == 0 || errno == ENOENT { return }
        let code = errno
        guard kind(at: url) == .folder else { throw .notWritten(code) }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw .notWritten(code)
        }
    }

    /// Removes a file that does no harm if it stays: whoever left it there removes it, or fails, at its next write.
    static func discard(_ url: URL) {
        unlink(url.path)
    }

    static func names(in folder: URL) throws(BankDiskFailure) -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: folder.path)
        } catch {
            throw .unreadable
        }
    }
}

/// Writes every byte, and gives 0 or the system's code, such as that of a full disk. Outside the type, whose own
/// `write` hides the system's.
private func writeAll(_ bytes: Data, to descriptor: Int32) -> Int32 {
    bytes.withUnsafeBytes { buffer in
        var written = 0
        while written < buffer.count {
            let count = write(descriptor, buffer.baseAddress?.advanced(by: written), buffer.count - written)
            if count > 0 {
                written += count
            } else if count == 0 || errno != EINTR {
                return count == 0 ? EIO : errno
            }
        }
        return 0
    }
}
