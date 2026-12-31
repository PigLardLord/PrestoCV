import Foundation
#if canImport(Glibc)   // outbound adapter: platform code is allowed here (R11)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif
import PrestoCVDomain
import PrestoCVApplication

/// The folder of the CV store where its damaged files are set aside (ADR 0009). It takes the store's folder and names
/// its own inside it, so it cannot be pointed elsewhere. It holds no lock: the store calls it while it holds its own.
public struct FileQuarantine: Sendable {
    static let folderName = "Quarantine"

    /// The folder of the store, which the store itself takes from here.
    let store: URL
    let folder: URL
    private let clock: any TimeSource

    public init(store: URL, clock: any TimeSource) {
        self.store = store
        folder = store.appendingPathComponent(Self.folderName, isDirectory: true)
        self.clock = clock
    }

    func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    /// Whether the folder is a real directory, not a link to one; nil when nothing is there.
    var isRealDirectory: Bool? {
        var status = stat()
        guard lstat(folder.path, &status) == 0 else { return errno == ENOENT ? nil : false }
        return (status.st_mode & S_IFMT) == S_IFDIR
    }

    // MARK: Setting a file aside

    /// Moves a corrupt file into the quarantine, which must be a real directory of the store, never a link. Answers
    /// whether it moved; a file that did not is still where it was.
    func setAside(_ file: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard isRealDirectory == true else { return false }
            // The retention period starts now: the file's own modification time says nothing about when it was
            // isolated.
            try FileManager.default.setAttributes([.modificationDate: clock.wholeSecond()], ofItemAtPath: file.path)
            try FileManager.default.moveItem(at: file, to: freeURL(for: file.lastPathComponent))
            return true
        } catch { return false }
    }

    /// Where a file of this name can go without touching a copy that is already there.
    private func freeURL(for name: String) -> URL {
        var target = url(name)
        var n = 1
        while FileManager.default.fileExists(atPath: target.path) {
            target = url("\(n)~" + name); n += 1   // "~" never occurs in a UUID
        }
        return target
    }

    // MARK: What it holds

    /// The quarantine's entries. An absent quarantine is empty; one that is not a real directory is never used.
    func names() throws(RepositoryError) -> [String] {
        switch isRealDirectory {
        case nil: return []
        case false?: throw .storeUnavailable(.notADirectory)
        case true?:
            do { return try FileManager.default.contentsOfDirectory(atPath: folder.path) }
            catch { throw .storeUnavailable(.cannotList) }
        }
    }

    /// Every copy of the stored file `name`: the first set aside keeps its name, the later ones carry a number before
    /// it.
    func copies(of name: String) throws(RepositoryError) -> [URL] {
        try names().filter { $0 == name || $0.hasSuffix("~" + name) }.map(url)
    }

    /// The files, oldest first, named as `restore(quarantined:)` takes them. The date is the one stamped on entry.
    /// A file whose name is none a quarantine makes (put there by hand) is not listed: it cannot be restored, and the
    /// purge removes it when it is old.
    func files() throws(RepositoryError) -> [QuarantinedFile] {
        var files: [QuarantinedFile] = []
        for name in try names() {
            guard let id = QuarantinedFile.id(inName: name) else { continue }
            guard let entered = try enteredAt(name) else { throw .unreadable(file: name) }
            files.append(QuarantinedFile(name: name, id: id, enteredAt: entered))
        }
        return files.sorted { ($0.enteredAt, $0.name) < ($1.enteredAt, $1.name) }
    }

    /// Removes the files that entered before `date`, and answers how many.
    func purge(olderThan date: Date) throws(RepositoryError) -> Int {
        var removed = 0
        for name in try names() {
            guard let entered = try enteredAt(name), entered < date else { continue }
            do { try FileManager.default.removeItem(at: url(name)); removed += 1 }
            catch { throw .writeFailed(file: name, cause: FailureCause(error)) }
        }
        return removed
    }

    /// The date stamped on a file when it was set aside.
    private func enteredAt(_ name: String) throws(RepositoryError) -> Date? {
        do { return try FileManager.default.attributesOfItem(atPath: url(name).path)[.modificationDate] as? Date }
        catch { throw .unreadable(file: name) }
    }
}
