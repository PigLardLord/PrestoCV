import Foundation
import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach

/// The app reads the ready lines it ships from its bundle: one file per market and part (ADR 0048).
@Suite("The bundled files of the phrase bank")
struct BundledPhraseBanksTests {
    /// A file with one trade and one line.
    static func json(market: String = "it-IT", part: String = "curated", extra: String = "") -> Data {
        Data("""
            {"schema": 1, "market": "\(market)", "part": "\(part)", "minimumBuild": 1,
             "trades": [{"id": "cook", "names": {"shown": "Cuoco", "aliases": []}, "occupations": [],
                         "qualifications": [], "lines": ["cook.1"]}],
             "lines": [{"id": "cook.1", "section": "duty", "texts": ["Preparazione dei piatti."],
                        "source": "prestocv"}]\(extra)}
            """.utf8)
    }

    @Test("A market gives its curated file before its open one, and another market gives none")
    func filesOfAMarket() async throws {
        let folder = try FormsFolder()
            .write("it-IT.open.json", Self.json(part: "open")).write("it-IT.curated.json", Self.json())
        let banks = BundledPhraseBanks(root: folder.root)
        let italian = await banks.files(of: .italy)
        #expect(italian.files.map(\.part) == [.curated, .open])
        #expect(italian.files.allSatisfy { $0.market == .italy })
        #expect(italian.unreadable.isEmpty)
        #expect(await banks.files(of: .france) == BundledBankFiles(files: [], unreadable: []))
    }

    @Test("The bytes of a file are given as they are, and a part the app does not ship is nil")
    func bytes() async throws {
        let folder = try FormsFolder().write("it-IT.curated.json", "any bytes\n")
        let banks = BundledPhraseBanks(root: folder.root)
        #expect(try await banks.data(of: .curated, in: .italy) == Data("any bytes\n".utf8))
        #expect(try await banks.data(of: .open, in: .italy) == nil)
        #expect(try await banks.data(of: .curated, in: .france) == nil)
    }

    @Test("A file at the limit is read, and one byte more is refused before it is parsed")
    func limit() async throws {
        #expect(BundledPhraseBanks.fileLimit == 1_048_576)
        let json = Self.json()
        let full = json + Data(repeating: UInt8(ascii: " "), count: BundledPhraseBanks.fileLimit - json.count)
        let folder = try FormsFolder().write("it-IT.curated.json", full).write("it-IT.open.json", full + Data(" ".utf8))
        let banks = BundledPhraseBanks(root: folder.root)
        let tooLarge = BundledBankError(file: "it-IT.open.json", reason: .tooLarge)
        let listing = await banks.files(of: .italy)
        #expect(listing.files.map(\.part) == [.curated])
        #expect(listing.unreadable == [tooLarge])
        await #expect(throws: tooLarge) { try await banks.data(of: .open, in: .italy) }
    }

