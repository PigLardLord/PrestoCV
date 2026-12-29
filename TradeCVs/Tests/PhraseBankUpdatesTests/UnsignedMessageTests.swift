import Foundation
import PhraseBankUpdates
import Testing

private let cryptography = StandInCryptography()

private func hashOf(_ number: Int) throws -> BankHash { try #require(BankHash(hash(number))) }

/// An entry of the Italian curated part.
private func entry(_ number: Int, revision: Int, part: String = "curated", bytes: Int = 100) throws -> BankEntry {
    BankEntry(
        market: "it-IT", part: part, revision: revision, schema: 1, hash: try hashOf(number), bytes: bytes)
}

@Suite("Phrase bank updates - messages to be signed")
struct UnsignedMessageTests {
    private let signer: Signer
    private let recovery: Signer

    init() throws {
        signer = try Signer(1)
        recovery = try Signer(9)
    }

    private func content(
        epoch: Int = 1, version: Int = 1, previous: BankHash? = nil, _ files: [BankEntry]
    ) throws -> BankManifestContent {
        try BankManifestContent(
            epoch: epoch, version: version, previous: previous, source: Payload.source, files: files)
    }

    private func signed(_ content: BankManifestContent) throws -> BankManifest {
        try BankManifest(
            verifying: signer.manifest(content.payload), by: signer.key, fileLimit: 1_000, cryptography: cryptography)
    }

    // MARK: The written form

    @Test("A manifest is written as the ADR shows it, and a device reads it")
    func manifestForm() throws {
        let content = try content(version: 2, previous: try hashOf(0xABC), [try entry(1, revision: 3)])
        #expect(content.payload == Payload.manifest(epoch: 1, version: 2, [WrittenEntry(revision: 3)]))
        #expect(try signed(content).content == content)
        #expect(try BankManifestContent(payload: content.payload) == content)
    }

    @Test("Both root messages are written as the ADR shows them, a stop with its hashes sorted")
    func rootForms() throws {
        let key = try RootMessageContent(epoch: 2, action: .key(signer.key), cryptography: cryptography)
        #expect(key.payload == Payload.key(epoch: 2, signer))
        let approved = Set(try [3, 1, 2].map(hashOf))
        let stop = try RootMessageContent(epoch: 3, action: .stop(approved: approved), cryptography: cryptography)
        #expect(stop.payload == Payload.stop(epoch: 3, approved: [1, 2, 3]))
        for content in [key, stop] {
            #expect(try RootMessageContent(payload: content.payload, cryptography: cryptography) == content)
        }
    }

    @Test("A payload to be signed has one form: the same words with a space are refused, though a device reads them")
    func oneForm() throws {
        let manifest = try content([try entry(1, revision: 1)]).payload
        #expect(throws: BankRefusal.syntax) { try BankManifestContent(payload: manifest + " ") }
        let stop = Payload.stop(epoch: 3, approved: [2, 1])
        #expect(throws: BankRefusal.syntax) { try RootMessageContent(payload: stop, cryptography: cryptography) }
    }

    @Test("A manifest that breaks a rule of the reading is not made")
    func rules() throws {
        let one = try entry(1, revision: 1)
        #expect(throws: BankRefusal.field("previous")) { try content(version: 2, [one]) }
        #expect(throws: BankRefusal.field("previous")) { try content(previous: try hashOf(1), [one]) }
        #expect(throws: BankRefusal.field("sha256")) { try content([try entry(1, revision: 2), one]) }
        #expect(throws: BankRefusal.field("revision")) { try content([one, try entry(2, revision: 2)]) }
        #expect(throws: BankRefusal.field("bytes")) { try content([try entry(1, revision: 1, bytes: 0)]) }
    }

    // MARK: What a list changes

    @Test("Each new file is compared with the one before it, by market and part, the oldest first")
    func newFiles() throws {
        let open = try entry(9, revision: 4, part: "open")
        let one = try entry(1, revision: 1), two = try entry(2, revision: 2), three = try entry(3, revision: 3)
        let changes = BankListChanges(from: [open, one], to: [open, three, two])
        #expect(changes.listed == [three, two])
        #expect(changes.leftOut == [one])
        #expect(changes.steps.map(\.old) == [one, two])
        #expect(changes.steps.map(\.new) == [two, three])
        let first = BankListChanges(from: [], to: [open, one])
        #expect(first.steps.map(\.part) == ["curated", "open"])
        #expect(first.steps.map(\.old) == [nil, nil])
    }

    @Test("A newest file left out is compared with what is left, and an older one left out changes no line")
    func filesLeftOut() throws {
        let one = try entry(1, revision: 1), two = try entry(2, revision: 2)
        let back = BankListChanges(from: [two, one], to: [one])
        #expect(back.steps.map(\.old) == [two])
        #expect(back.steps.map(\.new) == [one])
        #expect(BankListChanges(from: [two], to: []).steps.map(\.new) == [nil])
        let older = BankListChanges(from: [two, one], to: [two])
        #expect(older.steps.isEmpty)
        #expect(older.leftOut == [one])
        #expect(BankListChanges(from: [two, one], to: [two, one]).leftOut.isEmpty)
    }

    // MARK: The envelope

    @Test("The envelope of a signature is one a device reads, with the same fingerprint")
    func envelope() throws {
        let message = try UnsignedBankMessage(try content([try entry(1, revision: 1)]).payload, as: .manifest)
        let signature = StandInCryptography.sign(message.signedBytes, with: signer.publicKey)
        let envelope = try message.envelope(signature: signature, by: signer.key, cryptography: cryptography)
        let read = try BankManifest(
            verifying: envelope, by: signer.key, fileLimit: 1_000, cryptography: cryptography)
        #expect(read.fingerprint == message.fingerprint(by: cryptography))
        #expect(envelope == signer.manifest(message.payload))
        #expect(envelope.count == message.envelopeSize)
    }

    @Test("A signature of another key, of the other kind of message or of another length makes no envelope")
    func otherSignatures() throws {
        let payload = Payload.stop(epoch: 2, approved: [])
        let message = try UnsignedBankMessage(payload, as: .rootMessage)
        let asManifest = try UnsignedBankMessage(payload, as: .manifest)
        let good = StandInCryptography.sign(message.signedBytes, with: recovery.publicKey)
        let bad = [
            StandInCryptography.sign(message.signedBytes, with: signer.publicKey),
            StandInCryptography.sign(asManifest.signedBytes, with: recovery.publicKey), good.dropLast(), good + [0],
        ]
        for signature in bad {
            #expect(throws: BankRefusal.signature) {
                try message.envelope(signature: Data(signature), by: recovery.key, cryptography: cryptography)
            }
        }
    }

    @Test("A payload whose envelope would be over its limit is refused before it is signed", arguments: [
        BankMessageKind.manifest, .rootMessage,
    ])
    func limits(kind: BankMessageKind) throws {
        // The keys, the quotes, the 16 digits of the key id and the 88 characters of the signature.
        let around = #"{"payload":"","key":"","signature":""}"#.utf8.count + 16 + 88
        let full = String(repeating: "a", count: kind.limit - around)
        let message = try UnsignedBankMessage(full, as: kind)
        let signature = StandInCryptography.sign(message.signedBytes, with: signer.publicKey)
        #expect(try message.envelope(signature: signature, by: signer.key, cryptography: cryptography).count == kind.limit)
        #expect(throws: BankRefusal.tooLarge) { try UnsignedBankMessage(full + "a", as: kind) }
    }

    @Test("A manifest and a stop at their most fit their limits")
    func maximums() throws {
        let most = 9_007_199_254_740_991
        let files = try (0..<1_000).map { index in
            BankEntry(
                market: "it-IT", part: String(repeating: "p", count: 32), revision: most - index, schema: most,
                hash: try hashOf(index), bytes: BankLimits.file)
        }
        _ = try content(epoch: most, version: most, previous: try hashOf(1), files)
        let approved = Set(files.map(\.hash))
        _ = try RootMessageContent(epoch: most, action: .stop(approved: approved), cryptography: cryptography)
    }

    // MARK: What may be signed next

    @Test("A new key signs version 1 alone, and then each version after its last")
    func versions() throws {
        let one = try entry(1, revision: 1)
        let first = try content([one]), last = try signed(first)
        let none = HighestRevisions(), highest = HighestRevisions(of: last.files)
        try first.check(epoch: 1, after: nil, signed: none)
        let second = try content(version: 2, previous: last.fingerprint, [one])
        try second.check(epoch: 1, after: last, signed: highest)
        #expect(throws: BankRefusal.field("version")) { try second.check(epoch: 1, after: nil, signed: none) }
        #expect(throws: BankRefusal.field("version")) { try first.check(epoch: 1, after: last, signed: highest) }
        let third = try content(version: 3, previous: last.fingerprint, [one])
        #expect(throws: BankRefusal.field("version")) { try third.check(epoch: 1, after: last, signed: highest) }
        let other = try content(version: 2, previous: try hashOf(7), [one])
        #expect(throws: BankRefusal.field("previous")) { try other.check(epoch: 1, after: last, signed: highest) }
        #expect(throws: BankRefusal.epoch) { try second.check(epoch: 2, after: last, signed: highest) }
        let later = try content(epoch: 2, [one])
        #expect(throws: BankRefusal.epoch) { try later.check(epoch: 2, after: last, signed: highest) }
    }

    @Test("An entry signed before never changes, and a new file is above every revision signed before")
    func entries() throws {
        let signed = [try entry(2, revision: 2), try entry(1, revision: 1), try entry(9, revision: 5, part: "open")]
        try content([try entry(3, revision: 3), try entry(1, revision: 1)]).checkEntries(after: signed)
        let refused = [
            try entry(1, revision: 3), try entry(1, revision: 1, bytes: 101), try entry(1, revision: 1, part: "open"),
            try entry(3, revision: 2), try entry(3, revision: 1),
        ]
        for entry in refused {
            #expect(throws: BankRefusal.field("revision"), "\(entry)") {
                try content([entry]).checkEntries(after: signed)
            }
            #expect(throws: BankRefusal.field("revision"), "\(entry)") {
                try ApprovedBankFiles([entry]).check(after: signed)
            }
        }
    }

    @Test("A file that the last manifest lacks is above every revision its key signed, one it has signed itself too")
    func withdrawn() throws {
        let kept = try entry(1, revision: 1), withdrawn = try entry(2, revision: 2)
        let last = try self.signed(try content([kept]))
        let highest = HighestRevisions(of: [withdrawn, kept])
        func next(_ files: [BankEntry]) throws -> BankManifestContent {
            try content(version: 2, previous: last.fingerprint, files)
        }
        for back in [withdrawn, try entry(3, revision: 2)] {
            let next = try next([back, kept]), list = try ApprovedBankFiles([back, kept])
            #expect(throws: BankRefusal.field("revision")) { try next.check(epoch: 1, after: last, signed: highest) }
            #expect(throws: BankRefusal.field("revision")) { try list.check(after: last, signed: highest) }
        }
        let higher = try next([try entry(3, revision: 3), kept])
        try higher.check(epoch: 1, after: last, signed: highest)
        // Another part has its own numbers.
        try next([kept, try entry(4, revision: 1, part: "open")]).check(epoch: 1, after: last, signed: highest)
    }

    @Test("The highest revisions are of each market and part, whatever the order they are given in")
    func highestRevisions() throws {
        var highest = HighestRevisions(of: [try entry(1, revision: 3), try entry(2, revision: 2)])
        highest.add([try entry(3, revision: 1, part: "open")])
        #expect(highest.next("it-IT", "curated") == 4)
        #expect(highest.next("it-IT", "open") == 2)
        #expect(highest.next("de-DE", "curated") == 1)
        #expect(highest.reaches(try entry(4, revision: 3)))
        #expect(!highest.reaches(try entry(4, revision: 4)))
        let stored = try JSONEncoder().encode(highest)
        #expect(try JSONDecoder().decode(HighestRevisions.self, from: stored) == highest)
    }

    @Test("Stored revisions of no market, no part or no number are refused", arguments: [
        #"{"it-IT":1}"#, #"{"it-IT/":1}"#, #"{"it-IT/Curated":1}"#, #"{"italian/curated":1}"#,
        #"{"it-IT/curated/x":1}"#, #"{"it-IT/curated":0}"#, #"{"it-IT/curated":-1}"#, "[]",
    ])
    func storedRevisions(_ text: String) {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(HighestRevisions.self, from: Data(text.utf8))
        }
    }

    // MARK: The approved list

    @Test("The approved list is one order whatever the order it is written in, and is refused as a manifest's files are")
    func approvedList() throws {
        let files = [try entry(9, revision: 1, part: "open"), try entry(1, revision: 1), try entry(2, revision: 2)]
        let list = try ApprovedBankFiles(files)
        #expect(list.files.map(\.revision) == [2, 1, 1])
        #expect(list.files.map(\.part) == ["curated", "curated", "open"])
        #expect(try ApprovedBankFiles(list.written()) == list)
        #expect(try ApprovedBankFiles(try ApprovedBankFiles([]).written()).files.isEmpty)
        let turned = String(decoding: list.written(), as: UTF8.self).split(separator: "\n")
        #expect(turned.count == 5)
        #expect(throws: BankRefusal.field("sha256")) {
            try ApprovedBankFiles([try entry(1, revision: 1), try entry(1, revision: 2)])
        }
        #expect(throws: BankRefusal.field("revision")) {
            try ApprovedBankFiles([try entry(1, revision: 1), try entry(2, revision: 1)])
        }
        #expect(throws: BankRefusal.unknownKey) {
            try ApprovedBankFiles(Data(#"{"format":1,"files":[],"note":1}"#.utf8))
        }
    }

    @Test("A hash is shown in groups of four")
    func groups() throws {
        #expect(try hashOf(0xABCDE).grouped == String(repeating: "0000 ", count: 14) + "000a bcde")
    }
}

