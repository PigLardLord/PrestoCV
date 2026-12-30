import Crypto
import Foundation
import PhraseBankPublishing
import PhraseBankUpdates
import Testing

@Suite("Phrase bank tool - root messages")
struct RootMessageTests {
    private let world = World()

    private func stop(_ keep: String...) async throws -> CommandOutcome {
        world.write(nil, "/root.json")
        let made = await PhraseBankCommand.run(
            ["root-stop", "--generation", "1", "--recovery-key", "/recovery.pub", "--data", World.data, "--out",
             "/root.json"] + (keep.isEmpty ? [] : ["--keep"] + keep), edge: world)
        guard made.status == 0 else { return made }
        try world.signRoot("/root.json", as: "/root.sig")
        return await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig")
    }

    private func recoveryKey() throws -> BankKey {
        try BankKey(publicKey: world.recovery.publicKey.x963Representation, cryptography: world.cryptography)
    }

    private func message(_ epoch: Int) throws -> RootMessage {
        try RootMessage(
            verifying: try #require(world["/data/publication/r1/root/\(epoch).json"]), by: try recoveryKey(),
            epoch: epoch, cryptography: world.cryptography)
    }

    @Test("A key, a stop and a new key are messages that a device verifies, each at the next epoch")
    func chain() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let first = Phone(), second = Phone(epoch: 3)
        try world.expect(try await world.name(first))
        try world.expect(try await stop())
        try world.expect(try await world.name(second))
        func key(_ phone: Phone) throws -> BankKey {
            try BankKey(publicKey: phone.key.publicKey.x963Representation, cryptography: world.cryptography)
        }
        #expect(try message(1).action == .key(try key(first)))
        #expect(try message(2).action == .stop(approved: [try world.newest()]))
        #expect(try message(3).action == .key(try key(second)))
    }

    @Test("Preparing a key prints its fingerprint, for the comparison with the phone's screen")
    func keyFingerprint() async throws {
        let phone = Phone()
        world.write(phone.key.publicKey.x963Representation, "/signing.pub")
        let made = await world.run("root-key", "--public-key", "/signing.pub", "--out", "/root.json")
        let key = try BankKey(publicKey: phone.key.publicKey.x963Representation, cryptography: world.cryptography)
        #expect(made.standardOutput.contains("fingerprint of the key \(key.fingerprint.grouped)\n"))
    }

    @Test("A key named by any earlier message is refused, after a stop too")
    func earlierKey() async throws {
        let first = Phone(), second = Phone(epoch: 2)
        try world.expect(try await world.name(first))
        #expect(try await world.name(first).standardError.contains("root message 1 named this key already"))
        try world.expect(try await world.name(second))
        try world.expect(try await stop())
        #expect(try await world.name(first).standardError.contains("root message 1 named this key already"))
        #expect(try await world.name(second).standardError.contains("root message 2 named this key already"))
    }

    /// Puts a signed message straight into the repository, past the tool's checks; gives its size.
    @discardableResult
    private func sign(_ action: RootMessageContent.Action, _ epoch: Int) throws -> Int {
        let content = try RootMessageContent(epoch: epoch, action: action, cryptography: world.cryptography)
        let message = try UnsignedBankMessage(content.payload, as: .rootMessage)
        let signature = try world.recovery.signature(for: message.signedBytes).rawRepresentation
        let envelope = try message.envelope(
            signature: signature, by: try recoveryKey(), cryptography: world.cryptography)
        world.write(envelope, "/data/publication/r1/root/\(epoch).json")
        return envelope.count
    }

    @Test("A chain with no room for a key and a full stop after it takes no key, and still takes a stop")
    func fullChain() async throws {
        let key = try BankKey(publicKey: Phone().key.publicKey.x963Representation, cryptography: world.cryptography)
        var size = try sign(.key(key), 1), epoch = 1
        let hashes = Set((0..<BankLimits.entries).map { BankHash(of: Data("\($0)".utf8), by: world.cryptography) })
        while size + BankLimits.rootMessage <= BankLimits.chain {
            epoch += 1
            size += try sign(.stop(approved: hashes), epoch)
        }
        #expect(try await world.name(Phone()).standardError.contains("a new recovery key is due"))
        try world.expect(try await stop())
        #expect(world["/data/publication/r1/root/\(epoch + 1).json"] != nil)
    }

    @Test("A chain over its limit is refused when it is read")
    func chainSize() async throws {
        let key = try BankKey(publicKey: Phone().key.publicKey.x963Representation, cryptography: world.cryptography)
        var size = try sign(.key(key), 1), epoch = 1
        let hashes = Set((0..<BankLimits.entries).map { BankHash(of: Data("\($0)".utf8), by: world.cryptography) })
        while size <= BankLimits.chain {
            epoch += 1
            size += try sign(.stop(approved: hashes), epoch)
        }
        #expect(await world.run("check").standardError
            == "error: publication/r1/root/\(epoch).json: refused: chainTooLong\n")
    }

    @Test("No root message is made for an epoch that the branch has already, in a clone that is behind it")
    func mergedEpoch() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        try world.expect(try await world.name(Phone()))
        let behind = world.files(in: World.data)
        try world.expect(try await stop())
        let payload = world["/root.json"], signature = world["/root.sig"]
        _ = world.merge()
        world.restore(behind)
        let refusal = "error: publication/r1/root/2.json: \(World.branch) has this root message already; "
            + "bring the clone up to date\n"
        #expect(try await stop().standardError == refusal)
        #expect(try await world.name(Phone(epoch: 2)).standardError == refusal)
        world.write(payload, "/root.json")
        world.write(signature, "/root.sig")
        #expect(await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig").standardError
            == refusal)
        #expect(world["/data/publication/r1/root/2.json"] == nil)
    }

    @Test("A chain in the repository that names a key twice, or starts with a stop, is refused by every step")
    func brokenChain() async throws {
        let key = try BankKey(
            publicKey: Phone().key.publicKey.x963Representation, cryptography: world.cryptography)
        try sign(.key(key), 1)
        try sign(.key(key), 2)
        #expect(await world.run("check").standardError.contains("root message 1 named this key already"))
        world.write(nil, "/data/publication/r1/root/2.json")
        try sign(.stop(approved: []), 1)
        #expect(await world.run("check").standardError.contains("the first root message has to be a key"))
    }

    @Test("A stop needs a key before it, and keeps only files of the approved list")
    func stops() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        #expect(try await stop().standardError.contains("the first root message has to be a key"))
        try world.expect(try await world.name(Phone()))
        let other = String(repeating: "a", count: 64)
        #expect(try await stop(other).standardError == "error: \(other): the approved list does not hold this file\n")
        let old = try world.newest()
        world.text(["l1": "Una"])
        try world.expect(await world.run("build"))
        try world.expect(try await stop(old.hex))
        #expect(try message(2).action == .stop(approved: [old]))
    }

    @Test("A payload of another epoch, edited, or a public key that is not one makes no message")
    func payloads() async throws {
        try world.expect(try await world.name(Phone()))
        // The first message, signed and in the repository, comes again.
        #expect(await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig").standardError
            .contains("refused: epoch"))
        let phone = Phone(epoch: 2)
        world.write(phone.key.publicKey.x963Representation, "/signing.pub")
        try world.expect(await world.run("root-key", "--public-key", "/signing.pub", "--out", "/next.json"))
        world.write(try #require(world["/next.json"]) + Data("\n".utf8), "/edited.json")
        try world.signRoot("/edited.json", as: "/edited.sig")
        #expect(await world.run("root-envelope", "--payload", "/edited.json", "--signature", "/edited.sig")
            .standardError == "error: payload: refused: syntax\n")
        world.write(Data([0x04] + [UInt8](repeating: 1, count: 64)), "/off.pub")
        #expect(await world.run("root-key", "--public-key", "/off.pub", "--out", "/off.json").standardError
            == "error: the public key: refused: field(\"publicKey\")\n")
        #expect(world["/off.json"] == nil)
    }

    // MARK: The signature OpenSSL writes

    @Test("A signature by another key than the recovery key, or over another message, is refused")
    func otherSigner() async throws {
        let phone = Phone()
        world.write(phone.key.publicKey.x963Representation, "/signing.pub")
        try world.expect(await world.run("root-key", "--public-key", "/signing.pub", "--out", "/root.json"))
        let payload = try #require(world["/root.json"])
        func envelope(_ signature: P256.Signing.ECDSASignature) async -> String {
            world.write(signature.derRepresentation, "/x.sig")
            return await world.run("root-envelope", "--payload", "/root.json", "--signature", "/x.sig").standardError
        }
        let signed = Data("PrestoCV phrase bank root v1\n".utf8) + payload
        #expect(await envelope(try phone.key.signature(for: signed)) == "error: payload: refused: signature\n")
        #expect(await envelope(try world.recovery.signature(for: payload)) == "error: payload: refused: signature\n")
        let manifest = Data("PrestoCV phrase bank v1\n".utf8) + payload
        #expect(await envelope(try world.recovery.signature(for: manifest)) == "error: payload: refused: signature\n")
        #expect(await envelope(try world.recovery.signature(for: signed)).isEmpty)
    }

    @Test("Every signature reads the same from DER as from its raw form, the short integers too")
    func shortIntegers() async throws {
        world.write(Phone().key.publicKey.x963Representation, "/signing.pub")
        try world.expect(await world.run("root-key", "--public-key", "/signing.pub", "--out", "/root.json"))
        let signed = Data("PrestoCV phrase bank root v1\n".utf8) + (try #require(world["/root.json"]))
        var lengths: Set<Int> = []
        // One signature in 128 has an integer of 31 bytes or fewer.
        while lengths.count < 4 {
            let signature = try world.recovery.signature(for: signed), der = signature.derRepresentation
            guard lengths.insert(der.count).inserted else { continue }
            world.write(der, "/root.sig")
            world.write(nil, "/data/publication/r1/root/1.json")
            try world.expect(await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig"))
            let envelope = String(decoding: try #require(world["/data/publication/r1/root/1.json"]), as: UTF8.self)
            #expect(envelope.contains(signature.rawRepresentation.base64EncodedString()))
        }
    }

    /// Forms of the signature (1, 1) that a lax reader may take.
    static let lax: [String: [UInt8]] = [
        "nothing": [],
        "a head alone": [0x30],
        "another tag": [0x31, 6, 2, 1, 1, 2, 1, 1],
        "a long length": [0x30, 0x81, 6, 2, 1, 1, 2, 1, 1],
        "an indefinite length": [0x30, 0x80, 2, 1, 1, 2, 1, 1, 0, 0],
        "a byte after the sequence": [0x30, 6, 2, 1, 1, 2, 1, 1, 0],
        "a byte in the sequence": [0x30, 7, 2, 1, 1, 2, 1, 1, 0],
        "a length past the end": [0x30, 6, 2, 1, 1, 2, 2, 1],
        "one integer": [0x30, 3, 2, 1, 1],
        "three integers": [0x30, 9, 2, 1, 1, 2, 1, 1, 2, 1, 1],
        "an empty integer": [0x30, 5, 2, 0, 2, 1, 1],
        "a negative integer": [0x30, 6, 2, 1, 0x81, 2, 1, 1],
        "a zero in front": [0x30, 7, 2, 2, 0, 1, 2, 1, 1],
        "a zero": [0x30, 6, 2, 1, 0, 2, 1, 1],
        "another tag inside": [0x30, 6, 3, 1, 1, 2, 1, 1],
        "33 bytes with no zero": [0x30, 38, 2, 33, 1] + [UInt8](repeating: 1, count: 32) + [2, 1, 1],
    ]

    @Test("A signature that is not one strict DER sequence of two integers is refused as such",
          arguments: lax.keys.sorted())
    func strictForm(_ name: String) async throws {
        world.write(Phone().key.publicKey.x963Representation, "/signing.pub")
        try world.expect(await world.run("root-key", "--public-key", "/signing.pub", "--out", "/root.json"))
        world.write(Data(try #require(Self.lax[name])), "/root.sig")
        let refused = await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig")
        #expect(refused.standardError == "error: the signature is not one strict DER sequence of two integers\n")
        world.write(Data([0x30, 6, 2, 1, 1, 2, 1, 1]), "/root.sig")
        let read = await world.run("root-envelope", "--payload", "/root.json", "--signature", "/root.sig")
        #expect(read.standardError == "error: payload: refused: signature\n")
    }
}