    @Test("A file that is not a bank's, or not the one its name says, is named with its reason; the other is given")
    func refusals() async throws {
        let refused: [(data: Data, reason: (BundledBankError.Reason) -> Bool)] = [
            (Data("{".utf8), { if case .invalid = $0 { true } else { false } }),
            (Self.json(part: "open", extra: #", "unknown": 1"#), { if case .invalid = $0 { true } else { false } }),
            (Self.json(market: "fr-FR", part: "open"), { $0 == .wrongMarket(found: .france) }),
            (Self.json(), { $0 == .wrongPart(found: .curated) }),
        ]
        for (data, reason) in refused {
            let folder = try FormsFolder().write("it-IT.curated.json", Self.json()).write("it-IT.open.json", data)
            let listing = await BundledPhraseBanks(root: folder.root).files(of: .italy)
            #expect(listing.files.map(\.part) == [.curated])
            #expect(listing.unreadable.map(\.file) == ["it-IT.open.json"])
            #expect(listing.unreadable.allSatisfy { reason($0.reason) }, "\(listing.unreadable)")
        }
    }

    @Test("A folder named as a file cannot be read, and is reported")
    func notAFile() async throws {
        let folder = try FormsFolder().write("it-IT.curated.json/inside.json", Self.json())
        let listing = await BundledPhraseBanks(root: folder.root).files(of: .italy)
        #expect(listing.files.isEmpty)
        #expect(listing.unreadable.map(\.file) == ["it-IT.curated.json"])
    }

    @Test("The names in the folder are all listed but Finder's own file")
    func names() async throws {
        let folder = try FormsFolder().write("it-IT.curated.json", "").write(".DS_Store", "").write("notes.txt", "")
        #expect(try await BundledPhraseBanks(root: folder.root).names() == ["it-IT.curated.json", "notes.txt"])
    }

    @Test("A folder that is not there is an error, never a market with no file")
    func missingFolder() async throws {
        let folder = try FormsFolder()
        let banks = BundledPhraseBanks(root: folder.root.appendingPathComponent("Bank"))
        let missing = BundledBankError(file: "Bank", reason: .unreadable("no such folder"))
        #expect(await banks.files(of: .italy) == BundledBankFiles(files: [], unreadable: [missing]))
        await #expect(throws: missing) { try await banks.data(of: .curated, in: .italy) }
        await #expect(throws: missing) { try await banks.names() }
    }
}

/// A file of the bank ships only after the owner has approved it: `Bank/approved.json` holds its SHA-256 until the
/// signed manifest of ADR 0048 takes the list's place (#868).
@Suite("The bundled files of the phrase bank the app ships")
struct ApprovedBankTests {
    let banks = BundledPhraseBanks()

    @Test("Every bundled file is on the approved list with its hash, and every entry has its file")
    func bundledFilesAreApproved() async throws {
        let names = try await banks.names()
        let others: Set<String> = ["README.md", "approved.json"]
        #expect(others.isSubset(of: names))
        let files = try names.filter { !others.contains($0) }
            .map { (name: $0, data: try Data(contentsOf: banks.root.appendingPathComponent($0))) }
        let list = try JSONDecoder().decode(
            ApprovedBankList.self, from: Data(contentsOf: banks.root.appendingPathComponent("approved.json")))
        let problems = ApprovedCheck.problems(files: files, entries: list.approved)
        #expect(problems.isEmpty, "\(problems.map(\.description))")
    }

    @Test("Every bundled file is one a market gives: named as its market and part, within the limit and strictly read")
    func bundledFilesAreRead() async throws {
        var given: [String] = []
        for market in Market.allCases {
            let listing = await banks.files(of: market)
            #expect(listing.unreadable.isEmpty, "\(listing.unreadable)")
            given += listing.files.map { BundledPhraseBanks.name(of: $0.part, in: $0.market) }
        }
        let names = try await banks.names().filter { !["README.md", "approved.json"].contains($0) }
        #expect(given.sorted() == names)
        #expect(names.contains("it-IT.curated.json"))
    }

    @Test("Any build may use a bundled file, since the app does not compare it with its own")
    func anyBuild() async throws {
        for market in Market.allCases {
            #expect(await banks.files(of: market).files.allSatisfy { $0.minimumBuild == 1 }, "\(market)")
        }
    }

    @Test("The coach can ask every qualification and gap of the bundled files, so no line is hidden from all")
    func tokensAreKnown() async throws {
        let gaps = Set(GenericSlot.allCases.map(\.rawValue)).union(TokenKinds.standard.slots.keys)
        for market in Market.allCases {
            let files = await banks.files(of: market).files
            #expect(files.flatMap(\.trades).allSatisfy { $0.gaps.isSubset(of: gaps) }, "\(market)")
            for entry in files.entries() {
                let script = Script(trade: entry, language: String(market.rawValue.prefix(2)))
                #expect(script.unasked.isEmpty, "\(market) \(script.unasked)")
            }
        }
    }
}
