import BankSigning
import Foundation
import PhraseBankUpdates
import Testing
import TradeCVs

@Suite("Signing app - the signature and the signed set")
struct SignatureTests {
    private func file(_ words: String) throws -> PhraseBankFile { try Made.file(["l1": words]) }

    @Test("A signature leaves after the files, the manifest and the record are kept, and is the one of the envelope")
    func order() async throws {
        let (phone, desk) = try await Phone.ready()
        let publication = try await desk.review(try Made.next([(try file("Uno"), 1)]))
        phone.clearLog()
        let set = try await desk.sign(publication, reason: "Firma 1.1")
        #expect(phone.log == ["signature", "file", "file", "item"])
        #expect(phone.reasons == ["Firma 1.1"])
        #expect(set.signature.count == 64)
        #expect(set.manifest.fingerprint == publication.fingerprint)
        let message = try UnsignedBankMessage(set.manifest.content.payload, as: .manifest)
        #expect(try message.envelope(signature: set.signature, by: try key(1), cryptography: cryptography)
            == set.manifest.envelope)
        #expect(try await phone.desk().last() == set)
    }

    @Test("The set keeps the files that a later manifest still lists, and drops the others")
    func files() async throws {
        let (phone, desk) = try await Phone.ready()
        let one = try file("Uno"), two = try file("Due"), three = try file("Tre")
        let first = try await desk.publish([(two, 2), (one, 1)])
        let second = try await desk.publish([(three, 3), (two, 2)], after: first)
        #expect(Set(phone.files.keys) == Set([
            Made.entry(three, revision: 3).hash, Made.entry(two, revision: 2).hash, second.manifest.fingerprint,
        ]))
        #expect(second.files[Made.entry(two, revision: 2).hash] == two)
    }

    @Test("Each signature asks for the face, and a check that was closed signs and keeps nothing")
    func approval() async throws {
        let (phone, desk) = try await Phone.ready()
        let publication = try await desk.review(try Made.next([(try file("Uno"), 1)]))
        phone.fail(.cancelled)
        await #expect(throws: DeskRefusal.custody(.cancelled)) { try await desk.sign(publication, reason: "a") }
        #expect(phone.files.isEmpty)
        #expect(try await desk.last() == nil)
        phone.fail(nil)
        let last = try await desk.sign(publication, reason: "b")
        _ = try await desk.publish([(try file("Due"), 2)], after: last)
        #expect(phone.reasons == ["a", "b", "test"])
    }

    @Test("A signature that the key does not verify is given to nobody")
    func wrongSignature() async throws {
        let (phone, desk) = try await Phone.ready()
        let publication = try await desk.review(try Made.next([(try file("Uno"), 1)]))
        phone.signWrongly()
        await #expect(throws: DeskRefusal.custody(.notUsable)) { try await desk.sign(publication, reason: "") }
        #expect(phone.files.isEmpty)
        #expect(try await desk.last() == nil)
    }

    @Test("A reviewed publication is not signed twice, nor after another one took its place")
    func stale() async throws {
        let (phone, desk) = try await Phone.ready()
        let publication = try await desk.review(try Made.next([(try file("Uno"), 1)]))
        let other = try await desk.review(try Made.next([(try file("Due"), 1)]))
        _ = try await desk.sign(other, reason: "")
        for reviewed in [publication, other] {
            await #expect(throws: DeskRefusal.signingFile(.message(.field("version")))) {
                try await desk.sign(reviewed, reason: "")
            }
        }
        #expect(phone.reasons.count == 1)
    }

    @Test("While a face check is on the screen every other step is refused")
    func busy() async throws {
        let (phone, desk) = try await Phone.ready()
        let bytes = try Made.next([(try file("Uno"), 1)])
        let publication = try await desk.review(bytes)
        phone.hold()
        let signing = Task { try await desk.sign(publication, reason: "") }
        await phone.faceCheck()
        await #expect(throws: DeskRefusal.busy) { try await desk.sign(publication, reason: "") }
        await #expect(throws: DeskRefusal.busy) { try await desk.makeKey(replacing: try key(1).fingerprint) }
        await #expect(throws: DeskRefusal.busy) { try await desk.standing() }
        await #expect(throws: DeskRefusal.busy) { try await desk.review(bytes) }
        await #expect(throws: DeskRefusal.busy) { try await desk.importRootMessage(bytes) }
        phone.letGo()
        #expect(try await signing.value.manifest.version == 1)
        #expect(phone.reasons.count == 1)
        #expect(try await desk.last()?.manifest.version == 1)
    }

    // MARK: When the app stops

    @Test("Stopped before the record is written, the last set is the old one and the same version is signed again",
          arguments: 1...3)
    func stopped(atWrite write: Int) async throws {
        let (phone, desk) = try await Phone.ready()
        let last = try await desk.publish([(try file("Uno"), 1)])
        // Two files of the bank less one that is signed: a file, the manifest, the record.
        let next = try Made.next([(try file("Due"), 2), (try file("Uno"), 1)], after: last)
        phone.fault(.lost(write))
        let publication = try await desk.review(next)
        await #expect(throws: DeskRefusal.notKept) { try await desk.sign(publication, reason: "") }
        phone.fault(nil)
        let opened = phone.desk()
        #expect(try await opened.last() == last)
        #expect(phone.files.count == 2)
        // Another content of the same version, since nobody has the first signature.
        let again = try await opened.publish([(try file("Tre"), 2)], after: last)
        #expect(again.manifest.version == 2)
    }

    @Test("Stopped after the record is written, the version is signed and its signature is in the set")
    func stoppedAfter() async throws {
        let (phone, desk) = try await Phone.ready()
        let bytes = try Made.next([(try file("Uno"), 1)])
        let publication = try await desk.review(bytes)
        phone.fault(.doneAndDenied(3))
        await #expect(throws: DeskRefusal.notKept) { try await desk.sign(publication, reason: "") }
        phone.fault(nil)
        let last = try #require(try await phone.desk().last())
        #expect(last.manifest.fingerprint == publication.fingerprint)
        #expect(cryptography.isValid(
            signature: last.signature, of: try SigningFile(bytes, cryptography: cryptography).message.signedBytes,
            by: publicKey(1)))
        await #expect(throws: DeskRefusal.signingFile(.message(.field("version")))) {
            try await phone.desk().review(bytes)
        }
    }

    @Test("A second signature whose record was not written is not given, though the first set still stands")
    func secondSavedNowhere() async throws {
        let (phone, desk) = try await Phone.ready()
        let one = try file("Uno"), first = try await desk.publish([(one, 1)])
        let publication = try await desk.review(try Made.next([(try file("Due"), 2), (one, 1)], after: first))
        // The new file, its manifest, then the record.
        phone.fault(.ignored(3))
        await #expect(throws: DeskRefusal.notKept) { try await desk.sign(publication, reason: "") }
        #expect(try await desk.last() == first)
    }

    @Test("A set with a file or its manifest missing or changed signs nothing more, and is left for a new key to clear",
          arguments: ["no file", "changed file", "no manifest", "changed manifest", "older manifest",
                      "another manifest of the version", "revisions below the set's"])
    func lostSet(_ kind: String) async throws {
        let (phone, desk) = try await Phone.ready()
        let one = try file("Uno"), first = try await desk.publish([(one, 1)])
        let set = try await desk.publish([(try file("Due"), 2), (one, 1)], after: first)
        let hash = Made.entry(one, revision: 1).hash, name = set.manifest.fingerprint
        switch kind {
        case "no file": phone.put(nil, as: hash)
        case "changed file": phone.put(try file("Tre").written(), as: hash)
        case "no manifest": phone.put(nil, as: name)
        case "changed manifest": phone.put(set.manifest.envelope.dropLast() + Data(" }".utf8), as: name)
        case "older manifest": phone.put(first.manifest.envelope, as: name)
        case "revisions below the set's":
            let item = String(decoding: try #require(phone.item), as: UTF8.self)
            let lower = item.replacingOccurrences(of: #""it-IT/curated":2"#, with: #""it-IT/curated":1"#)
            try #require(lower != item)
            phone.put(Data(lower.utf8))
        default:
            // Signed by the key too, as by an app that stopped before it kept the record.
            let other = try Made.manifest(version: 2, previous: first.manifest.fingerprint, [
                Made.entry(one, revision: 1),
            ])
            let message = try UnsignedBankMessage(other.payload, as: .manifest)
            phone.put(try message.envelope(
                signature: StandInCryptography.sign(message.signedBytes, with: publicKey(1)), by: try key(1),
                cryptography: cryptography), as: name)
        }
        let left = phone.files
        if kind == "changed manifest" {
            // The same words in another form are the same signed bytes: the set is whole.
            #expect(try await desk.last()?.manifest.fingerprint == name)
            return
        }
        #expect(try await desk.standing() == .blocked(try key(1), .signedSetLost))
        await #expect(throws: DeskRefusal.notReady) {
            try await desk.review(try Made.next([(try file("Tre"), 3)], after: set))
        }
        #expect(phone.files == left)
        #expect(try await desk.makeKey(replacing: try key(1).fingerprint) == .waiting(try key(2)))
        #expect(phone.files.isEmpty)
    }

    @Test("A key whose set is lost is still ended by the message that stops it")
    func lostAndStopped() async throws {
        let (phone, desk) = try await Phone.ready()
        let set = try await desk.publish([(try file("Uno"), 1)])
        phone.put(nil, as: set.manifest.fingerprint)
        #expect(try await desk.importRootMessage(try Made.root(.stop(approved: []), epoch: 2))
            == .blocked(try key(1), .ended(epoch: 2)))
    }
}
