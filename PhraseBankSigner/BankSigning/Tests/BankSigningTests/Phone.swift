import BankSigning
import Foundation
import PhraseBankUpdates
import Synchronization
import TradeCVs

// MARK: - Cryptography in memory

/// A stand-in for P-256 and SHA-256, which Foundation has not on Linux: a signature and a hash depend on every byte.
/// `Tools/PhraseBankTool` tests the same rules with the real ones.
struct StandInCryptography: BankCryptography {
    func isOnCurve(_ publicKey: Data) -> Bool { publicKey.last != 0xFF }
    func isValid(signature: Data, of message: Data, by publicKey: Data) -> Bool {
        signature == Self.sign(message, with: publicKey)
    }
    func sha256(_ bytes: Data) -> Data { Self.digest(bytes, count: 32) }

    static func sign(_ message: Data, with publicKey: Data) -> Data { digest(publicKey + message, count: 64) }

    private static func digest(_ bytes: Data, count: Int) -> Data {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in bytes { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return Data((0..<count).map { index in
            hash = (hash ^ UInt64(index)) &* 0x100_0000_01b3
            return UInt8(truncatingIfNeeded: hash >> 32)
        })
    }
}

let cryptography = StandInCryptography()

/// The public half of a key of the tests, told apart by its number.
func publicKey(_ number: UInt8) -> Data { Data([0x04] + [UInt8](repeating: number, count: 64)) }
func key(_ number: UInt8) throws -> BankKey { try BankKey(publicKey: publicKey(number), cryptography: cryptography) }

// MARK: - The phone in memory

/// What a phone has under the desk, in the memory of one test. It keeps its state while desks come and go, as a phone
/// does while the app is stopped and opened again.
final class Phone: KeyCustody, KeyRecordItem, SignedFiles, SampleDraw {
    struct Stopped: Error {}

    /// What goes wrong at a write, counted from 1 over the files and the item together.
    enum Fault: Equatable {
        /// The write is not done.
        case lost(Int)
        /// The write is done, and says that it is not.
        case doneAndDenied(Int)
        /// The write is not done, and says that it is.
        case ignored(Int)
    }

    private struct State {
        var item: Data?
        var files: [BankHash: Data] = [:]
        var lastKey: UInt8 = 0
        var reasons: [String] = []
        var custodyFailure: KeyCustodyFailure?
        var signsWrongly = false
        var isUnreadable = false
        var fault: Fault?
        var log: [String] = []
        var writes = 0
        var isHolding = false
        var held: CheckedContinuation<Void, Never>?
        var arrival: CheckedContinuation<Void, Never>?
    }

    private let state = Mutex(State())

    func desk(_ recovery: RecoveryPin? = try? Phone.pin()) -> SigningDesk {
        SigningDesk(
            recovery: recovery, cryptography: cryptography, custody: self, item: self, files: self, draw: self)
    }

    static func pin(generation: Int = 1, _ number: UInt8 = 200) throws -> RecoveryPin {
        try RecoveryPin(generation: generation, publicKey: publicKey(number), cryptography: cryptography)
    }

    // MARK: The ports

    func makeKey() async throws -> MadeKey {
        try state.withLock { state in
            if let failure = state.custodyFailure { throw failure }
            state.lastKey += 1
            state.log.append("key \(state.lastKey)")
            return MadeKey(privateKey: Data([state.lastKey]), publicKey: publicKey(state.lastKey))
        }
    }

    func signature(of message: Data, by privateKey: Data, reason: String) async throws -> Data {
        await waitIfHeld()
        return try state.withLock { state in
            state.reasons.append(reason)
            if let failure = state.custodyFailure { throw failure }
            state.log.append("signature")
            let number = state.signsWrongly ? 99 : privateKey.first ?? 0
            return StandInCryptography.sign(message, with: publicKey(number))
        }
    }

    func load() async throws -> Data? {
        try state.withLock { state in
            if state.isUnreadable { throw Stopped() }
            return state.item
        }
    }

    func save(_ bytes: Data) async throws { try write("item") { $0.item = bytes } }

    func bytes(of name: BankHash, limit: Int) async throws -> Data? {
        state.withLock { $0.files[name].map { Data($0.prefix(limit + 1)) } }
    }

    func write(_ bytes: Data, as name: BankHash) async throws { try write("file") { $0.files[name] = bytes } }

    func removeAll(but names: Set<BankHash>) async throws {
        state.withLock { $0.files = $0.files.filter { names.contains($0.key) } }
    }

    /// The last first, so that a sample is told from the order of the file.
    func order(of count: Int) -> [Int] { Array((0..<count).reversed()) }

    private func write(_ name: String, _ change: (inout State) -> Void) throws {
        try state.withLock { state in
            state.writes += 1
            if state.fault == .lost(state.writes) { throw Stopped() }
            if state.fault == .ignored(state.writes) { return }
            change(&state)
            state.log.append(name)
            if state.fault == .doneAndDenied(state.writes) { throw Stopped() }
        }
    }

    // MARK: What a test sees and does

    var item: Data? { state.withLock { $0.item } }
    var files: [BankHash: Data] { state.withLock { $0.files } }
    var reasons: [String] { state.withLock { $0.reasons } }
    var log: [String] { state.withLock { $0.log } }
    func put(_ bytes: Data?) { state.withLock { $0.item = bytes } }
    func put(_ bytes: Data?, as name: BankHash) { state.withLock { $0.files[name] = bytes } }
    func fail(_ failure: KeyCustodyFailure?) { state.withLock { $0.custodyFailure = failure } }
    func signWrongly() { state.withLock { $0.signsWrongly = true } }
    func setUnreadable(_ isUnreadable: Bool) { state.withLock { $0.isUnreadable = isUnreadable } }
    func clearLog() { state.withLock { $0.log = [] } }

