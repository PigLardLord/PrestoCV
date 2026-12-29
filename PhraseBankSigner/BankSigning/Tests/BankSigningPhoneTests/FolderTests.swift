import BankSigning
import BankSigningPhone
import Foundation
import PhraseBankUpdates
import Testing

/// A folder of one test, removed at its end.
private final class Scratch {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("signing-" + UUID().uuidString)
    deinit {
        do { try FileManager.default.removeItem(at: folder) } catch { return }
    }
    var names: [String] {
        get throws { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }
    }
}

@Suite("Signing app - files on the disk")
struct FolderTests {
    private let scratch = Scratch()
    private let one = BankHash(String(repeating: "1", count: 64)), two = BankHash(String(repeating: "2", count: 64))

    @Test("What is written is read back, one byte past the limit at most, and what is not there is nil")
    func writing() async throws {
        let one = try #require(one), two = try #require(two), files = SignedFileFolder(scratch.folder)
        #expect(try await files.bytes(of: one, limit: 9) == nil)
        try await files.removeAll(but: [])
        try await files.write(Data("abc".utf8), as: one)
        #expect(try await files.bytes(of: one, limit: 9) == Data("abc".utf8))
        #expect(try await files.bytes(of: one, limit: 1) == Data("ab".utf8))
        #expect(try await files.bytes(of: two, limit: 9) == nil)
        try await files.write(Data("abcd".utf8), as: one)
        #expect(try await SignedFileFolder(scratch.folder).bytes(of: one, limit: 9) == Data("abcd".utf8))
        #expect(try scratch.names == [one.hex + ".json"])
    }

    @Test("What a stopped write left is no file, and goes with the files that are no longer kept")
    func leftovers() async throws {
        let one = try #require(one), two = try #require(two), files = SignedFileFolder(scratch.folder)
        try await files.write(Data("a".utf8), as: one)
        try await files.write(Data("b".utf8), as: two)
        try Data("half".utf8).write(to: scratch.folder.appendingPathComponent(two.hex + ".json.partial"))
        try await files.write(Data("c".utf8), as: two)
        #expect(try await files.bytes(of: two, limit: 9) == Data("c".utf8))
        try Data("half".utf8).write(to: scratch.folder.appendingPathComponent(one.hex + ".json.partial"))
        try await files.removeAll(but: [two])
        #expect(try scratch.names == [two.hex + ".json"])
    }

    @Test("The folder of what goes out holds the last file alone, under the name given")
    func outgoing() async throws {
        let folder = OutgoingFolder(scratch.folder)
        _ = try await folder.place(Data("a".utf8), named: "signing-key.pub")
        let file = try await folder.place(Data("b".utf8), named: "1.2.sig")
        #expect(try Data(contentsOf: file) == Data("b".utf8))
        #expect(try scratch.names == ["1.2.sig"])
    }

    #if canImport(Darwin)
    @Test("A picked file is read one byte past the limit at most, and the address of a site is refused")
    func picked() async throws {
        let file = try await OutgoingFolder(scratch.folder).place(Data("abc".utf8), named: "a.json")
        #expect(try await PickedFiles().bytes(of: file, limit: 9) == Data("abc".utf8))
        #expect(try await PickedFiles().bytes(of: file, limit: 1) == Data("ab".utf8))
        let site = try #require(URL(string: "https://example.org/a.json"))
        let refusal = await #expect(throws: CocoaError.self) {
            try await PickedFiles().bytes(of: site, limit: 9)
        }
        #expect(refusal?.code == .fileReadUnsupportedScheme)
    }
    #endif

    @Test("A draw has every number once, and two draws differ")
    func draw() {
        let draw = SystemDraw(), first = draw.order(of: 200)
        #expect(first.sorted() == Array(0..<200))
        #expect(first != draw.order(of: 200))
        #expect(draw.order(of: 0).isEmpty)
    }
}
