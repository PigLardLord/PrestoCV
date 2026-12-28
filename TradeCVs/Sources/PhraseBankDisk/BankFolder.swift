import Foundation

// MARK: - What the system does for the folder

/// Keeps the bank's folder out of the backup and its files closed until the first unlock after a start.
public protocol BankFolderProtecting: Sendable {
    /// Applies the protection to a folder that exists, and checks it took. Throws when it cannot be sure.
    func protect(_ folder: URL) throws
}

/// The protection the system gives (ADR 0048, section 6): exclusion from the backup and, on iOS,
/// `completeUntilFirstUserAuthentication`, which what is made in the folder takes from it. Nothing on a platform that
/// has neither.
public struct SystemBankFolderProtection: BankFolderProtecting {
    public init() {}

    public func protect(_ folder: URL) throws {
        #if canImport(Darwin)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var excluded = folder
        try excluded.setResourceValues(values)
        // From a new URL: the one that set the value may give back what it keeps, and not what the disk has.
        let fresh = URL(fileURLWithPath: folder.path, isDirectory: true)
        guard try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true else {
            throw BankDiskFailure.folderNotPrepared
        }
        #if os(iOS)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: folder.path)
        #endif
        #endif
    }
}

// MARK: - The bank's folder

/// The folder of the bank's stores, `<Application Support>/…`, away from the CVs. A store makes it at its first write,
/// and protects it before the first write of each launch, also when it is there: a process that ended between making it
/// and protecting it must not leave it in the backup. A link in place of it is never gone through.
struct BankFolder {
    let url: URL
    private let protection: any BankFolderProtecting
    private var isProtected = false

    init(_ url: URL, protection: any BankFolderProtecting) {
        self.url = url
        self.protection = protection
    }

    /// Whether the folder is there.
    func exists() throws(BankDiskFailure) -> Bool {
        switch WholeFile.kind(at: url) {
        case .folder: return true
        case .absent: return false
        case .other: throw .notAFolder
        }
    }

    /// Makes the folder ready for a write.
    mutating func prepare() throws(BankDiskFailure) {
        if try !exists() {
            isProtected = false
            try Self.make(url)
        }
        guard !isProtected else { return }
        do {
            try protection.protect(url)
        } catch {
            throw .folderNotPrepared
        }
        isProtected = true
    }

    /// Makes a folder, with those above it that are missing, and checks what is there then.
    static func make(_ url: URL) throws(BankDiskFailure) {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw .folderNotPrepared
        }
        guard WholeFile.kind(at: url) == .folder else { throw .notAFolder }
    }
}
