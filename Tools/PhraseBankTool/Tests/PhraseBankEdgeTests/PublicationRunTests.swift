import Crypto
import Foundation
import PhraseBankEdge
import PhraseBankPublishing
import PhraseBankUpdates
import Testing

/// One publication on real files, a real clone and a server on this machine. The keys live in the test's memory.
@Suite("Phrase bank tool - a publication on this machine")
struct PublicationRunTests {
    struct Failure: Error { let words: String }

    @Test("From the text to the live site and to a stop, every command does its step")
    func publication() async throws {
        let scratch = try Scratch(), clone = try Scratch(), edge = MachineEdge()
        let recovery = P256.Signing.PrivateKey(), phone = P256.Signing.PrivateKey()
        try scratch.write(recovery.publicKey.x963Representation, "recovery.pub")
        try scratch.write(phone.publicKey.x963Representation, "signing.pub")
        let here = scratch.path, main = "refs/heads/main"

        @discardableResult
        func run(_ command: String, _ arguments: String...) async throws -> String {
            let data = command == "monitor" ? [] : ["--data", clone.path]
            let common = [command, "--generation", "1", "--recovery-key", here + "/recovery.pub"]
            let outcome = await PhraseBankCommand.run(common + data + arguments, edge: edge)
            guard outcome.status == 0 else { throw Failure(words: outcome.standardError) }
            return outcome.standardOutput
        }
        func bytes(_ name: String) throws -> Data { try edge.file(at: here + "/" + name, limit: BankLimits.signingFile) }
        func signRoot(_ name: String) throws {
            let message = Data("PrestoCV phrase bank root v1\n".utf8) + (try bytes(name + ".json"))
            try scratch.write(try recovery.signature(for: message).derRepresentation, name + ".sig")
        }

        try clone.git("init", "-q", "-b", "main")
        _ = try clone.commit()
        try clone.write("""
            {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
             "trades": [{"id": "cook", "names": {"shown": "Cuoco/a", "aliases": []}, "occupations": [],
              "qualifications": [], "lines": ["l1"]}],
             "lines": [{"id": "l1", "section": "duty", "texts": ["Preparo i piatti"], "source": "prestocv"}]}
            """, "bank/it-IT.curated.json")
        try await run("build", "--branch", main)
        try await run("report", "--out", here + "/report.md", "--branch", main)
        try await run("root-key", "--public-key", here + "/signing.pub", "--out", here + "/key.json", "--branch", main)
        try signRoot("key")
        try await run("root-envelope", "--payload", here + "/key.json", "--signature", here + "/key.sig", "--branch",
            main)
        let source = try clone.commit()

        try await run("rebuild", "--commit", source, "--branch", main, "--out", here + "/out")
        let file = try SigningFile(try bytes("out/1.1.signing.json"), cryptography: edge.cryptography)
        try scratch.write(try phone.signature(for: file.message.signedBytes).rawRepresentation, "manifest.sig")
        try await run(
            "envelope", "--payload", here + "/out/1.1.payload.json", "--signature", here + "/manifest.sig", "--branch",
            main)
        _ = try clone.commit()
        #expect(try await run("check", "--branch", main).contains("is the rebuild of \(source)"))

        let server = try LocalSite()
        func serve(_ folder: String) throws {
            let tree = FolderTree(here + "/" + folder)
            let files = try tree.paths(under: "").map { ($0, try bytes(folder + "/" + $0)) }
            server.serve(Dictionary(uniqueKeysWithValues: files))
        }
        try await run("site", "--out", here + "/site", "--branch", main)
        try serve("site")
        #expect(try await run("monitor", "--folder", here + "/site", "--site", server.address)
            == "the site serves the folder's set: epoch 1, version 1, 3 files\n")

        try await run("root-stop", "--out", here + "/stop.json", "--branch", main)
        try signRoot("stop")
        try await run("root-envelope", "--payload", here + "/stop.json", "--signature", here + "/stop.sig", "--branch",
            main)
        _ = try clone.commit()
        try await run("site", "--out", here + "/stopped", "--branch", main)
        try serve("stopped")
        #expect(try await run("monitor", "--folder", here + "/stopped", "--site", server.address)
            == "the site serves the folder's set: epoch 2, stopped, 2 files\n")
    }
}
