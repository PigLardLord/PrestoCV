import Crypto
import Foundation
import PhraseBankEdge
import PhraseBankPublishing
import PhraseBankUpdates
import Testing

/// Links and names that no tool writes, in a real clone: a pull request cannot bring them in, and one that got in
/// all the same stops neither its own removal nor a withdrawal.
@Suite("Phrase bank tool - links and names that are not UTF-8")
struct OddFilesTests {
    private let scratch: Scratch
    private let clone: Scratch
    private let main = "refs/heads/main"

    /// A clone whose list is built and whose signing key is named, all merged.
    init() async throws {
        scratch = try Scratch()
        clone = try Scratch()
        try clone.git("init", "-q", "-b", "main")
        _ = try clone.commit()
        try clone.write("""
            {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
             "trades": [{"id": "cook", "names": {"shown": "Cuoco/a", "aliases": []}, "occupations": [],
              "qualifications": [], "lines": ["l1"]}],
             "lines": [{"id": "l1", "section": "duty", "texts": ["Uno"], "source": "prestocv"}]}
            """, "bank/it-IT.curated.json")
        let recovery = P256.Signing.PrivateKey(), signing = P256.Signing.PrivateKey()
        try scratch.write(recovery.publicKey.x963Representation, "recovery.pub")
        try scratch.write(signing.publicKey.x963Representation, "signing.pub")
        #expect(await run("build") == "")
        #expect(await run("root-key", "--public-key", scratch.path + "/signing.pub", "--out", scratch.path + "/key")
            == "")
        let payload = try MachineEdge().file(at: scratch.path + "/key", limit: BankLimits.rootMessage)
        let message = Data("PrestoCV phrase bank root v1\n".utf8) + payload
        try scratch.write(try recovery.signature(for: message).derRepresentation, "sig")
        #expect(await run("root-envelope", "--payload", scratch.path + "/key", "--signature", scratch.path + "/sig")
            == "")
        _ = try clone.commit()
        #expect(await run("check") == "")
    }

    /// What the command says on standard error.
    private func run(_ command: String, _ arguments: String...) async -> String {
        await PhraseBankCommand.run(
            [command, "--generation", "1", "--recovery-key", scratch.path + "/recovery.pub", "--data", clone.path,
             "--branch", main] + arguments, edge: MachineEdge()).standardError
    }

    private func link(_ path: String) throws {
        try FileManager.default.createSymbolicLink(atPath: clone.path + "/" + path, withDestinationPath: "/etc/hosts")
    }

    @Test("A link in the publication is refused on entry, and a pull request that takes it away passes", arguments: [
        "publication/link", "publication/files/link", "publication/r1/link", "publication/r2",
    ])
    func links(_ path: String) async throws {
        try link(path)
        #expect(await run("check").contains("\(path): the file has no place there"))
        _ = try clone.commit()
        try FileManager.default.removeItem(atPath: clone.path + "/" + path)
        #expect(await run("check") == "")
    }

    @Test("A link beside the bank and the publication is nobody's matter")
    func linkElsewhere() async throws {
        try link("notes")
        #expect(await run("check") == "")
        _ = try clone.commit()
        #expect(await run("check") == "")
    }

    // A Mac's file system takes no such name.
    #if os(Linux)
    /// Makes an empty file at a path whose last byte is no UTF-8.
    private func oddName(_ path: String) throws {
        let whole = Array((clone.path + "/" + path).utf8CString.dropLast()) + [CChar(bitPattern: 0xFF), 0]
        let file = try #require(fopen(whole, "w"))
        fclose(file)
    }

    @Test("A name that is not UTF-8 is refused on entry; once merged it stops no withdrawal, and can be taken away",
          arguments: ["odd", "publication/odd", "publication/files/odd"])
    func names(_ path: String) async throws {
        try oddName(path)
        #expect(await run("check").contains("\(path)\u{FFFD}: "))
        let commit = try clone.commit()
        #expect(await run("rebuild", "--commit", commit, "--out", scratch.path + "/out") == "")
        #expect(await run("root-stop", "--out", scratch.path + "/stop") == "")
        #expect(await run("check").isEmpty == (path == "odd"))
        try clone.git("rm", "-q", "-r", "--", "*odd*")
        #expect(await run("check") == "")
    }

    @Test("A folder whose name is not UTF-8 stops no later check either")
    func folderName() async throws {
        let whole = Array((clone.path + "/odd").utf8CString.dropLast()) + [CChar(bitPattern: 0xFF), 0]
        #expect(mkdir(whole, 0o755) == 0)
        let file = try #require(fopen(whole.dropLast() + Array("/file".utf8CString), "w"))
        fclose(file)
        #expect(await run("check").contains("odd\u{FFFD}: "))
        _ = try clone.commit()
        #expect(await run("check") == "")
    }

    @Test("A name that is not UTF-8 among the texts or the signed messages is never passed over")
    func namesThatCount() async throws {
        for folder in ["bank", "publication/r1/root"] {
            try oddName(folder + "/odd")
            let commit = try clone.commit()
            #expect(await run("rebuild", "--commit", commit, "--out", scratch.path + "/out")
                .contains("\(folder)/odd\u{FFFD}"))
            try clone.git("rm", "-q", "-r", "--", "*odd*")
        }
    }
    #endif
}
