import Foundation
import TradeCVs

// MARK: - The bundled files of the phrase bank

/// The files of the phrase bank that ship with the app (ADR 0048), read from the resource folder `Bank`, with no
/// network: one `<market>.<part>.json` per market and part. The reading is off the main actor (R19). A file larger than
/// the limit is refused unparsed; one that cannot be read is a typed error that names it, and the market's other files
/// are still given. Until the signed manifest takes its place (#868), `approved.json` beside them lists the files the
/// owner approved, which the tests hold them to.
public struct BundledPhraseBanks: Sendable {
    /// The most bytes a bundled file may have: 1 MiB. The first one, Italy's curated part, has 232,090.
    public static let fileLimit = 1_048_576

    /// The folder of the files.
    public let root: URL

    /// The files of the app's own bundle.
    public init() {
        // The fallback is the path the folder would have, as for the forms, so that a missing resource never traps
        root = Bundle.module.url(forResource: "Bank", withExtension: nil)
            ?? Bundle.module.bundleURL.appendingPathComponent("Bank")
    }

    /// The files of a folder laid out the same way: the tests' fixtures.
    public init(root: URL) {
        self.root = root
    }

    /// The bytes of a market's part as they are, within the limit; nil when the app ships none.
    @concurrent
    public func data(of part: PhraseBankFile.Part, in market: Market) async throws(BundledBankError) -> Data? {
        try bytes(of: part, in: market)
    }

    /// The files of a market, the curated part before the open one, and the ones that could not be read.
    @concurrent
    public func files(of market: Market) async -> BundledBankFiles {
        var files: [PhraseBankFile] = []
        var unreadable: [BundledBankError] = []
        for part in PhraseBankFile.Part.allCases {
            do throws(BundledBankError) {
                guard let bytes = try bytes(of: part, in: market) else { continue }
                files.append(try Self.decoded(bytes, part: part, market: market))
            } catch {
                // A folder that is not there is the same fault for every part: said once
                if !unreadable.contains(error) { unreadable.append(error) }
            }
        }
        return BundledBankFiles(files: files, unreadable: unreadable)
    }

    /// The names of everything in the folder but Finder's own file, sorted: what the checks hold to the approved list.
    @concurrent
    public func names() async throws(BundledBankError) -> [String] {
        try checkRoot()
        do {
            // Finder writes `.DS_Store` in any folder it shows on a Mac, and Xcode does not copy it
            return try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0 != ".DS_Store" }.sorted()
        } catch {
            throw BundledBankError(file: root.lastPathComponent, reason: .unreadable(Self.code(of: error)))
        }
    }

    /// The name of a market's part in the folder, such as `it-IT.curated.json`.
    public static func name(of part: PhraseBankFile.Part, in market: Market) -> String {
        market.rawValue + "." + part.rawValue + ".json"
    }

    /// Throws when the folder is not there: a bundle that lost it is a fault, never an app that ships no file.
    func checkRoot() throws(BundledBankError) {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw BundledBankError(file: root.lastPathComponent, reason: .unreadable("no such folder"))
        }
    }

    /// The error's domain and code, which hold no path.
    private static func code(of error: any Error) -> String {
        let error = error as NSError
        return error.domain + " " + String(error.code)
    }

    /// The bytes of a market's part, refused when it is over the limit; nil when the app ships none.
    func bytes(of part: PhraseBankFile.Part, in market: Market) throws(BundledBankError) -> Data? {
        let name = Self.name(of: part, in: market)
        guard let bytes = try bytes(named: name, limit: Self.fileLimit) else { return nil }
        guard bytes.count <= Self.fileLimit else { throw BundledBankError(file: name, reason: .tooLarge) }
        return bytes
    }

    /// At most `limit` bytes and one more of a file of the folder: the one past the limit says that the file is larger,
    /// without taking it whole. Nil when there is no such file.
    func bytes(named name: String, limit: Int) throws(BundledBankError) -> Data? {
        try checkRoot()
        let url = root.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let file = try FileHandle(forReadingFrom: url)
            defer { file.closeFile() }
            return try file.read(upToCount: limit + 1) ?? Data()
        } catch {
            throw BundledBankError(file: name, reason: .unreadable(Self.code(of: error)))
        }
    }

    private static func decoded(
        _ bytes: Data, part: PhraseBankFile.Part, market: Market
    ) throws(BundledBankError) -> PhraseBankFile {
        let name = name(of: part, in: market)
        let file: PhraseBankFile
        do {
            file = try PhraseBankFile.decoded(from: bytes)
        } catch {
            throw BundledBankError(file: name, reason: .invalid(error))
        }
        guard file.market == market else {
            throw BundledBankError(file: name, reason: .wrongMarket(found: file.market))
        }
        guard file.part == part else { throw BundledBankError(file: name, reason: .wrongPart(found: file.part)) }
        return file
    }
}

// MARK: - What it gives

/// The bundled files of a market, and the ones that could not be read, each named.
public struct BundledBankFiles: Sendable, Equatable {
    public let files: [PhraseBankFile]
    public let unreadable: [BundledBankError]

    public init(files: [PhraseBankFile], unreadable: [BundledBankError]) {
        self.files = files
        self.unreadable = unreadable
    }
}

/// A bundled file of the phrase bank that cannot be used, by its name, or the folder itself.
public struct BundledBankError: Error, Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        /// The file or the folder cannot be read; the system's code, or `no such folder`.
        case unreadable(String)
        /// The file has more bytes than `BundledPhraseBanks.fileLimit`.
        case tooLarge
        /// The file is not one of this version's schema, as `PhraseBankFile.decoded(from:)` reads it.
        case invalid(FormError)
        /// The file is of another market than its name says.
        case wrongMarket(found: Market)
        /// The file is of another part than its name says.
        case wrongPart(found: PhraseBankFile.Part)
    }

    public let file: String
    public let reason: Reason

    public init(file: String, reason: Reason) {
        self.file = file
        self.reason = reason
    }
}
