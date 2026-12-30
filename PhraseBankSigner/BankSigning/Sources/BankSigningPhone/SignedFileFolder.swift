import BankSigning
import Foundation
import PhraseBankUpdates

/// The adapter of `SignedFiles`: a folder with a file for each hash. A write goes to a file of its own, which is on the
/// disk before it takes the name, so an app that stops halfway leaves no half file under one.
public struct SignedFileFolder: SignedFiles {
    private let folder: URL

    public init(_ folder: URL) {
        self.folder = folder
    }

    @concurrent
    public func bytes(of name: BankHash, limit: Int) async throws -> Data? {
        try read(name, limit: limit)
    }

    @concurrent
    public func write(_ bytes: Data, as name: BankHash) async throws {
        // The very file is there when a step was cut short, or the last set has it.
        if try read(name, limit: bytes.count) == bytes { return }
        let files = FileManager.default, file = url(name), partial = file.appendingPathExtension("partial")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: partial)
        let handle = try FileHandle(forWritingTo: partial)
        try handle.write(contentsOf: bytes)
        try handle.synchronize()
        try handle.close()
        try remove(file)
        try files.moveItem(at: partial, to: file)
        try synchronizeNames()
    }

    @concurrent
    public func removeAll(but names: Set<BankHash>) async throws {
        let kept = Set(names.map { url($0).lastPathComponent }), found: [URL]
        do {
            found = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        } catch let error as CocoaError where Self.isMissing(error) {
            return
        }
        for file in found where !kept.contains(file.lastPathComponent) { try remove(file) }
    }

    /// Puts the names of the folder on the disk too, before the keychain leads to one. On Apple's systems a
    /// `FileHandle` opens no folder, so this calls the system.
    private func synchronizeNames() throws {
        let names = open(folder.path, O_RDONLY)
        guard names >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(names) }
        guard fsync(names) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private func url(_ name: BankHash) -> URL { folder.appendingPathComponent(name.hex + ".json") }

    private func read(_ name: BankHash, limit: Int) throws -> Data? {
        do {
            let handle = try FileHandle(forReadingFrom: url(name))
            defer { handle.closeFile() }
            return try handle.read(upToCount: limit + 1) ?? Data()
        } catch let error as CocoaError where Self.isMissing(error) {
            return nil
        }
    }

    private func remove(_ file: URL) throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch let error as CocoaError where Self.isMissing(error) {
            return
        }
    }

    private static func isMissing(_ error: CocoaError) -> Bool {
        error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile
    }
}
