#if DEBUG
import CryptoKit
import DiagnosticLoggingTestSupport
import Foundation
import PhraseBankSite
import PhraseBankUpdates
import PrestoCVPresentation
import Synchronization
import Testing
import TradeCVs
@testable import PrestoCVComposition

/// The keys of one test, made in its memory and never kept.
private struct BankTestKeys {
    private let signing = P256.Signing.PrivateKey()
    private let recovery = P256.Signing.PrivateKey()

    func pins() throws -> BankPins {
        let cryptography = CryptoKitBankCryptography()
        return BankPins(
            generation: 1,
            recoveryKey: try BankKey(publicKey: recovery.publicKey.x963Representation, cryptography: cryptography),
            epoch: 1,
            signingKey: try BankKey(publicKey: signing.publicKey.x963Representation, cryptography: cryptography))
    }

    /// A signed manifest whose one file is `file`, Italy's curated part.
    func manifest(version: Int, _ file: Data) throws -> Data {
        let previous = version == 1 ? "null" : "\"\(String(repeating: "a", count: 64))\""
        let entry = """
            {"market":"it-IT","part":"curated","revision":\(version),"schema":1,"sha256":"\(Self.hash(file))",\
            "bytes":\(file.count)}
            """
        let payload = """
            {"format":1,"epoch":1,"version":\(version),"previous":\(previous),\
            "source":"\(String(repeating: "a", count: 40))","files":[\(entry)]}
            """
        let signature = try signing.signature(for: Data(("PrestoCV phrase bank v1\n" + payload).utf8))
        let key = Self.hash(signing.publicKey.x963Representation).prefix(16)
        let quoted = payload.replacingOccurrences(of: "\"", with: "\\\"")
        return Data("""
            {"payload":"\(quoted)","key":"\(key)","signature":"\(signature.rawRepresentation.base64EncodedString())"}
            """.utf8)
    }

    static func hash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String($0 >> 4, radix: 16) + String($0 & 15, radix: 16) }.joined()
    }

    /// A file of Italy's bank with one trade.
    static func file(_ trade: String, named name: String) -> Data {
        Data("""
            {"schema":1,"market":"it-IT","part":"curated","minimumBuild":1,
             "trades":[{"id":"\(trade)","names":{"shown":"\(name)","aliases":[]},"occupations":[],"qualifications":[],
              "lines":["l1"]}],
             "lines":[{"id":"l1","section":"duty","texts":["Lavoro"],"source":"prestocv"}]}
            """.utf8)
    }
}

/// The site, which notes what it is asked for.
private final class BankTestSite: BankSite {
    let signed: Data
    let published: Data
    let requests = Mutex<[String]>([])

    init(signed: Data, published: Data) {
        self.signed = signed
        self.published = published
    }

    private func note(_ request: String) { requests.withLock { $0.append(request) } }

    func rootMessage(epoch: Int, limit: Int) async throws -> Data? {
        note("root \(epoch)")
        return nil
    }

    func manifest(limit: Int) async throws -> Data? {
        note("manifest")
        return signed
    }

    func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        note("file \(hash.hex)")
        return hash.hex == BankTestKeys.hash(published) ? published : nil
    }
}

/// What ships with the app.
private struct BankTestBundle: BankBaseline {
    let signed: Data
    let shipped: Data
    func manifest() async throws -> Data { signed }
    func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        hash.hex == BankTestKeys.hash(shipped) ? shipped : nil
    }
}

/// The floor in memory, so that no test touches the keychain.
private final class BankTestFloor: BankFloorStore {
    let kept = Mutex<KeptBankFloor?>(nil)
    func load() async throws -> StoredBankFloor? { kept.withLock { $0 }.map { .kept($0) } }
    func save(_ floor: KeptBankFloor) async throws { kept.withLock { $0 = floor } }
}

/// The updates of the phrase bank (#868, ADR 0048), from the composition a launch makes to the chat's search: off as
/// the app ships, and on with keys of the test's own. Debug builds only, as the composition offers the coach there
/// without a store's answer.
@MainActor
@Suite("The phrase bank's updates in the composition")
struct BankUpdatesTests {
    /// The app ships a cook and the site publishes a baker.
    private let shipped = BankTestKeys.file("cook", named: "Cuoco")
    private let published = BankTestKeys.file("baker", named: "Panettiere")
    private let site: BankTestSite
    private let updates: BankUpdates

    init() throws {
        let keys = BankTestKeys()
        site = BankTestSite(signed: try keys.manifest(version: 2, published), published: published)
        updates = BankUpdates(
            pins: try keys.pins(), cryptography: CryptoKitBankCryptography(), site: site, floors: BankTestFloor(),
            baseline: BankTestBundle(signed: try keys.manifest(version: 1, shipped), shipped: shipped))
    }

    private var requests: [String] { site.requests.withLock { $0 } }