// MARK: - The signing file

@Suite("Phrase bank updates - the signing file")
struct SigningFileTests {
    private let signer: Signer

    init() throws {
        signer = try Signer(1)
    }

    /// A file in its one written form.
    private static func canonical(_ text: String) throws -> Data {
        try BankEntry(market: "it-IT", part: "curated", revision: 1, schema: 1, hash: BankHash(
            of: bankFile(text), by: cryptography), bytes: bankFile(text).count)
            .file(from: bankFile(text), cryptography: cryptography).written()
    }

    private func entry(_ bytes: Data, revision: Int) -> BankEntry {
        BankEntry(
            market: "it-IT", part: "curated", revision: revision, schema: 1,
            hash: BankHash(of: bytes, by: cryptography), bytes: bytes.count)
    }

    private func manifest(_ files: [Data], version: Int = 1, previous: BankHash? = nil) throws -> BankManifestContent {
        try BankManifestContent(
            epoch: 1, version: version, previous: previous, source: Payload.source,
            files: files.enumerated().map { entry($1, revision: files.count - $0) })
    }

    private func signed(_ content: BankManifestContent) throws -> BankManifest {
        try BankManifest(
            verifying: signer.manifest(content.payload), by: signer.key, fileLimit: BankLimits.file,
            cryptography: cryptography)
    }

