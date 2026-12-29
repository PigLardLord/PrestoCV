import Foundation
import PhraseBankUpdates
import Testing
import TradeCVs
import TradeCVsBundled

/// What the app ships, as the updates of the bank start from it (ADR 0048, section 4).
@Suite("The bundled bank as the updates' baseline")
struct BundledBankBaselineTests {
    private static func hash(_ bytes: Data) throws -> BankHash { try #require(BankHash(SHA256.hex(bytes))) }

    @Test("A file is found by the hash of its bytes, whatever its market and part, and by no other hash")
    func filesByHash() async throws {
        let curated = BundledPhraseBanksTests.json()
        let open = BundledPhraseBanksTests.json(market: "fr-FR", part: "open")
        let folder = try FormsFolder().write("it-IT.curated.json", curated).write("fr-FR.open.json", open)
        let baseline = BundledBankBaseline(banks: BundledPhraseBanks(root: folder.root))
        #expect(try await baseline.file(Self.hash(curated), limit: curated.count) == curated)
        #expect(try await baseline.file(Self.hash(open), limit: open.count) == open)
        #expect(try await baseline.file(Self.hash(Data("other".utf8)), limit: 1_000) == nil)
    }

    @Test("A file over the limit asked for is given up to one byte past it, which says that it is larger")
    func fileLimit() async throws {
        let bytes = BundledPhraseBanksTests.json()
        let folder = try FormsFolder().write("it-IT.curated.json", bytes)
        let baseline = BundledBankBaseline(banks: BundledPhraseBanks(root: folder.root))
        #expect(try await baseline.file(Self.hash(bytes), limit: 10) == bytes.prefix(11))
    }

    @Test("Only the files of a market and part are looked at, and one that does not read hides no other")
    func otherFiles() async throws {
        let bytes = BundledPhraseBanksTests.json()
        let note = Data("a note".utf8)
        let tooLarge = Data(repeating: 0x20, count: BundledPhraseBanks.fileLimit + 1)
        let folder = try FormsFolder().write("it-IT.open.json", bytes).write("README.md", note)
            .write("it-IT.curated.json", tooLarge)
        let baseline = BundledBankBaseline(banks: BundledPhraseBanks(root: folder.root))
        #expect(try await baseline.file(Self.hash(bytes), limit: bytes.count) == bytes)
        #expect(try await baseline.file(Self.hash(note), limit: 100) == nil)
        #expect(try await baseline.file(Self.hash(tooLarge), limit: tooLarge.count) == nil)
    }

    @Test("The manifest is given as it is, up to one byte past its limit")
    func manifest() async throws {
        let folder = try FormsFolder().write("manifest.json", "any bytes")
        let baseline = BundledBankBaseline(banks: BundledPhraseBanks(root: folder.root))
        #expect(try await baseline.manifest() == Data("any bytes".utf8))
        try folder.write("manifest.json", Data(repeating: 0x20, count: BankLimits.manifest + 9))
        #expect(try await baseline.manifest().count == BankLimits.manifest + 1)
    }

    @Test("A bundle with no manifest, or no folder, is an error and never an empty list")
    func missing() async throws {
        let folder = try FormsFolder()
        let noManifest = BundledBankError(file: "manifest.json", reason: .unreadable("no such file"))
        await #expect(throws: noManifest) {
            try await BundledBankBaseline(banks: BundledPhraseBanks(root: folder.root)).manifest()
        }
        let gone = BundledBankBaseline(banks: BundledPhraseBanks(root: folder.root.appendingPathComponent("Bank")))
        let noFolder = BundledBankError(file: "Bank", reason: .unreadable("no such folder"))
        await #expect(throws: noFolder) { try await gone.manifest() }
        let any = try Self.hash(Data())
        await #expect(throws: noFolder) { try await gone.file(any, limit: 1) }
    }

    @Test("Each file the app ships is found by its hash")
    func shipped() async throws {
        let banks = BundledPhraseBanks()
        let baseline = BundledBankBaseline(banks: banks)
        let bytes = try #require(try await banks.data(of: .curated, in: .italy))
        #expect(try await baseline.file(Self.hash(bytes), limit: bytes.count) == bytes)
    }
}
