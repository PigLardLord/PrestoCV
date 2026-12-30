import Crypto
import Foundation
import PhraseBankPublishing
import PhraseBankUpdates
import Testing

private let manifests = "/data/publication/r1/manifests/"

@Suite("Phrase bank tool - build, rebuild and envelope")
struct PublicationTests {
    private let world = World()
    private let phone = Phone()

    /// A repository whose first manifest is signed: line `l1` alone.
    private func published() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        try world.expect(try await world.name(phone))
        try await world.publish(with: phone)
    }

    // MARK: The build

    @Test("A first build lists each text's file as revision 1, before any key and with no recovery key")
    func firstBuild() async throws {
        world.text(["l1": "Uno"])
        world.text(["o1": "Due"], part: "open")
        let made = await PhraseBankCommand.run(["build", "--generation", "1", "--data", World.data], edge: world)
        #expect(made.status == 0, "\(made.standardError)")
        let list = try world.approved()
        #expect(list.files.map(\.part) == ["curated", "open"])
        #expect(list.files.map(\.revision) == [1, 1])
        for entry in list.files {
            let bytes = try #require(world["/data/publication/files/\(entry.hash.hex).json"])
            #expect(try entry.file(from: bytes, cryptography: world.cryptography).written() == bytes)
        }
    }

    @Test("A build with nothing changed writes the same bytes, and a changed text comes above the older revision")
    func revisions() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let first = world.files(in: World.data), old = try world.newest()
        try world.expect(await world.run("build"))
        #expect(world.files(in: World.data) == first)
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        let list = try world.approved()
        #expect(list.files.map(\.revision) == [2, 1])
        #expect(list.files.last?.hash == old)
    }

    @Test("A merged file that is dropped leaves the list, and its revision is never given to another")
    func dropping() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        _ = world.merge()
        let old = try world.newest()
        #expect(await world.run("build", "--drop", old.hex).standardError.contains("still builds the file to drop"))
        world.text(["l1": "Una"])
        try world.expect(await world.run("build", "--drop", old.hex))
        let list = try world.approved()
        #expect(list.files.map(\.revision) == [2])
        #expect(await world.run("build", "--drop", old.hex).standardError.contains("does not hold this file"))
    }

    // MARK: The next revision

    private func list(_ entries: [BankEntry]) throws {
        world.write(try ApprovedBankFiles(entries).written(), "/data/publication/approved.json")
    }

    @Test("A revision past the next one stops the build, the report and the check", arguments: [
        3, 9_007_199_254_740_991,
    ])
    func jumpedRevision(_ revision: Int) async throws {
        try await published()
        _ = world.merge()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        let entries = try world.approved().files, newer = try #require(entries.first)
        #expect(entries.map(\.revision) == [2, 1])
        try list([newer.at(revision: revision)] + entries.dropFirst())
        let jumped = world.files(in: World.data)
        let refusal = "error: publication/approved.json: it-IT curated revision \(revision) skips ahead: the next "
            + "one is 2; give it that number\n"
        #expect(await world.run("build").standardError == refusal)
        #expect(await world.run("report", "--out", "/r.md").standardError == refusal)
        #expect(await world.run("check").standardError == refusal)
        #expect(world.files(in: World.data) == jumped)
        try list(entries)
        #expect(await world.run("check").status == 0)
    }

    @Test("After the last number there is, the build writes nothing")
    func lastRevision() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let entry = try #require(world.approved().files.first)
        try list([entry.at(revision: 9_007_199_254_740_991)])
        _ = world.merge()
        world.text(["l1": "Una"])
        let before = world.files(in: World.data)
        #expect(await world.run("build").standardError
            == "error: publication/approved.json: refused: field(\"revision\")\n")
        #expect(world.files(in: World.data) == before)
    }

    @Test("Several merges before one signature, one of them dropped, take a revision each")
    func mergesBeforeASignature() async throws {
        try await published()
        for (words, revision) in [("Una", 2), ("Due", 3), ("Tre", 4)] {
            world.text(["l1": words])
            try world.expect(revision == 4
                ? await world.run("build", "--drop", try world.newest().hex) : await world.run("build"))
            #expect(try world.approved().files.first?.revision == revision)
            #expect(await world.run("check").status == 0)
            _ = world.merge()
        }
        #expect(try world.approved().files.map(\.revision) == [4, 2, 1])
        try await world.publish(with: phone)
        #expect(await world.run("check").status == 0)
    }

    @Test("A file dropped before it was ever merged gives its revision back, so that none is skipped")
    func droppedBeforeTheMerge() async throws {
        try await published()
        _ = world.merge()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        let second = try world.newest()
        world.text(["l1": "Due"])
        try world.expect(await world.run("build"))
        #expect(try world.approved().files.map(\.revision) == [3, 2, 1])
        let third = try world.newest()
        try world.expect(await world.run("build", "--drop", second.hex))
        #expect(try world.approved().files.map(\.revision) == [2, 1])
        #expect(try world.newest() == third)
        #expect(await world.run("check").status == 0)
        world.text(["l1": "Tre"])
        try world.expect(await world.run("build", "--drop", third.hex))
        #expect(try world.approved().files.map(\.revision) == [2, 1])
        #expect(await world.run("check").status == 0)
    }

    @Test("A list of the branch that cannot be read does not stop the pull request that puts it right")
    func unreadableListOfTheBranch() async throws {
        try await published()
        let path = "/data/publication/approved.json", list = world[path]
        world.write(Data("{".utf8), path)
        _ = world.merge()
        world.write(list, path)
        #expect(await world.run("check").status == 0)
    }

    @Test("A text put back as it was is refused while a newer revision is listed, and then keeps its own revision")
    func putBack() async throws {
        try await published()
        world.text(["l1": "Una"])
        try await world.publish(with: phone)
        let newer = try world.newest()
        world.text(["l1": "Uno"])
        #expect(await world.run("build").standardError.contains("drop the newer ones"))
        try world.expect(await world.run("build", "--drop", newer.hex))
        let list = try world.approved()
        #expect(list.files.map(\.revision) == [1])
    }

    @Test("A text put back after its file was signed and left out is refused by the build, the report and the check")
    func signedAndLeftOut() async throws {
        try await published()
        let old = try #require(world.approved().files.first)
        world.text(["l1": "Una"])
        try world.expect(await world.run("build", "--drop", old.hash.hex))
        try await world.publish(with: phone)
        let newer = try world.newest(), list = try #require(world["/data/publication/approved.json"])
        let refusal = "it-IT curated revision 1 was signed and then left out, and cannot come back: change the text, "
            + "which makes a new file with a new revision"
        world.text(["l1": "Uno"])
        #expect(await world.run("build").standardError.contains(refusal))
        #expect(await world.run("build", "--drop", newer.hex).standardError.contains(refusal))
        #expect(world["/data/publication/approved.json"] == list)
        world.write(try ApprovedBankFiles([old]).written(), "/data/publication/approved.json")
        #expect(await world.run("report", "--out", "/r.md").standardError.contains(refusal))
        #expect(await world.run("check").standardError.contains(refusal))
        world.write(list, "/data/publication/approved.json")
        world.text(["l1": "Uno di nuovo"])
        try world.expect(await world.run("build", "--drop", newer.hex))
        #expect(try world.approved().files.map(\.revision) == [3])
    }

    @Test("A newest file that was withdrawn is refused when its text comes back, and another text takes a new revision")
    func withdrawnAndBack() async throws {
        try await published()
        world.text(["l1": "Una"])
        try await world.publish(with: phone)
        let withdrawn = try #require(world.approved().files.first)
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build", "--drop", withdrawn.hash.hex))
        try await world.publish(with: phone)
        let list = try world.approved(), path = "/data/publication/approved.json"
        #expect(list.files.map(\.revision) == [1])
        world.text(["l1": "Una"])
        let refusal = "it-IT curated revision 2 was signed and then left out, and cannot come back"
        #expect(await world.run("build").standardError.contains(refusal))
        world.write(try ApprovedBankFiles([withdrawn] + list.files).written(), path)
        #expect(await world.run("report", "--out", "/r.md").standardError.contains(refusal))
        #expect(await world.run("check").standardError.contains(refusal))
        // The rebuild holds the rule too, so that no signing file goes to a phone that refuses it.
        #expect(await world.run("rebuild", "--commit", world.merge(), "--out", "/n").standardError.contains("revision"))
        world.write(list.written(), path)
        world.text(["l1": "Una ancora"])
        try world.expect(await world.run("build"))
        #expect(try world.approved().files.map(\.revision) == [3, 1])
        try await world.publish(with: phone)
        #expect(await world.run("check").status == 0)
    }

    @Test("A signed file left out before the key changed may be listed again by the new key")
    func leftOutBeforeANewKey() async throws {
        try await published()
        let old = try #require(world.approved().files.first)
        world.text(["l1": "Una"])
        try world.expect(await world.run("build", "--drop", old.hash.hex))
        try await world.publish(with: phone)
        let newer = try world.newest(), next = Phone(epoch: 2)
        try world.expect(try await world.name(next))
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build", "--drop", newer.hex))
        try await world.publish(with: next)
        #expect(next.last?.files == [old])
    }

    @Test("A text under another market's name, one the reader refuses, and a listed part with no text stop the build")
    func texts() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let good = try #require(world["/data/bank/it-IT.curated.json"])
        world.write(good, "/data/bank/de-DE.curated.json")
        #expect(await world.run("build").standardError == "error: bank/de-DE.curated.json: the file has no place there\n")
        world.write(nil, "/data/bank/de-DE.curated.json")
        world.write(nil, "/data/bank/it-IT.curated.json")
        #expect(await world.run("build").standardError.contains("its text is not there"))
        world.text(["l1": "Scrivi a www.example"])
        #expect(await world.run("build").standardError.contains("lines[0].texts: the text reads as an address"))
    }

    // MARK: The rebuild

    @Test("A publication, from the text to the envelope, is one that a device reads with the key's own reader")
    func publication() async throws {
        try await published()
        world.text(["l1": "Uno", "l2": "Due"])
        try await world.publish(with: phone)
        let key = try BankKey(publicKey: phone.key.publicKey.x963Representation, cryptography: world.cryptography)
        let second = try BankManifest(
            verifying: try #require(world[manifests + "1.2.json"]), by: key, fileLimit: BankLimits.file,
            cryptography: world.cryptography)
        #expect(second == phone.last)
        #expect(second.files.map(\.revision) == [2, 1])
        #expect(await world.run("check").status == 0)
    }

    @Test("A new key's first manifest is version 1 with nothing before it, and its signing file has every file again")
    func newKey() async throws {
        try await published()
        let next = Phone(epoch: 2)
        try world.expect(try await world.name(next))
        try await world.publish(with: next)
        #expect(next.last?.version == 1 && next.last?.content.previous == nil)
        let file = try SigningFile(try #require(world["/out/2.1.signing.json"]), cryptography: world.cryptography)
        #expect(file.files.map(\.entry) == next.last?.files)
        #expect(await world.run("check").status == 0)
    }

    @Test("The same commit gives the same bytes at every run, whatever the clone holds now")
    func sameBytes() async throws {
        try await published()
        world.text(["l1": "Uno", "l2": "Due"])
        try world.expect(await world.run("build"))
        let commit = world.merge()
        let first = await world.run("rebuild", "--commit", commit, "--out", "/a")
        world.text(["l1": "Altro"])
        let second = await world.run("rebuild", "--commit", commit, "--out", "/b")
        #expect(first.status == 0 && second.status == 0)
        #expect(world.files(in: "/a") == world.files(in: "/b"))
        #expect(world.files(in: "/a").keys.sorted() == ["1.2.payload.json", "1.2.signing.json"])
        let payload = try #require(world["/a/1.2.payload.json"])
        let fingerprint = BankHash(
            of: Data("PrestoCV phrase bank v1\n".utf8) + payload, by: world.cryptography)
        #expect(first.standardOutput.contains("fingerprint \(fingerprint.grouped)\n"))
        #expect(first.standardOutput.contains("2 files, 1 of them in the signing file"))
    }

    @Test("A rebuild asks for a key that signs, a built file for every entry, and the list of what the texts build")
    func rebuildRefusals() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        func rebuild() async -> String {
            await world.run("rebuild", "--commit", world.merge(), "--out", "/out").standardError
        }
        #expect(await rebuild().contains("no key signs now"))
        try world.expect(try await world.name(phone))
        let path = "/data/publication/files/\(try world.newest().hex).json", bytes = try #require(world[path])
        world.write(nil, path)
        #expect(await rebuild().contains("the file is not there"))
        world.write(bytes + Data(" ".utf8), path)
        #expect(await rebuild().contains("refused: notReceived"))
        world.write(bytes, path)
        world.text(["l1": "Una"])
        #expect(await rebuild().contains("run `phrase-bank build`"))
        #expect(await world.run("rebuild", "--commit", String(repeating: "f", count: 40), "--out", "/out").status == 1)
    }

    @Test("A hand edit of the list that gives a signed file another revision, or a new one an old revision, is refused")
    func changedRevisions() async throws {
        try await published()
        let path = "/data/publication/approved.json", list = try world.approved()
        let entry = try #require(list.files.first)
        world.write(try ApprovedBankFiles([entry.at(revision: 2)]).written(), path)
        #expect(await world.run("rebuild", "--commit", world.merge(), "--out", "/out").standardError
            .contains(#"approved.json: refused: field("revision")"#))
        #expect(await world.run("build").status == 1)
        world.write(list.written(), path)
        world.text(["l1": "Una"])
        try world.expect(await world.run("build", "--drop", entry.hash.hex))
        let newer = try #require(world.approved().files.first)
        world.write(try ApprovedBankFiles([newer.at(revision: 1)]).written(), path)
        #expect(await world.run("rebuild", "--commit", world.merge(), "--out", "/out").standardError
            .contains(#"approved.json: refused: field("revision")"#))
    }

    // MARK: The envelope

    @Test("A signature the epoch's key did not make, or in another form, makes no envelope")
    func signatures() async throws {
        try await published()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        try world.expect(await world.run("rebuild", "--commit", world.merge(), "--out", "/n"))
        let message = Data("PrestoCV phrase bank v1\n".utf8) + (try #require(world["/n/1.2.payload.json"]))
        let good = try phone.key.signature(for: message)
        func envelope(_ signature: Data) async -> String {
            world.write(signature, "/x.sig")
            return await world.run("envelope", "--payload", "/n/1.2.payload.json", "--signature", "/x.sig").standardError
        }
        #expect(await envelope(try P256.Signing.PrivateKey().signature(for: message).rawRepresentation)
            == "error: payload: refused: signature\n")
        #expect(await envelope(try world.recovery.signature(for: message).rawRepresentation)
            == "error: payload: refused: signature\n")
        #expect(await envelope(good.derRepresentation).contains("tooLarge"))
        #expect(await envelope(good.rawRepresentation.dropLast()).contains("not of 64 raw bytes"))
        #expect(world[manifests + "1.2.json"] == nil)
        #expect(await envelope(good.rawRepresentation).isEmpty)
        #expect(world[manifests + "1.2.json"] != nil)
    }

    @Test("A payload that is not the rebuild of its source makes no envelope, though the key signed it")
    func otherPayload() async throws {
        try await published()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        let commit = world.merge()
        let content = try #require(phone.last).content
        let empty = try BankManifestContent(
            epoch: 1, version: 2, previous: phone.last?.fingerprint, source: commit, files: content.files)
        func envelope(_ payload: String) async throws -> String {
            world.write(Data(payload.utf8), "/p.json")
            let message = Data("PrestoCV phrase bank v1\n\(payload)".utf8)
            world.write(try phone.key.signature(for: message).rawRepresentation, "/p.sig")
            return await world.run("envelope", "--payload", "/p.json", "--signature", "/p.sig").standardError
        }
        #expect(try await envelope(empty.payload) == "error: the payload is not what its source rebuilds\n")
        #expect(try await envelope(empty.payload + "\n") == "error: payload: refused: syntax\n")
        let elsewhere = empty.payload.replacingOccurrences(of: commit, with: String(repeating: "e", count: 40))
        #expect(try await envelope(elsewhere).contains("is not merged"))
    }

    @Test("A payload rebuilt before another signature or another key came in is no longer the next one")
    func stale() async throws {
        try await published()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        try world.expect(await world.run("rebuild", "--commit", world.merge(), "--out", "/old"))
        let payload = try #require(world["/old/1.2.payload.json"])
        let signature = try phone.key.signature(for: Data("PrestoCV phrase bank v1\n".utf8) + payload)
        world.write(signature.rawRepresentation, "/old.sig")
        func envelope() async -> String {
            await world.run("envelope", "--payload", "/old/1.2.payload.json", "--signature", "/old.sig").standardError
        }
        let before = world.files(in: World.data)
        world.text(["l1": "Un altro"])
        try await world.publish(with: phone)
        #expect(await envelope() == "error: payload: refused: field(\"version\")\n")
        for path in world.files(in: World.data).keys where before[path] == nil {
            world.write(nil, World.data + "/" + path)
        }
        for (path, bytes) in before { world.write(bytes, World.data + "/" + path) }
        try world.expect(try await world.name(Phone(epoch: 2)))
        #expect(await envelope() == "error: payload: refused: epoch\n")
    }

    // MARK: The check

    @Test("The check passes on a signed publication, and fails when the history or the source is not what was signed")
    func check() async throws {
        try await published()
        let checked = await world.run("check")
        #expect(checked.status == 0, "\(checked.standardError)")
        #expect(checked.standardOutput.contains("epoch 1 version 1 is the rebuild of"))
        world.write(Data(), "/data/publication/r1/manifests/1.3.json")
        #expect(await world.run("check").standardError.contains("1.3.json: the file has no place there"))
        world.write(nil, "/data/publication/r1/manifests/1.3.json")
        world.text(["l1": "Una"])
        #expect(await world.run("check").standardError.contains("run `phrase-bank build`"))
    }

    @Test("The check holds the list to the signed entries, asks for each listed part's text, and for the tool's form")
    func checkOfTheList() async throws {
        try await published()
        let path = "/data/publication/approved.json", list = try world.approved()
        let entry = try #require(list.files.first)
        world.write(try ApprovedBankFiles([entry.at(revision: 2)]).written(), path)
        #expect(await world.run("check").standardError
            == "error: publication/approved.json: refused: field(\"revision\")\n")

        world.write(list.written(), path)
        let text = try #require(world["/data/bank/it-IT.curated.json"])
        world.write(nil, "/data/bank/it-IT.curated.json")
        #expect(await world.run("check").standardError.contains("bank/it-IT.curated.json: the approved list names"))

        // A text's own bytes hold the same lines as its built file, in another form.
        world.write(text, "/data/bank/it-IT.curated.json")
        world.text(["l1": "Altro"])
        let other = try #require(world["/data/bank/it-IT.curated.json"])
        let loose = BankEntry(
            market: "it-IT", part: "curated", revision: 2, schema: 1,
            hash: BankHash(of: other, by: world.cryptography), bytes: other.count)
        world.write(other, "/data/publication/files/\(loose.hash.hex).json")
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        let newest = try #require(world.approved().files.first).at(revision: 3)
        world.write(try ApprovedBankFiles([newest, loose, entry]).written(), path)
        #expect(await world.run("check").standardError
            .contains("files/\(loose.hash.hex).json: the bytes are not those the tool writes for this file"))
    }

    @Test("After a new key the check still holds the list to what the earlier ones signed")
    func checkOfTheListAfterANewKey() async throws {
        try await published()
        let entry = try #require(world.approved().files.first)
        try world.expect(try await world.name(Phone(epoch: 2)))
        #expect(await world.run("check").status == 0)
        world.write(try ApprovedBankFiles([entry.at(revision: 2)]).written(), "/data/publication/approved.json")
        #expect(await world.run("check").standardError
            == "error: publication/approved.json: refused: field(\"revision\")\n")
    }

    @Test("What the branch has signed or built, and the clone lost or changed, stops the check and the site")
    func lostHistory() async throws {
        try await published()
        let dropped = try world.newest()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build", "--drop", dropped.hex))
        try await world.publish(with: phone)
        world.write(nil, "/root.json")
        try world.expect(await world.run("root-stop", "--out", "/root.json"))
        try world.signRoot("/root.json", as: "/root.sig")
        try world.expect(await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig"))
        world.write(Data("a".utf8), "/data/publication/notes.md")
        _ = world.merge()
        // The list and what no tool wrote may change.
        world.write(Data("b".utf8), "/data/publication/notes.md")
        #expect(await world.run("check").status == 0)

        let whole = world.files(in: World.data), history = whole.keys.filter { $0.hasPrefix("publication/r1/") }
        #expect(history.count == 4)
        func refused(_ path: String) async {
            let refusal = "error: \(path): not as \(World.branch) has it"
            let check = await world.run("check").standardError
            #expect(check.hasPrefix(refusal), "check: \(check)")
            let site = await world.run("site", "--out", "/lost").standardError
            #expect(site.hasPrefix(refusal), "site: \(site)")
            world.restore(whole)
        }
        let file = "publication/files/\(dropped.hex).json"
        for path in ["publication/r1/manifests/1.2.json", "publication/r1/root/2.json", file] {
            world.write(nil, World.data + "/" + path)
            await refused(path)
        }
        world.write((whole[file] ?? Data()) + Data(" ".utf8), World.data + "/" + file)
        await refused(file)
        for path in history { world.write(nil, World.data + "/" + path) }
        await refused("publication/r1/manifests/1.1.json")
    }

    @Test("A file with no place in the publication is refused on entry, and once merged it can be taken away",
          arguments: [
              "files/readme.md", "files/\(String(repeating: "a", count: 64)).json", "r1/readme.md", "r2/root/1.txt",
          ])
    func strayFile(_ name: String) async throws {
        try await published()
        _ = world.merge()
        let path = "publication/" + name
        world.write(Data("a".utf8), World.data + "/" + path)
        #expect(await world.run("check").standardError == "error: \(path): the file has no place there\n")
        _ = world.merge()
        world.write(nil, World.data + "/" + path)
        #expect(await world.run("check").status == 0)
        #expect(await world.run("site", "--out", "/site").status == 0)
    }

    @Test("A new message of a generation that is not the one given is refused, whichever is the later",
          arguments: [(1, "r2/root/1.json"), (1, "r2/manifests/1.1.json"), (2, "r1/root/2.json")])
    func otherGeneration(_ given: Int, _ name: String) async throws {
        try await published()
        _ = world.merge()
        let path = "publication/" + name
        world.write(Data("a".utf8), World.data + "/" + path)
        let check = await PhraseBankCommand.run(
            ["check", "--generation", "\(given)", "--recovery-key", "/recovery.pub", "--data", World.data], edge: world)
        #expect(check.status == 1)
        #expect(check.standardError
            == "error: \(path): a new message of another generation than \(given), the one of --generation\n")
    }

    @Test("A new recovery key starts generation 2 with --generation 2, and generation 1 still passes once it is merged")
    func nextGeneration() async throws {
        try await published()
        _ = world.merge()
        let recovery = P256.Signing.PrivateKey(), next = Phone()
        world.write(recovery.publicKey.x963Representation, "/recovery2.pub")
        world.write(next.key.publicKey.x963Representation, "/signing2.pub")
        func run(_ command: String, _ arguments: String...) async throws {
            try world.expect(await PhraseBankCommand.run(
                [command, "--generation", "2", "--recovery-key", "/recovery2.pub", "--data", World.data] + arguments,
                edge: world))
        }
        try await run("root-key", "--public-key", "/signing2.pub", "--out", "/root2.json")
        let message = Data("PrestoCV phrase bank root v1\n".utf8) + (try #require(world["/root2.json"]))
        world.write(try recovery.signature(for: message).derRepresentation, "/root2.sig")
        try await run("root-envelope", "--payload", "/root2.json", "--signature", "/root2.sig")
        #expect(world["/data/publication/r2/root/1.json"] != nil)
        try await run("check")
        #expect(await world.run("check").status == 1)
        _ = world.merge()
        try await run("check")
        #expect(await world.run("check").status == 0)
    }

    @Test("A note beside the publication's folders may come and go")
    func note() async throws {
        try await published()
        world.write(Data("a".utf8), "/data/publication/readme.md")
        #expect(await world.run("check").status == 0)
        _ = world.merge()
        world.write(nil, "/data/publication/readme.md")
        #expect(await world.run("check").status == 0)
    }

    @Test("The check refuses a manifest that the key signed over something else than its source")
    func checkOfTheSource() async throws {
        try await published()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        let last = try #require(phone.last)
        let forged = try UnsignedBankMessage(try BankManifestContent(
            epoch: 1, version: 2, previous: last.fingerprint, source: world.merge(), files: last.files).payload,
            as: .manifest)
        let key = try BankKey(publicKey: phone.key.publicKey.x963Representation, cryptography: world.cryptography)
        let signature = try phone.key.signature(for: forged.signedBytes).rawRepresentation
        world.write(
            try forged.envelope(signature: signature, by: key, cryptography: world.cryptography), manifests + "1.2.json")
        #expect(await world.run("check").standardError == "error: the payload is not what its source rebuilds\n")
    }
}

extension BankEntry {
    func at(revision: Int) -> BankEntry {
        BankEntry(market: market, part: part, revision: revision, schema: schema, hash: hash, bytes: bytes)
    }
}