    private func signingFile(
        _ manifest: BankManifestContent, after last: BankManifest? = nil, _ files: [Data]
    ) throws -> SigningFile {
        try SigningFile(of: manifest, after: last, cryptography: cryptography) { entry in
            files.first { BankHash(of: $0, by: cryptography) == entry.hash }
        }
    }

    /// The form of the documentation, written by hand.
    private func text(_ payload: String, _ files: [(hash: String, content: Data)]) -> Data {
        let list = files.map { "{\"sha256\":\"\($0.hash)\",\"content\":\"\($0.content.base64EncodedString())\"}" }
        return Data("{\"format\":1,\"payload\":\(quoted(payload)),\"files\":[\(list.joined(separator: ","))]}".utf8)
    }

    private func pair(_ bytes: Data) -> (hash: String, content: Data) {
        (BankHash(of: bytes, by: cryptography).hex, bytes)
    }

    @Test("The first one holds every file, in the documented form, and reads back the same")
    func form() throws {
        let files = [try Self.canonical("Due"), try Self.canonical("Uno")]
        let manifest = try manifest(files)
        let made = try signingFile(manifest, files)
        #expect(made.written() == text(manifest.payload, files.map(pair)))
        let read = try SigningFile(made.written(), cryptography: cryptography)
        #expect(read == made)
        #expect(read.message.payload == manifest.payload)
        #expect(read.files.map { $0.file.lines[0].texts } == [["Due"], ["Uno"]])
        try read.check(epoch: 1, after: nil, signed: HighestRevisions())
    }