    /// A composition on a phone set to Italy.
    private func compose(
        _ updates: BankUpdates?, _ body: (Composition, AppPaths) async throws -> Void
    ) async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let counter = CompositionTests.CompileCounter()
        let composition = try CompositionTests.ready(await Composition.make(CompositionTests.inputs(
            paths, compileRules: CompositionTests.counting(counter), gate: .debug, appLanguage: .preferred(["it"]),
            region: "IT", makePhraseBanks: Composition.bundledPhraseBanks(logger:), bankUpdates: updates)))
        try await body(composition, paths)
    }

    private func shell(of composition: Composition) -> ShellNavigationModel {
        let screens = composition.screens
        return screens.makeShell(
            list: screens.makeCVList(untitled: "", barUntitled: "", barNewCV: "", numbered: { title, _ in title }),
            firstRun: screens.makeFirstRun(), copyTitle: { $0 }, fileNamePattern: { _ in "%@" },
            coachWords: { key, _ in key }, languageComesBefore: { $0.tag < $1.tag }, support: supportStub)
    }

    /// The search of a new chat in the first language offered, the app's, once it has read the bank.
    private func search(of chat: CoachChatViewModel) async throws -> TradeSearchViewModel {
        await chat.load()
        #expect(chat.status == .choosingLanguage)
        chat.pick(try #require(chat.languages.first))
        let search = try #require(chat.trades)
        while search.state == .reading { await Task.yield() }
        return search
    }

    /// Types these words, again and again as a person would, until the search answers so. False when it never does.
    private func typing(
        _ words: String, in search: TradeSearchViewModel, comesTo state: TradeSearchState
    ) async throws -> Bool {
        for _ in 0..<2_000 {
            search.query = ""
            search.query = words
            try await Task.sleep(for: .milliseconds(2))
            if search.state == state { return true }
        }
        return false
    }

    /// Waits until the store's folder holds the file the site published.
    private func waitForTheDownload(in paths: AppPaths) async throws {
        let file = paths.phraseBank.appendingPathComponent("Files/\(BankTestKeys.hash(published)).json")
        for _ in 0..<5_000 where !FileManager.default.fileExists(atPath: file.path) {
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(FileManager.default.fileExists(atPath: file.path), "The published file came: \(requests)")
    }

    /// The app has no key, so nothing may turn the updates on. When the owner has made the keys, `BankUpdates.shipped`
    /// gives `onDevice(pins:site:)`, in the same change as the signed `manifest.json` of the bundle. This test then
    /// checks that the shipped pins verify that manifest, and that the shipped composition has a bank with updates.
    @Test("The app as it ships has no pins, so its bank has no updates")
    func shippedWithoutPins() {
        #expect(BankUpdates.shipped == nil)
    }

    @Test("Without pins the coach reads the bundled files, and there is no folder and nothing else to erase")
    func off() async throws {
        try await compose(nil) { composition, paths in
            #expect(composition.updatedBank == nil)
            let shell = shell(of: composition)
            shell.showCoach()
            let chat = try #require(shell.coach)
            let search = try await search(of: chat)
            #expect(search.rows.count == 16)
            #expect(try await composition.eraseEverything() == .erased(0))
            #expect(!FileManager.default.fileExists(atPath: paths.phraseBank.path))
        }
    }

    @Test("With pins nothing is asked or written before the coach starts")
    func nothingBeforeTheCoach() async throws {
        try await compose(updates) { composition, paths in
            let shell = shell(of: composition)
            shell.sceneChanged(isActive: true)
            await shell.readReminder()
            #expect(requests.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: paths.phraseBank.path))
        }
    }

    @Test("A start of the coach shows the bundled lines at once, and the next search finds the ones that came")
    func refreshed() async throws {
        try await compose(updates) { composition, paths in
            let shell = shell(of: composition)
            shell.showCoach()
            let chat = try #require(shell.coach)
            let search = try await search(of: chat)
            #expect(search.state == .common)
            try await waitForTheDownload(in: paths)
            let finds = try await typing("panettiere", in: search, comesTo: .found)
            #expect(finds)
            #expect(search.rows.map(\.name) == ["Panettiere"])
            let isGone = try await typing("cuoco", in: search, comesTo: .noMatch)
            #expect(isGone, "The signed list no longer names the bundled file")
            // Whole markets and whole files: the person's words and trades are in no request
            #expect(requests == ["root 2", "manifest", "file \(BankTestKeys.hash(published))"])
        }
    }

    @Test("Erase everything removes what the updates downloaded")
    func erase() async throws {
        try await compose(updates) { composition, paths in
            let bank = try #require(composition.updatedBank)
            await bank.updates.refresh([.italy])
            try await waitForTheDownload(in: paths)

            #expect(try await composition.eraseEverything() == .erased(0))

            let left = try FileManager.default.subpathsOfDirectory(atPath: paths.phraseBank.path)
            #expect(!left.contains { $0.hasSuffix("\(BankTestKeys.hash(published)).json") }, "\(left)")
            #expect(!left.contains("refresh.json"), "\(left)")
        }
    }

    @Test("The device's adapters take the pins with an https address alone")
    func onDevice() throws {
        let made = BankUpdates.onDevice(pins: updates.pins, site: try #require(URL(string: "https://bank.example")))
        #expect(made?.pins == updates.pins)
        #expect(BankUpdates.onDevice(pins: updates.pins, site: try #require(URL(string: "http://bank.example"))) == nil)
    }
}
#endif