    /// The fault of a write to come, counted from here.
    func fault(_ fault: Fault?) {
        state.withLock { state in
            state.writes = 0
            state.fault = fault
        }
    }

    // MARK: A face check that lasts

    /// Makes the next face check, and no other, last until `letGo()`.
    func hold() { state.withLock { $0.isHolding = true } }

    private func waitIfHeld() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumed: [CheckedContinuation<Void, Never>] = state.withLock { state in
                guard state.isHolding else { return [continuation] }
                state.isHolding = false
                state.held = continuation
                let arrival = state.arrival
                state.arrival = nil
                return arrival.map { [$0] } ?? []
            }
            for one in resumed { one.resume() }
        }
    }

    /// Returns once a face check is on the screen.
    func faceCheck() async {
        await withCheckedContinuation { continuation in
            let isThere = state.withLock { state in
                if state.held == nil { state.arrival = continuation }
                return state.held != nil
            }
            if isThere { continuation.resume() }
        }
    }

    func letGo() {
        let held = state.withLock { state in
            defer { state.held = nil }
            return state.held
        }
        held?.resume()
    }
}

// MARK: - What the tool and the paper key make

/// Root messages, files of the bank and signing files.
enum Made {
    static func root(
        _ action: RootMessageContent.Action, epoch: Int, by recovery: UInt8 = 200
    ) throws -> Data {
        let content = try RootMessageContent(epoch: epoch, action: action, cryptography: cryptography)
        let message = try UnsignedBankMessage(content.payload, as: .rootMessage)
        return try message.envelope(
            signature: StandInCryptography.sign(message.signedBytes, with: publicKey(recovery)), by: try key(recovery),
            cryptography: cryptography)
    }

    /// A file of the bank with one trade and a line for each pair of an id and its words.
    static func file(
        _ lines: KeyValuePairs<String, String>, part: String = "curated", trade: String = "cook"
    ) throws -> PhraseBankFile {
        let ids = lines.map { "\"\($0.key)\"" }.joined(separator: ",")
        let table = lines.map {
            #"{"id":"\#($0.key)","section":"duty","texts":["\#($0.value)"],"source":"prestocv"}"#
        }.joined(separator: ",")
        return try PhraseBankFile.decoded(from: Data("""
            {"schema":1,"market":"it-IT","part":"\(part)","minimumBuild":1,"trades":[{"id":"\(trade)",\
            "names":{"shown":"Cuoco/a","aliases":["chef"]},"occupations":[],"qualifications":[],"lines":[\(ids)]}],\
            "lines":[\(table)]}
            """.utf8))
    }

    static func entry(_ file: PhraseBankFile, revision: Int) -> BankEntry {
        let bytes = file.written()
        return BankEntry(
            market: file.market.rawValue, part: file.part.rawValue, revision: revision, schema: 1,
            hash: BankHash(of: bytes, by: cryptography), bytes: bytes.count)
    }

    static func manifest(
        epoch: Int = 1, version: Int = 1, previous: BankHash? = nil, _ files: [BankEntry]
    ) throws -> BankManifestContent {
        try BankManifestContent(
            epoch: epoch, version: version, previous: previous, source: String(repeating: "a", count: 40), files: files)
    }

    /// The signing file as it is written, with these files in it, whatever it should have.
    static func signing(_ manifest: BankManifestContent, with files: [(BankHash, Data)]) -> Data {
        let contents = files.map { #"{"sha256":"\#($0.0.hex)","content":"\#($0.1.base64EncodedString())"}"# }
        return Data((#"{"format":1,"payload":"# + BankJSON.string(manifest.payload) + #","files":["#
            + contents.joined(separator: ",") + "]}").utf8)
    }

    /// The signing file of a list, the newest first in each part, after the last signed set, as the tool makes it.
    static func next(_ files: [(PhraseBankFile, Int)], after last: SignedSet? = nil, epoch: Int = 1) throws -> Data {
        let entries = files.map { entry($0.0, revision: $0.1) }
        let manifest = try manifest(
            epoch: epoch, version: (last?.manifest.version ?? 0) + 1, previous: last?.manifest.fingerprint, entries)
        let bytes = Dictionary(uniqueKeysWithValues: zip(entries.map(\.hash), files.map { $0.0.written() }))
        return try SigningFile(of: manifest, after: last?.manifest, cryptography: cryptography) { bytes[$0.hash] }
            .written()
    }
}

extension Phone {
    /// A desk whose key is made and named at epoch 1.
    static func ready() async throws -> (phone: Phone, desk: SigningDesk) {
        let phone = Phone(), desk = phone.desk()
        _ = try await desk.makeKey(replacing: nil)
        _ = try await desk.importRootMessage(try Made.root(.key(try key(1)), epoch: 1))
        return (phone, desk)
    }
}

extension SigningDesk {
    func publish(_ files: [(PhraseBankFile, Int)], after last: SignedSet? = nil) async throws -> SignedSet {
        try await sign(try await review(try Made.next(files, after: last)), reason: "test")
    }

    /// The last signed set of a key that may sign.
    func last() async throws -> SignedSet? {
        guard case .ready(_, _, let last) = try await standing() else { throw DeskRefusal.notReady }
        return last
    }
}