    @Test("A later one holds the files its last signed manifest lacks, and one listed again after it was left out")
    func later() throws {
        let files = [try Self.canonical("Due"), try Self.canonical("Uno")]
        let first = try signed(try manifest([files[1]]))
        let next = try manifest(files, version: 2, previous: first.fingerprint)
        let made = try signingFile(next, after: first, files)
        #expect(made.files.map(\.bytes) == [files[0]])
        try made.check(epoch: 1, after: first, signed: HighestRevisions(of: first.files))
        let without = try signed(try manifest([files[0]], version: 1))
        #expect(try signingFile(next, after: without, files).files.map(\.bytes) == [files[1]])
    }

    @Test("A file that is neither here nor in the last manifest is missing")
    func missing() throws {
        let files = [try Self.canonical("Due"), try Self.canonical("Uno")]
        let manifest = try manifest(files), lacking = SigningFileRefusal.missingFile(BankHash(of: files[0], by: cryptography))
        #expect(throws: lacking) { try signingFile(manifest, [files[1]]) }
        let read = try SigningFile(text(manifest.payload, [pair(files[1])]), cryptography: cryptography)
        #expect(throws: lacking) { try read.check(epoch: 1, after: nil, signed: HighestRevisions()) }
    }

    @Test("The version, the epoch and the entries are checked against the last signed manifest")
    func next() throws {
        let file = try Self.canonical("Uno")
        let first = try manifest([file]), made = try signingFile(first, [file])
        #expect(throws: SigningFileRefusal.message(.field("version"))) {
            try made.check(
                epoch: 1, after: try signed(first), signed: HighestRevisions(of: first.files))
        }
        #expect(throws: SigningFileRefusal.message(.epoch)) {
            try made.check(epoch: 2, after: nil, signed: HighestRevisions())
        }
    }

    @Test("A file under another name, twice, out of order or not named at all is refused")
    func names() throws {
        let files = [try Self.canonical("Due"), try Self.canonical("Uno")], other = try Self.canonical("Tre")
        let payload = try manifest(files).payload
        func refusal(_ list: [(hash: String, content: Data)]) -> SigningFileRefusal? {
            do throws(SigningFileRefusal) {
                _ = try SigningFile(text(payload, list), cryptography: cryptography)
                return nil
            } catch {
                return error
            }
        }
        #expect(refusal([pair(files[1]), pair(files[0])]) == .unnamedFile)
        #expect(refusal([pair(files[0]), pair(files[0])]) == .unnamedFile)
        #expect(refusal([pair(other)]) == .unnamedFile)
        let hash = BankHash(of: files[0], by: cryptography)
        #expect(refusal([(hash.hex, files[1])]) == .file(hash, .notReceived))
    }

    @Test("A file the bank's reader refuses, of another market, or not in the one written form is refused")
    func contents() throws {
        let address = bankFile("Scrivi a www.example")
        let german = bankFile(market: "de-DE")
        let twice = Data(String(decoding: try Self.canonical("Uno"), as: UTF8.self).replacingOccurrences(
            of: #""minimumBuild":7"#, with: #""minimumBuild":7,"minimumBuild":7"#).utf8)
        func refusal(_ bytes: Data) throws -> SigningFileRefusal? {
            let payload = try manifest([bytes]).payload
            do throws(SigningFileRefusal) {
                _ = try SigningFile(text(payload, [pair(bytes)]), cryptography: cryptography)
                return nil
            } catch {
                return error
            }
        }
        guard case .file(_, .unreadable(let error)) = try refusal(address) else {
            Issue.record("an address in a line passed")
            return
        }
        #expect(error.path == "lines[0].texts")
        #expect(try refusal(german) == .file(BankHash(of: german, by: cryptography), .otherEntry))
        #expect(try refusal(twice) == .otherForm(BankHash(of: twice, by: cryptography)))
    }

    @Test("Any other text of the same file is refused")
    func strictness() throws {
        let file = try Self.canonical("Uno")
        let good = String(decoding: try signingFile(try manifest([file]), [file]).written(), as: UTF8.self)
        let changes: [(String, String, BankRefusal)] = [
            (#"{"format":1,"#, #"{"format": 1,"#, .syntax), (#"{"format":1,"#, #"{"format":2,"#, .field("format")),
            (#"{"format":1,"#, #"{"#, .field("format")), (#"{"format":1,"#, #"{"format":1,"note":1,"#, .unknownKey),
            (#""files":["#, #""files":[],"files":["#, .repeatedKey), (#""content":""#, #""content":"="#, .field("content")),
        ]
        for (old, new, refusal) in changes {
            let changed = good.replacingOccurrences(of: old, with: new)
            #expect(changed != good)
            #expect(throws: SigningFileRefusal.message(refusal), "\(new)") {
                try SigningFile(Data(changed.utf8), cryptography: cryptography)
            }
        }
        #expect(throws: SigningFileRefusal.message(.tooLarge)) {
            try SigningFile(Data(count: BankLimits.signingFile + 1), cryptography: cryptography)
        }
    }
}
