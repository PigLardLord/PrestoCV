import Foundation
@testable import PhraseBankUpdates
import Testing
import TradeCVs

private let cryptography = StandInCryptography()

/// A small file of the bank, told apart by its text.
private func bankFile(
    _ text: String = "Preparazione dei piatti", market: String = "it-IT", part: String = "curated", build: Int = 7
) -> Data {
    Data("""
        {"schema":1,"market":"\(market)","part":"\(part)","minimumBuild":\(build),
         "trades":[{"id":"cook","names":{"shown":"Cuoco/a","aliases":[]},"occupations":[],"qualifications":[],
          "lines":["l1"]}],
         "lines":[{"id":"l1","section":"duty","texts":["\(text)"],"source":"prestocv"}]}
        """.utf8)
}

/// Holds the bytes of the files by revision, as a store on an actor does.
private actor HeldFiles {
    let held: [Int: Data]
    private(set) var asked: [Int] = []

    init(_ held: [Int: Data]) { self.held = held }

    func bytes(_ entry: BankEntry) -> Data? {
        asked.append(entry.revision)
        return held[entry.revision]
    }

    /// Made on this actor, so that the choice is called from one.
    func choice(_ entries: [BankEntry], build: Int) async -> BankFileChoice {
        await BankList(entries: entries).file(
            of: .curated, in: .italy, build: build, cryptography: cryptography
        ) { entry in await self.bytes(entry) }
    }
}

private func entry(
    _ bytes: Data, market: String = "it-IT", part: String = "curated", revision: Int = 1, schema: Int = 1
) -> BankEntry {
    BankEntry(
        market: market, part: part, revision: revision, schema: schema, hash: BankHash(of: bytes, by: cryptography),
        bytes: bytes.count)
}

@Suite("Phrase bank updates - a file and which one is used")
struct BankFileTests {
    @Test("The file its entry names is read, also when it asks for a newer build")
    func reads() throws {
        let bytes = bankFile(build: 99)
        #expect(try entry(bytes).file(from: bytes, cryptography: cryptography).minimumBuild == 99)
    }

    @Test("Bytes cut short, longer or changed are a file not received, whatever they hold")
    func notReceived() throws {
        let bytes = bankFile(), named = entry(bytes)
        for received in [Data(), bytes.dropLast(), bytes + [0x20], bankFile("Preparazione dei piattI")] {
            #expect(throws: BankFileRefusal.notReceived) { try named.file(from: received, cryptography: cryptography) }
        }
        let misnamed = BankEntry(
            market: "it-IT", part: "curated", revision: 1, schema: 1, hash: named.hash, bytes: bytes.count + 1)
        #expect(throws: BankFileRefusal.notReceived) { try misnamed.file(from: bytes, cryptography: cryptography) }
    }

    @Test("A file that matches its hash and breaks the bank's rules is refused by the reader")
    func unreadable() throws {
        let bytes = bankFile("Vedi www.example.com")
        let refusal = try #require(throws: BankFileRefusal.self) {
            try entry(bytes).file(from: bytes, cryptography: cryptography)
        }
        guard case .unreadable(let error) = refusal else {
            Issue.record("refused as \(refusal)")
            return
        }
        #expect(error.path == "lines[0].texts")
    }

    @Test("A file of another market, part or schema than its entry is refused")
    func otherEntry() throws {
        let bytes = bankFile()
        for named in [entry(bytes, market: "de-DE"), entry(bytes, part: "open"), entry(bytes, schema: 2)] {
            #expect(throws: BankFileRefusal.otherEntry) { try named.file(from: bytes, cryptography: cryptography) }
        }
    }

    // MARK: Which file is used

    /// The revision used of the Italian curated part, the revisions refused and those asked for.
    private func choice(
        _ entries: [BankEntry], held: [Int: Data], build: Int = 7
    ) async -> (used: Int?, refused: [Int: BankFileRefusal], asked: [Int]) {
        let files = HeldFiles(held)
        let choice = await files.choice(entries, build: build)
        let refused = choice.refused.map { ($0.entry.revision, $0.refusal) }
        return (choice.used?.entry.revision, Dictionary(uniqueKeysWithValues: refused), await files.asked)
    }

    @Test("The newest usable file is used; one missing, set aside or for a newer build gives way to the next")
    func newestUsable() async {
        let new = bankFile("Nuova", build: 9), old = bankFile("Vecchia")
        let entries = [entry(new, revision: 2), entry(old, revision: 1)]
        let held = [2: new, 1: old]
        let newest = await choice(entries, held: held, build: 9)
        #expect(newest.used == 2)
        #expect(newest.asked == [2])
        let waiting = await choice(entries, held: held, build: 8)
        #expect(waiting.used == 1)
        #expect(waiting.refused.isEmpty)
        #expect(await choice(entries, held: [1: old], build: 9).used == 1)
        #expect(await choice(entries, held: held, build: 6).used == nil)
        #expect(await choice(entries, held: [:]).used == nil)
    }

    @Test("Bytes the store gives are checked against their entry, and a refused file gives way to the next")
    func checksWhatIsHeld() async {
        let new = bankFile("Nuova"), old = bankFile("Vecchia"), open = bankFile(part: "open")
        let entries = [entry(open, revision: 3), entry(new, revision: 2), entry(old, revision: 1)]
        let choice = await choice(entries, held: [3: open, 2: old, 1: old])
        #expect(choice.used == 1)
        #expect(choice.refused == [3: .otherEntry, 2: .notReceived])
        #expect(await self.choice(entries, held: [2: old, 1: new]).used == nil)
    }

    @Test("Only an entry of the list is asked for: never an older download, another part, market or schema")
    func onlyListed() async {
        let listed = bankFile("Nuova"), dropped = bankFile("Vecchia")
        let entries = [
            entry(listed, revision: 9, schema: 2), entry(listed, part: "open", revision: 8),
            entry(listed, market: "de-DE", revision: 7), entry(listed, part: "extra", revision: 6),
            entry(listed, revision: 5),
        ]
        let choice = await choice(entries, held: [1: dropped])
        #expect(choice.used == nil)
        #expect(choice.asked == [5])
    }
}
