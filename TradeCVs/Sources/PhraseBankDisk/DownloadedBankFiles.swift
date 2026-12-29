import Foundation
import PhraseBankUpdates

// MARK: - The downloaded files

/// The adapter of `BankFileStore`: the downloaded files, each `Files/<sha256>.json` in the bank's folder. The name says
/// what a file should be, and whoever reads it checks that it is.
///
/// The composition makes one for the app, and the actor serves its calls one at a time.
public actor DownloadedBankFiles: BankFileStore {
    private var folder: BankFolder
    private var files: URL { folder.url.appendingPathComponent("Files", isDirectory: true) }

    /// - Parameter folder: the bank's own folder, which the bank's stores share. It is made at the first write.
    public init(folder: URL, protection: any BankFolderProtecting) {
        self.folder = BankFolder(folder, protection: protection)
    }

    public func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        guard try folder.exists() else { return nil }
        switch WholeFile.kind(at: files) {
        case .folder: return try WholeFile.read(url(hash), limit: limit)
        case .absent: return nil
        case .other: throw BankDiskFailure.notAFolder
        }
    }

    public func save(_ bytes: Data, as hash: BankHash) async throws {
        try folder.prepare()
        switch WholeFile.kind(at: files) {
        case .folder: break
        case .absent: try BankFolder.make(files)
        case .other: throw BankDiskFailure.notAFolder
        }
        try WholeFile.write(bytes, to: url(hash))
    }

    public func keepOnly(_ hashes: Set<BankHash>) async throws {
        guard try folder.exists() else { return }
        switch WholeFile.kind(at: files) {
        case .absent: return
        case .other: try WholeFile.remove(files)
        case .folder:
            let kept = Set(hashes.map(Self.name))
            let others = try WholeFile.names(in: files).filter { !kept.contains($0) }
            guard !others.isEmpty else { return }
            var failure: BankDiskFailure?
            for name in others {
                do throws(BankDiskFailure) {
                    try WholeFile.remove(files.appendingPathComponent(name))
                } catch {
                    failure = error
                }
            }
            try WholeFile.synchronize(folder: files)
            if let failure { throw failure }
        }
    }

    private static func name(_ hash: BankHash) -> String { hash.hex + ".json" }
    private func url(_ hash: BankHash) -> URL { files.appendingPathComponent(Self.name(hash)) }
}
