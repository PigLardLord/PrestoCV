import Foundation
import PhraseBankDisk
import PhraseBankUpdates
import Synchronization
import Testing
import TradeCVs
import TradeCVsBundled

/// A stand-in for P-256, which Linux has no library for: a signature depends on every byte of the message and of the
/// key. SHA-256 is real, and no key here is one.
struct StandInSignatures: BankCryptography {
    func isOnCurve(_ publicKey: Data) -> Bool { true }
    func isValid(signature: Data, of message: Data, by publicKey: Data) -> Bool {
        signature == Self.sign(message, with: publicKey)
    }
    func sha256(_ bytes: Data) -> Data {
        let digits = Array(SHA256.hex(bytes).utf8).map { $0 < 0x3A ? $0 - 0x30 : $0 - 0x57 }
        return Data(stride(from: 0, to: 64, by: 2).map { digits[$0] << 4 | digits[$0 + 1] })
    }
    static func sign(_ message: Data, with publicKey: Data) -> Data {
        let once = Array(SHA256.hex(publicKey + message).utf8)
        return Data(once.prefix(64))
    }
}

/// A file of the bank with one trade, told apart by its text.
struct BankFixtureFile {
    let market: Market
    let bytes: Data
    var hash: String { SHA256.hex(bytes) }
    var entry: String {
        """
        {"market":"\(market.rawValue)","part":"curated","revision":1,"schema":1,"sha256":"\(hash)",\
        "bytes":\(bytes.count)}
        """
    }

    init(_ trade: String, market: Market = .italy, extra: String = "") {
        self.market = market
        bytes = Data("""
            {"schema":1,"market":"\(market.rawValue)","part":"curated","minimumBuild":1,
             "trades":[{"id":"\(trade)","names":{"shown":"Nome","aliases":[]},"occupations":[],"qualifications":[],
              "lines":["l1"]}],
             "lines":[{"id":"l1","section":"duty","texts":["Lavoro"],"source":"prestocv"}]\(extra)}
            """.utf8)
    }
}

/// The site and the floor in memory. A floor in the keychain is Apple's alone, and has its own tests.
final class BankFixtureSite: BankSite, BankFloorStore, BankClock {
    let manifest = Mutex<Data?>(nil)
    let files = Mutex<[String: Data]>([:])
    let requests = Mutex<[String]>([])
    let isOffline = Mutex(false)
    private let floor = Mutex<KeptBankFloor?>(nil)

    struct Offline: Error {}

    func rootMessage(epoch: Int, limit: Int) async throws -> Data? { try answer("root \(epoch)", nil) }
    func manifest(limit: Int) async throws -> Data? { try answer("manifest", manifest.withLock { $0 }) }
    func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        try answer("file \(hash.hex)", files.withLock { $0[hash.hex] })
    }
    private func answer(_ request: String, _ bytes: Data?) throws -> Data? {
        requests.withLock { $0.append(request) }
        if isOffline.withLock({ $0 }) { throw Offline() }
        return bytes
    }

    func load() async throws -> StoredBankFloor? { floor.withLock { $0 }.map { .kept($0) } }
    func save(_ next: KeptBankFloor) async throws { floor.withLock { $0 = next } }
    func now() -> Date { Date(timeIntervalSince1970: 1_800_000_000) }
}

/// A device with the bank's updates on, over real folders: the app's bundle and the store.
struct BankFixtureDevice {
    let base: URL
    let site = BankFixtureSite()
    let reader: PhraseBankReader
    let refresher: PhraseBankRefresher
    var store: URL { base.appendingPathComponent("PhraseBank", isDirectory: true) }

    /// The app ships `bundled` under a manifest at version 1; with none it ships no manifest.
    init(bundled: [BankFixtureFile]?) throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("bank-\(UUID().uuidString)")
        let bundle = base.appendingPathComponent("Bank", isDirectory: true)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        if let bundled {
            for file in bundled {
                try file.bytes.write(to: bundle.appendingPathComponent("\(file.market.rawValue).curated.json"))
            }
            try Self.manifest(version: 1, bundled).write(to: bundle.appendingPathComponent("manifest.json"))
        }
        let signatures = StandInSignatures()
        let baseline = BundledBankBaseline(banks: BundledPhraseBanks(root: bundle))
        let store = base.appendingPathComponent("PhraseBank", isDirectory: true)
        let protection = SystemBankFolderProtection()
        let files = DownloadedBankFiles(folder: store, protection: protection)
        let signing = try BankKey(publicKey: Self.signingKey, cryptography: signatures)
        let recovery = try BankKey(
            publicKey: Data([0x04] + [UInt8](repeating: 2, count: 64)), cryptography: signatures)
        let keeper = BankTrustKeeper(
            pins: BankPins(generation: 1, recoveryKey: recovery, epoch: 1, signingKey: signing),
            fileLimit: BundledPhraseBanks.fileLimit, baseline: baseline,
            states: BankStateFiles(folder: store, protection: protection), floors: site, site: site,
            cryptography: signatures)
        reader = PhraseBankReader(
            keeper: keeper, files: files, baseline: baseline, build: 7, cryptography: signatures)
        refresher = PhraseBankRefresher(
            keeper: keeper, site: site, files: files, records: BankRecordFile(folder: store, protection: protection),
            baseline: baseline, clock: site, build: 7, cryptography: signatures)
    }

    func publish(version: Int, _ files: [BankFixtureFile], signedBy key: Data = signingKey) {
        site.manifest.withLock { $0 = Self.manifest(version: version, files, signedBy: key) }
        site.files.withLock { served in for file in files { served[file.hash] = file.bytes } }
    }

    func remove() throws { try FileManager.default.removeItem(at: base) }

    static let signingKey = Data([0x04] + [UInt8](repeating: 1, count: 64))

    private static func manifest(version: Int, _ files: [BankFixtureFile], signedBy key: Data = signingKey) -> Data {
        let previous = version == 1 ? "null" : "\"\(String(repeating: "a", count: 64))\""
        let payload = """
            {"format":1,"epoch":1,"version":\(version),"previous":\(previous),\
            "source":"\(String(repeating: "a", count: 40))","files":[\(files.map(\.entry).joined(separator: ","))]}
            """
        let signature = StandInSignatures.sign(Data(("PrestoCV phrase bank v1\n" + payload).utf8), with: key)
        let quoted = payload.replacingOccurrences(of: "\"", with: "\\\"")
        return Data("""
            {"payload":"\(quoted)","key":"\(SHA256.hex(key).prefix(16))",\
            "signature":"\(signature.base64EncodedString())"}
            """.utf8)
    }
}
