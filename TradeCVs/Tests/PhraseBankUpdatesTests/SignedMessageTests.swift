import Foundation
@testable import PhraseBankUpdates
import Testing

private let cryptography = StandInCryptography()

/// One change of a good payload, and its refusal.
struct ChangedPayload: Sendable, CustomTestStringConvertible {
    let testDescription: String
    let old: String
    let new: String
    let refusal: BankRefusal

    init(_ name: String, _ old: String, _ new: String, _ refusal: BankRefusal) {
        testDescription = name
        self.old = old
        self.new = new
        self.refusal = refusal
    }

    func applied(to payload: String) throws -> String {
        try #require(payload.components(separatedBy: old).count == 2, "the payload holds \(old) not once")
        return payload.replacingOccurrences(of: old, with: new)
    }

    static let maximum = 9_007_199_254_740_991
    static let manifest = [
        ChangedPayload("another format", #""format":1"#, #""format":2"#, .field("format")),
        ChangedPayload("an epoch of 0", #""epoch":3"#, #""epoch":0"#, .field("epoch")),
        ChangedPayload(
            "an epoch past the numbers of JSON", #""epoch":3"#, #""epoch":\#(maximum + 1)"#, .field("epoch")),
        ChangedPayload("a version of 0", #""version":2"#, #""version":0"#, .field("version")),
        ChangedPayload(
            "a version past the numbers of JSON", #""version":2"#, #""version":\#(maximum + 1)"#, .field("version")),
        ChangedPayload("a version in quotes", #""version":2"#, #""version":"2""#, .field("version")),
        ChangedPayload("a version written as a fraction", #""version":2"#, #""version":2.0"#, .syntax),
        ChangedPayload("version 1 with a manifest before it", #""version":2"#, #""version":1"#, .field("previous")),
        ChangedPayload("a later version with none", "\"\(hash(0xABC))\"", "null", .field("previous")),
        ChangedPayload("a short fingerprint", hash(0xABC), "abc", .field("previous")),
        ChangedPayload("a source of 39 digits", Payload.source, String(Payload.source.dropLast()), .field("source")),
        ChangedPayload("a source in capitals", Payload.source, Payload.source.uppercased(), .field("source")),
        ChangedPayload("no source", #""source":"\#(Payload.source)","#, "", .field("source")),
        ChangedPayload("a key it does not know", #""format":1"#, #""format":1,"note":1"#, .unknownKey),
        ChangedPayload("a key twice", #""format":1"#, #""format":1,"format":1"#, .repeatedKey),
        ChangedPayload("a key of an entry it does not know", #""revision":7"#, #""revision":7,"build":1"#, .unknownKey),
        ChangedPayload("a key of an entry twice", #""revision":7"#, #""revision":7,"revision":8"#, .repeatedKey),
        ChangedPayload("an entry with no size", #","bytes":70"#, "", .field("bytes")),
        ChangedPayload("a market in lowercase", "de-DE", "de-de", .field("market")),
        ChangedPayload("a market in capitals", "de-DE", "DE-DE", .field("market")),
        ChangedPayload("a market with no hyphen", "de-DE", "de_DE", .field("market")),
        ChangedPayload("a market with more after it", "de-DE", "de-DEU", .field("market")),
        ChangedPayload("a part with a slash", "extra", "ex/ra", .field("part")),
        ChangedPayload("an empty part", "extra", "", .field("part")),
        ChangedPayload("a part of 33 letters", "extra", String(repeating: "a", count: 33), .field("part")),
        ChangedPayload("a revision of 0", #""revision":7"#, #""revision":0"#, .field("revision")),
        ChangedPayload("a schema of 0", #""schema":9"#, #""schema":0"#, .field("schema")),
        ChangedPayload("a hash in capitals", hash(0xAF), hash(0xAF).uppercased(), .field("sha256")),
        ChangedPayload("a hash with a line feed after it", hash(0xAF), hash(0xAF) + #"\n"#, .field("sha256")),
        ChangedPayload("a hash twice", hash(0xAF), hash(1), .field("sha256")),
        ChangedPayload("an empty file", #""bytes":70"#, #""bytes":0"#, .field("bytes")),
        ChangedPayload("a file over the limit", #""bytes":70"#, #""bytes":1001"#, .field("bytes")),
        ChangedPayload("an older revision first", #""revision":2"#, #""revision":4"#, .field("revision")),
        ChangedPayload("a revision twice", #""revision":2"#, #""revision":3"#, .field("revision")),
    ]
}

@Suite("Phrase bank updates - the envelope and the manifest")
struct ManifestTests {
    static let entries = [
        WrittenEntry(revision: 3, sha256: hash(1)), WrittenEntry(revision: 2, sha256: hash(2)),
        WrittenEntry(market: "de-DE", part: "extra", revision: 7, schema: 9, sha256: hash(0xAF), bytes: 70),
    ]
    static let payload = Payload.manifest(epoch: 3, version: 2, entries)

    private func read(_ envelope: Data, by signer: Signer) throws -> BankManifest {
        try BankManifest(verifying: envelope, by: signer.key, fileLimit: 1_000, cryptography: cryptography)
    }

    @Test("A signed manifest is read, with an entry of a market, part and schema this version does not know")
    func reads() throws {
        let signer = try Signer(1)
        let manifest = try read(signer.manifest(Self.payload), by: signer)
        #expect(manifest.epoch == 3)
        #expect(manifest.version == 2)
        #expect(manifest.files.map(\.revision) == [3, 2, 7])
        #expect(manifest.files.last?.schema == 9)
        let signed = Data(("PrestoCV phrase bank v1\n" + Self.payload).utf8)
        #expect(manifest.fingerprint == BankHash(of: signed, by: cryptography))
    }

    @Test("Revisions fall within one market and part, whatever those of the others are")
    func revisions() throws {
        let signer = try Signer(1)
        let entries = [
            WrittenEntry(revision: 2, sha256: hash(1)), WrittenEntry(market: "de-DE", revision: 3, sha256: hash(2)),
            WrittenEntry(part: "open", revision: 4, sha256: hash(3)), WrittenEntry(revision: 1, sha256: hash(4)),
        ]
        let payload = Payload.manifest(epoch: 1, version: 2, entries)
        #expect(try read(signer.manifest(payload), by: signer).files.map(\.revision) == [2, 3, 4, 1])
    }

    @Test("A signed payload that breaks a rule is refused whole", arguments: ChangedPayload.manifest)
    func refuses(row: ChangedPayload) throws {
        let signer = try Signer(1)
        let envelope = signer.manifest(try row.applied(to: Self.payload))
        #expect(throws: row.refusal) { try read(envelope, by: signer) }
        #expect(throws: row.refusal) {
            try BankManifest(bundled: envelope, fileLimit: 1_000, cryptography: cryptography)
        }
    }

    @Test("A changed byte, another key and a signature of another kind of message are refused")
    func refusesUnsigned() throws {
        let signer = try Signer(1), other = try Signer(2)
        let text = String(decoding: signer.manifest(Self.payload), as: UTF8.self)
        let tampered = Data(text.replacingOccurrences(of: #"\"bytes\":70"#, with: #"\"bytes\":71"#).utf8)
        #expect(tampered != Data(text.utf8))
        #expect(throws: BankRefusal.signature) { try read(tampered, by: signer) }
        #expect(throws: BankRefusal.signature) { try read(other.manifest(Self.payload), by: signer) }
        #expect(throws: BankRefusal.signature) { try read(signer.root(Self.payload), by: signer) }
    }

    @Test("The signature is checked before the payload is parsed")
    func verifiesFirst() throws {
        let signer = try Signer(1), other = try Signer(2)
        #expect(throws: BankRefusal.signature) { try read(other.manifest("not JSON"), by: signer) }
        #expect(throws: BankRefusal.syntax) { try read(signer.manifest("not JSON"), by: signer) }
    }

    @Test("The key id is only a label: a wrong one refuses nothing, a badly written one does")
    func label() throws {
        let signer = try Signer(1)
        let name = "PrestoCV phrase bank v1"
        _ = try read(signer.envelope(Self.payload, as: name, label: "0123456789abcdef"), by: signer)
        for label in ["", "0123456789abcde", "0123456789ABCDEF", "0123456789abcdefg"] {
            #expect(throws: BankRefusal.field("key"), "\(label)") {
                try read(signer.envelope(Self.payload, as: name, label: label), by: signer)
            }
        }
    }

    @Test("An envelope with an unknown key, a key twice, a missing key or a badly written signature is refused")
    func envelopes() throws {
        let signer = try Signer(1)
        let good = String(decoding: signer.manifest(Self.payload), as: UTF8.self)
        func envelope(_ old: String, _ new: String) throws -> Data {
            try #require(good.contains(old))
            return Data(good.replacingOccurrences(of: old, with: new).utf8)
        }
        let label = "\"key\":\"\(signer.key.id)\""
        #expect(throws: BankRefusal.unknownKey) { try read(try envelope(label, label + ",\"note\":1"), by: signer) }
        #expect(throws: BankRefusal.repeatedKey) { try read(try envelope(label, label + "," + label), by: signer) }
        #expect(throws: BankRefusal.field("key")) { try read(try envelope(label + ",", ""), by: signer) }
        let short = Data(repeating: 1, count: 63).base64EncodedString()
        for signature in [short, "====", "a b", String(repeating: "A", count: 85) + "B=="] {
            let text = "{\"payload\":\"{}\",\(label),\"signature\":\"\(signature)\"}"
            #expect(throws: BankRefusal.field("signature"), "\(signature)") { try read(Data(text.utf8), by: signer) }
        }
    }

    @Test("A manifest one byte over its limit is refused unparsed; at the limit it is read")
    func size() throws {
        let signer = try Signer(1)
        let good = signer.manifest(Self.payload)
        let full = good + Data(repeating: 0x20, count: BankLimits.manifest - good.count)
        _ = try read(full, by: signer)
        #expect(throws: BankRefusal.tooLarge) { try read(full + [0x20], by: signer) }
    }

    @Test("A manifest with everything at its most fits its limit, and one entry more is refused")
    func largest() throws {
        #expect(BankLimits.manifest == 327_680)
        let signer = try Signer(1)
        let most = ChangedPayload.maximum
        let part = String(repeating: "a", count: 32)
        let entries = (0...1_000).map {
            WrittenEntry(part: part, revision: most - $0, schema: most, sha256: hash($0), bytes: most)
        }
        func read(_ count: Int) throws -> BankManifest {
            let payload = Payload.manifest(epoch: most, version: most, Array(entries.prefix(count)))
            return try BankManifest(
                verifying: signer.manifest(payload), by: signer.key, fileLimit: most, cryptography: cryptography)
        }
        #expect(try read(1_000).files.count == 1_000)
        #expect(throws: BankRefusal.field("files")) { try read(1_001) }
    }
}

@Suite("Phrase bank updates - the root messages")
struct RootMessageTests {
    private func read(_ payload: String) throws -> RootMessage {
        let recovery = try Signer(100)
        return try RootMessage(verifying: recovery.root(payload), by: recovery.key, cryptography: cryptography)
    }

    @Test("A key and a stop are read")
    func reads() throws {
        let signer = try Signer(2)
        let key = try read(Payload.key(epoch: 2, signer)), stop = try read(Payload.stop(epoch: 3, approved: [1, 2]))
        #expect(key.epoch == 2)
        #expect(key.action == .key(signer.key))
        #expect(stop.epoch == 3)
        #expect(stop.action == .stop(approved: Set([1, 2].compactMap { BankHash(hash($0)) })))
    }

    @Test("A key that breaks a rule is refused")
    func refusesKeys() throws {
        let signer = try Signer(2)
        let good = Payload.key(epoch: 2, signer)
        let written = signer.publicKey.base64EncodedString()
        func bytes(_ bytes: [UInt8]) -> String { Data(bytes).base64EncodedString() }
        let ones = [UInt8](repeating: 2, count: 63)
        for row in [
            ChangedPayload("another format", #""format":1"#, #""format":2"#, .field("format")),
            ChangedPayload("an epoch of 0", #""epoch":2"#, #""epoch":0"#, .field("epoch")),
            ChangedPayload("another action", #""action":"key""#, #""action":"renew""#, .field("action")),
            ChangedPayload("no action", #""action":"key","#, "", .field("action")),
            ChangedPayload("a stop's field", #""format":1"#, #""format":1,"approved":[]"#, .unknownKey),
            ChangedPayload("a key twice", #""format":1"#, #""format":1,"format":1"#, .repeatedKey),
            ChangedPayload("another key's id", signer.key.id, try Signer(3).key.id, .field("id")),
            ChangedPayload("64 bytes", written, bytes([4] + ones), .field("publicKey")),
            ChangedPayload("a first byte of 2", written, bytes([2] + ones + [2]), .field("publicKey")),
            ChangedPayload("a point off the curve", written, bytes([4] + ones + [0xFF]), .field("publicKey")),
            ChangedPayload("no base64", written, "?", .field("publicKey")),
            // As `JSONDecoder` would take it: Swift holds the Kelvin sign equal to the letter K.
            ChangedPayload("a key that only looks right", "publicKey", "public\u{212A}ey", .unknownKey),
        ] {
            #expect(throws: row.refusal, "\(row.testDescription)") { try read(try row.applied(to: good)) }
        }
    }

    @Test("A stop that breaks a rule is refused")
    func refusesStops() throws {
        let good = Payload.stop(epoch: 3, approved: [1, 2])
        for row in [
            ChangedPayload("a hash twice", hash(2), hash(1), .field("approved")),
            ChangedPayload("a hash in capitals", hash(2), hash(0xAF).uppercased(), .field("approved")),
            ChangedPayload("a number", "\"\(hash(2))\"", "2", .field("approved")),
            ChangedPayload("a key's field", #""format":1"#, #""format":1,"key":{}"#, .unknownKey),
        ] {
            #expect(throws: row.refusal, "\(row.testDescription)") { try read(try row.applied(to: good)) }
        }
    }

    @Test("A stop of 1,000 hashes fits its limit, and one hash more is refused")
    func largest() throws {
        #expect(BankLimits.rootMessage == 98_304)
        let stop = try read(Payload.stop(epoch: ChangedPayload.maximum, approved: Array(0..<1_000)))
        #expect(stop.epoch == ChangedPayload.maximum)
        #expect(throws: BankRefusal.field("approved")) { try read(Payload.stop(epoch: 3, approved: Array(0...1_000))) }
    }

    @Test("A signing key signs no root message, and a manifest's signature is not a root message's")
    func signatures() throws {
        let recovery = try Signer(100)
        let payload = Payload.stop(epoch: 2, approved: [])
        for envelope in [try Signer(1).root(payload), recovery.manifest(payload)] {
            #expect(throws: BankRefusal.signature) {
                try RootMessage(verifying: envelope, by: recovery.key, cryptography: cryptography)
            }
        }
    }
}
