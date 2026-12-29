import BankSigning
import Crypto
import Foundation
import PhraseBankPublishing
import PhraseBankUpdates
import Synchronization
import Testing

/// The phone under the signing app's desk, in the memory of one test, with real P-256 keys of its own.
private final class OwnersPhone: KeyCustody, KeyRecordItem, SignedFiles, SampleDraw {
    private struct State {
        var item: Data?
        var files: [BankHash: Data] = [:]
    }

    private let state = Mutex(State())

    func makeKey() async throws -> MadeKey {
        let key = P256.Signing.PrivateKey()
        return MadeKey(privateKey: key.rawRepresentation, publicKey: key.publicKey.x963Representation)
    }

    func signature(of message: Data, by privateKey: Data, reason: String) async throws -> Data {
        try P256.Signing.PrivateKey(rawRepresentation: privateKey).signature(for: message).rawRepresentation
    }

    func load() async throws -> Data? { state.withLock { $0.item } }
    func save(_ bytes: Data) async throws { state.withLock { $0.item = bytes } }
    func bytes(of name: BankHash, limit: Int) async throws -> Data? {
        state.withLock { $0.files[name].map { Data($0.prefix(limit + 1)) } }
    }
    func write(_ bytes: Data, as name: BankHash) async throws { state.withLock { $0.files[name] = bytes } }
    func removeAll(but names: Set<BankHash>) async throws {
        state.withLock { $0.files = $0.files.filter { names.contains($0.key) } }
    }
    func order(of count: Int) -> [Int] { Array(0..<count) }
}

/// What the tool writes the signing app reads, and the other way round, over whole publications (ADR 0048, section 8).
@Suite("Phrase bank tool - with the signing app")
struct SigningAppTests {
    private let world = World()
    private let desk: SigningDesk

    init() throws {
        let phone = OwnersPhone()
        let pin = try RecoveryPin(
            generation: 1, publicKey: world.recovery.publicKey.x963Representation, cryptography: world.cryptography)
        desk = SigningDesk(
            recovery: pin, cryptography: world.cryptography, custody: phone, item: phone, files: phone, draw: phone)
    }

    /// Makes the app's key, names it with the tool and the paper key, and imports the message in the app.
    private func nameKey() async throws -> KeyStanding {
        guard case .waiting(let key) = try await desk.makeKey(replacing: nil) else { throw DeskRefusal.notReady }
        try world.expect(try await world.name(publicKey: key.publicKey))
        let message = try #require(world[World.data + "/publication/r1/root/1.json"])
        return try await desk.importRootMessage(message)
    }

    /// A publication from the texts to the committed manifest, with the report the owner reads beside the app.
    private func publish() async throws -> (report: String, publication: Publication, manifest: Data) {
        try world.expect(await world.run("build"))
        world.write(nil, "/report.md")
        try world.expect(await world.run("report", "--out", "/report.md"))
        let commit = world.merge()
        try world.expect(await world.run("rebuild", "--commit", commit, "--out", "/out"))
        guard case .ready(_, let epoch, let last) = try await desk.standing() else { throw DeskRefusal.notReady }
        let name = "/out/\(epoch).\((last?.manifest.version ?? 0) + 1)"
        let publication = try await desk.review(try #require(world[name + ".signing.json"]))
        let signed = try await desk.sign(publication, reason: "test")
        world.write(signed.signature, "/manifest.sig")
        try world.expect(await world.run(
            "envelope", "--payload", name + ".payload.json", "--signature", "/manifest.sig"))
        let report = String(decoding: try #require(world["/report.md"]), as: UTF8.self)
        return (report, publication, signed.manifest.envelope)
    }

    /// The numbers of each section of a report, in its order.
    private func numbers(in report: String) -> [[Int]] {
        let names = [
            "lines added", "lines changed", "lines removed", "trades added",
            "trades changed (names, occupations, needs, close trade, qualifications, which lines or their order)",
            "trades removed",
        ]
        return report.components(separatedBy: "\n## ").dropFirst().compactMap { section in
            let numbers = names.compactMap { name -> Int? in
                guard let start = section.range(of: "\n- \(name): ") else { return nil }
                return Int(section[start.upperBound...].prefix { $0.isNumber })
            }
            return numbers.isEmpty ? nil : numbers
        }
    }

    private func numbers(of publication: Publication) -> [[Int]] {
        publication.changes.map { file in
            let changes = file.changes
            return [changes.added.count, changes.changed.count, changes.removed.count, changes.addedTrades.count,
                    changes.changedTrades.count, changes.removedTrades.count]
        }
    }

    @Test("The app signs two publications of the tool, whose reports have the app's numbers and whose envelopes pass")
    func publications() async throws {
        world.text(["l1": "Uno", "l2": "Due", "l3": "Tre"])
        world.text(["o1": "Aperta"], part: "open")
        try world.expect(await world.run("build"))
        guard case .ready(_, 1, nil) = try await nameKey() else {
            Issue.record("the key is not ready")
            return
        }
        let first = try await publish()
        #expect(numbers(of: first.publication) == [[3, 0, 0, 1, 0, 0], [1, 0, 0, 1, 0, 0]])
        #expect(numbers(in: first.report) == numbers(of: first.publication))
        #expect(world[World.data + "/publication/r1/manifests/1.1.json"] == first.manifest)

        world.text(["l1": "Uno nuovo", "l3": "Tre", "l4": "Quattro", "l5": "Cinque"])
        let second = try await publish()
        #expect(numbers(of: second.publication) == [[2, 1, 1, 0, 1, 0]])
        #expect(numbers(in: second.report) == numbers(of: second.publication))
        #expect(world[World.data + "/publication/r1/manifests/1.2.json"] == second.manifest)
    }

    @Test("The bytes the app signs are the rebuilt payload's, with the fingerprint the tool prints")
    func fingerprint() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        _ = try await nameKey()
        let commit = world.merge()
        let rebuilt = await world.run("rebuild", "--commit", commit, "--out", "/out")
        try world.expect(rebuilt)
        let publication = try await desk.review(try #require(world["/out/1.1.signing.json"]))
        #expect(publication.source == commit)
        #expect(rebuilt.standardOutput.contains(publication.fingerprint.grouped))
        let payload = String(decoding: try #require(world["/out/1.1.payload.json"]), as: UTF8.self)
        let message = try UnsignedBankMessage(payload, as: .manifest)
        #expect(message.fingerprint(by: world.cryptography) == publication.fingerprint)
    }
}
