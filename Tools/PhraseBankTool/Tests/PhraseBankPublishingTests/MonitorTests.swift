import Foundation
import PhraseBankPublishing
import PhraseBankUpdates
import Testing

@Suite("Phrase bank tool - the site's files and the monitor")
struct MonitorTests {
    private let world = World()
    private let folder = "bank/f1/r1"

    /// Two publications of one key, laid out for the site in `/site` and served.
    private func published() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let phone = Phone()
        try world.expect(try await world.name(phone))
        try await world.publish(with: phone)
        world.text(["l1": "Una"])
        try await world.publish(with: phone)
        try world.expect(await world.run("site", "--out", "/site"))
        world.serve("/site")
    }

    private func stopped() async throws {
        world.write(nil, "/root.json")
        try world.expect(await world.run("root-stop", "--out", "/root.json"))
        try world.signRoot("/root.json", as: "/root.sig")
        try world.expect(await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig"))
    }

    private func folderCheck() async -> CommandOutcome { await world.run("monitor", "--folder", "/site") }
    private func siteCheck() async -> CommandOutcome {
        await world.run("monitor", "--folder", "/site", "--site", "https://bank.example")
    }

    // MARK: The set

    @Test("The site's folder holds exactly the files the manifest names, the root messages and the manifest")
    func exactSet() async throws {
        try await published()
        let list = try world.approved()
        let files = list.files.map { "\(folder)/files/\($0.hash.hex).json" }
        #expect(world.files(in: "/site").keys.sorted()
            == (files + ["\(folder)/manifest.json", "\(folder)/root/1.json"]).sorted())
        #expect(await folderCheck().standardOutput == "the folder holds: epoch 1, version 2, 4 files\n")
        #expect(await siteCheck().standardOutput
            == "the site serves the folder's set: epoch 1, version 2, 4 files\n")
    }

    @Test("A set is not laid over another one")
    func cleanFolder() async throws {
        try await published()
        #expect(await world.run("site", "--out", "/site").standardError.contains("the file has no place there"))
    }

    @Test("After a stop the set is the root messages alone, and a manifest still there or still served is found")
    func afterAStop() async throws {
        try await published()
        try await stopped()
        try world.expect(await world.run("site", "--out", "/stopped"))
        #expect(world.files(in: "/stopped").keys.sorted() == ["\(folder)/root/1.json", "\(folder)/root/2.json"])
        world.write(world["/stopped/\(folder)/root/2.json"], "/site/\(folder)/root/2.json")
        #expect(await folderCheck().standardError.contains("\(folder)/manifest.json: there, and no signed message"))
        let old = try #require(world["/site/\(folder)/manifest.json"])
        world.serve("/stopped")
        let monitor = ["--folder", "/stopped", "--site", "https://bank.example"]
        #expect(await world.run("monitor", monitor[0], monitor[1], monitor[2], monitor[3]).standardOutput
            == "the site serves the folder's set: epoch 2, stopped, 2 files\n")
        world.serve(old, at: "\(folder)/manifest.json")
        #expect(await world.run("monitor", monitor[0], monitor[1], monitor[2], monitor[3]).standardError
            == "error: \(folder)/manifest.json: there, and no signed message names it\n")
    }

    @Test("A key with no manifest of its own is not published: the site would serve one its devices refuse")
    func keyWithoutManifest() async throws {
        try await published()
        try world.expect(try await world.name(Phone(epoch: 2)))
        #expect(await world.run("site", "--out", "/next").standardError == "error: epoch 2 has no signed manifest yet\n")
        world.write(world["/data/publication/r1/root/2.json"], "/site/\(folder)/root/2.json")
        #expect(await folderCheck().standardError.contains("\(folder)/manifest.json: a device refuses it"))
    }

    // MARK: The folder

    @Test("Everything wrong in the folder is found: a missing file, another's bytes, and a file nobody names")
    func brokenFolder() async throws {
        try await published()
        let list = try world.approved()
        let paths = list.files.map { "\(folder)/files/\($0.hash.hex).json" }
        world.write(nil, "/site/" + paths[0])
        world.write(try #require(world["/site/" + paths[1]]) + Data(" ".utf8), "/site/" + paths[1])
        world.write(Data(), "/site/\(folder)/root/7.json")
        world.write(Data(), "/site/\(folder)/index.html")
        world.write(Data(), "/site/bank/f1/r2/manifest.json")
        world.write(Data(), "/site/stray")
        let found = await folderCheck()
        #expect(found.status == 1 && found.standardOutput.isEmpty)
        let lines = found.standardError.split(separator: "\n").map(String.init)
        #expect(lines.count == 6)
        #expect(lines.contains("error: \(paths[0]): missing"))
        #expect(lines.contains { $0.hasPrefix("error: \(paths[1]): a device refuses it") })
        #expect(lines.contains("error: \(folder)/index.html: there, and no signed message names it"))
        #expect(lines.contains("error: \(folder)/root/7.json: there, and no signed message names it"))
        #expect(lines.contains("error: bank/f1/r2/manifest.json: there, and no signed message names it"))
        #expect(lines.contains("error: stray: there, and no signed message names it"))
    }

    @Test("A manifest or a root message that another key signed is found, and an empty folder")
    func otherKeys() async throws {
        try await published()
        let other = World()
        other.text(["l1": "Uno"])
        try other.expect(await other.run("build"))
        let phone = Phone()
        try other.expect(try await other.name(phone))
        try await other.publish(with: phone)
        let manifest = world["/site/\(folder)/manifest.json"]
        world.write(other["/data/publication/r1/manifests/1.1.json"], "/site/\(folder)/manifest.json")
        #expect(await folderCheck().standardError.contains("manifest.json: refused: signature"))
        world.write(manifest, "/site/\(folder)/manifest.json")
        world.write(other["/data/publication/r1/root/1.json"], "/site/\(folder)/root/1.json")
        #expect(await folderCheck().standardError.contains("root/1.json: refused: signature"))
        #expect(await world.run("monitor", "--folder", "/nowhere").standardError
            == "error: \(folder)/root/1.json: missing\n")
    }

    @Test("A manifest that the right key signed for another epoch is found")
    func otherEpoch() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let phone = Phone()
        try world.expect(try await world.name(phone))
        try await world.publish(with: phone)
        try world.expect(await world.run("site", "--out", "/site"))
        let content = try #require(phone.last).content
        let message = try UnsignedBankMessage(try BankManifestContent(
            epoch: 2, version: 1, previous: nil, source: content.source, files: content.files).payload, as: .manifest)
        let key = try BankKey(publicKey: phone.key.publicKey.x963Representation, cryptography: world.cryptography)
        let signature = try phone.key.signature(for: message.signedBytes).rawRepresentation
        world.write(
            try message.envelope(signature: signature, by: key, cryptography: world.cryptography),
            "/site/\(folder)/manifest.json")
        #expect(await folderCheck().standardError.contains("manifest.json: refused: epoch"))
    }

    // MARK: The live site

    @Test("What the site serves otherwise, not at all or with no answer is found, and a root message above the last")
    func brokenSite() async throws {
        try await published()
        let list = try world.approved()
        let paths = list.files.map { "\(folder)/files/\($0.hash.hex).json" }
        world.serve(nil, at: paths[0])
        world.serve(try #require(world["/site/" + paths[1]]) + Data(" ".utf8), at: paths[1])
        world.serve(world["/data/publication/r1/manifests/1.1.json"], at: "\(folder)/manifest.json")
        world.serve(Data("x".utf8), at: "\(folder)/root/2.json")
        world.fail("\(folder)/root/1.json")
        let found = await siteCheck()
        #expect(found.status == 1)
        #expect(found.standardError.split(separator: "\n").map(String.init) == [
            "error: \(paths[0]): missing",
            "error: \(paths[1]): served with other bytes",
            "error: \(folder)/root/1.json: no answer",
            "error: \(folder)/manifest.json: served with other bytes",
            "error: \(folder)/root/2.json: there, and no signed message names it",
        ])
    }

    @Test("A folder that is wrong is not compared with the site, and an address that is not a site is refused")
    func noComparison() async throws {
        try await published()
        #expect(await world.run("monitor", "--folder", "/site", "--site", "http://bank.example").standardError
            .contains("http://bank.example: not https://"))
        world.write(Data(), "/site/\(folder)/index.html")
        #expect(await siteCheck().status == 1)
        #expect(world.asked.isEmpty)
    }
}
