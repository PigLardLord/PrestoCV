@testable import BankSigning
import Foundation
import PhraseBankUpdates
import Testing

@Suite("Signing app - the key")
struct KeyTests {
    // MARK: Making one

    @Test("There is no key until the owner asks, and a new one waits to be named")
    func making() async throws {
        let phone = Phone(), desk = phone.desk()
        #expect(try await desk.standing() == .none)
        #expect(phone.log.isEmpty)
        #expect(try await desk.makeKey(replacing: nil) == .waiting(try key(1)))
        #expect(phone.log == ["key 1", "item"])
        #expect(try await phone.desk().standing() == .waiting(try key(1)))
    }

    @Test("A new key ends the old one and what it signed, and only the key that the screen showed")
    func replacing() async throws {
        let (phone, desk) = try await Phone.ready()
        _ = try await desk.publish([(try Made.file(["l1": "Uno"]), 1)])
        for shown in [nil, try key(2).fingerprint] {
            await #expect(throws: DeskRefusal.otherKeyHere) { try await desk.makeKey(replacing: shown) }
        }
        #expect(try await desk.last() != nil)
        #expect(try await desk.makeKey(replacing: try key(1).fingerprint) == .waiting(try key(2)))
        #expect(phone.files.isEmpty)
        #expect(phone.item?.count ?? 0 < 400)
    }

    @Test("A key that cannot be made or kept leaves the old one as it was")
    func failedKey() async throws {
        let (phone, desk) = try await Phone.ready()
        let before = phone.item, shown = try key(1).fingerprint
        phone.fail(.faceNotAvailable)
        await #expect(throws: DeskRefusal.custody(.faceNotAvailable)) { try await desk.makeKey(replacing: shown) }
        phone.fail(nil)
        phone.fault(.lost(1))
        await #expect(throws: DeskRefusal.notKept) { try await desk.makeKey(replacing: shown) }
        #expect(phone.item == before)
        #expect(try await desk.last() == nil)
    }

    // MARK: The root messages

    @Test("The key signs from the epoch of the message that names it, which may be imported again")
    func naming() async throws {
        let phone = Phone(), desk = phone.desk()
        _ = try await desk.makeKey(replacing: nil)
        let message = try Made.root(.key(try key(1)), epoch: 4)
        let ready = KeyStanding.ready(try key(1), epoch: 4, last: nil)
        #expect(try await desk.importRootMessage(message) == ready)
        #expect(try await desk.importRootMessage(message) == ready)
        #expect(try await phone.desk().standing() == ready)
    }

    @Test("A message that the pinned recovery key did not sign, or that names no key of this phone, names nothing")
    func refusedNaming() async throws {
        let phone = Phone(), desk = phone.desk()
        let good = try Made.root(.key(try key(1)), epoch: 1)
        await #expect(throws: DeskRefusal.notReady) { try await desk.importRootMessage(good) }
        _ = try await desk.makeKey(replacing: nil)
        let before = phone.item
        let refused: [(Data, DeskRefusal)] = [
            (try Made.root(.key(try key(1)), epoch: 1, by: 201), .rootMessage(.signature)),
            (Data("{}".utf8), .rootMessage(.field("key"))),
            (good + Data(count: BankLimits.rootMessage), .rootMessage(.tooLarge)),
        ]
        for (message, refusal) in refused {
            await #expect(throws: refusal) { try await desk.importRootMessage(message) }
        }
        await #expect(throws: DeskRefusal.noRecoveryKey) { try await phone.desk(nil).importRootMessage(good) }
        #expect(phone.item == before)
        await #expect(throws: DeskRefusal.notReady) {
            try await desk.review(try Made.next([(try Made.file(["l1": "Uno"]), 1)]))
        }
    }

    @Test("A waiting key is named by no message at or below a valid one it was shown, after another start too",
          arguments: [true, false])
    func seenWhileWaiting(isStop: Bool) async throws {
        let phone = Phone(), desk = phone.desk()
        _ = try await desk.makeKey(replacing: nil)
        let action = isStop ? RootMessageContent.Action.stop(approved: []) : .key(try key(2))
        let refusal = isStop ? DeskRefusal.notReady : .namesAnotherKey(try key(2).fingerprint)
        // The lower one that comes after takes nothing back.
        for epoch in [5, 3] {
            await #expect(throws: refusal) { try await desk.importRootMessage(try Made.root(action, epoch: epoch)) }
        }
        #expect(try await desk.standing() == .waiting(try key(1)))
        for epoch in [1, 4, 5] {
            await #expect(throws: DeskRefusal.olderRootMessage, "\(epoch)") {
                try await phone.desk().importRootMessage(try Made.root(.key(try key(1)), epoch: epoch))
            }
        }
        #expect(try await phone.desk().importRootMessage(try Made.root(.key(try key(1)), epoch: 6))
            == .ready(try key(1), epoch: 6, last: nil))
        #expect(try await phone.desk().standing() == .ready(try key(1), epoch: 6, last: nil))
    }

    @Test("A message that a waiting key was shown and the phone could not keep is told as not kept")
    func seenAndNotKept() async throws {
        let phone = Phone(), desk = phone.desk()
        _ = try await desk.makeKey(replacing: nil)
        phone.fault(.lost(1))
        await #expect(throws: DeskRefusal.notKept) {
            try await desk.importRootMessage(try Made.root(.stop(approved: []), epoch: 5))
        }
    }

    @Test("A record that was not written, though the phone says that it was, is told as not kept")
    func savedNowhere() async throws {
        let phone = Phone(), desk = phone.desk()
        _ = try await desk.makeKey(replacing: nil)
        phone.fault(.ignored(1))
        await #expect(throws: DeskRefusal.notKept) {
            try await desk.importRootMessage(try Made.root(.key(try key(1)), epoch: 1))
        }
        #expect(try await desk.standing() == .waiting(try key(1)))
    }

    @Test("What another recovery key signed, before this build pinned its own, holds back no naming")
    func seenOfAnotherRecoveryKey() async throws {
        let phone = Phone()
        _ = try await phone.desk().makeKey(replacing: nil)
        let old = phone.desk(try Phone.pin(201)), stop = try Made.root(.stop(approved: []), epoch: 5, by: 201)
        await #expect(throws: DeskRefusal.notReady) { try await old.importRootMessage(stop) }
        #expect(try await phone.desk().importRootMessage(try Made.root(.key(try key(1)), epoch: 1))
            == .ready(try key(1), epoch: 1, last: nil))
    }

    @Test("A later stop, or a later message that names another key, ends the key for good", arguments: [true, false])
    func ending(isStop: Bool) async throws {
        let (phone, desk) = try await Phone.ready()
        let action = isStop ? RootMessageContent.Action.stop(approved: []) : .key(try key(2))
        let publication = try await desk.review(try Made.next([(try Made.file(["l1": "Uno"]), 1)]))
        let ended = KeyStanding.blocked(try key(1), .ended(epoch: 3))
        #expect(try await desk.importRootMessage(try Made.root(action, epoch: 3)) == ended)
        #expect(try await phone.desk().standing() == ended)
        for message in [try Made.root(.key(try key(1)), epoch: 1), try Made.root(.key(try key(1)), epoch: 4)] {
            await #expect(throws: DeskRefusal.notReady) { try await desk.importRootMessage(message) }
        }
        await #expect(throws: DeskRefusal.notReady) { try await desk.sign(publication, reason: "") }
        #expect(phone.reasons.isEmpty)
    }

    @Test("A message that is not above the key's own does not end it, and a second one does not name it")
    func olderMessages() async throws {
        let phone = Phone(), desk = phone.desk()
        _ = try await desk.makeKey(replacing: nil)
        _ = try await desk.importRootMessage(try Made.root(.key(try key(1)), epoch: 3))
        let before = phone.item
        for epoch in [2, 3] {
            await #expect(throws: DeskRefusal.olderRootMessage) {
                try await desk.importRootMessage(try Made.root(.stop(approved: []), epoch: epoch))
            }
        }
        await #expect(throws: DeskRefusal.namedTwice) {
            try await desk.importRootMessage(try Made.root(.key(try key(1)), epoch: 4))
        }
        #expect(phone.item == before)
    }

    @Test("A key signs only in a build that pins the recovery key that named it, and comes back with that build")
    func pins() async throws {
        let (phone, desk) = try await Phone.ready()
        let signed = try await desk.publish([(try Made.file(["l1": "Uno"]), 1)])
        #expect(try await phone.desk(nil).standing() == .blocked(try key(1), .noRecoveryKey))
        let others: [(pin: RecoveryPin, by: UInt8)] = [(try Phone.pin(generation: 2), 200), (try Phone.pin(201), 201)]
        for (other, recovery) in others {
            #expect(try await phone.desk(other).standing() == .blocked(try key(1), .otherRecoveryKey))
            let message = try Made.root(.key(try key(1)), epoch: 1, by: recovery)
            await #expect(throws: DeskRefusal.notReady) { try await phone.desk(other).importRootMessage(message) }
        }
        #expect(try await desk.last() == signed)
    }

    @Test("A pin is a generation from 1 and a key on the curve")
    func pinRules() {
        #expect(throws: BankRefusal.generation) { try Phone.pin(generation: 0) }
        #expect(throws: BankRefusal.field("publicKey")) { try Phone.pin(0xFF) }
    }

    // MARK: The record

    @Test("A record that is not one the app wrote is a lost key, which a new one may replace", arguments: [
        "", "{}", #"{"schemaVersion":1}"#, "changed", "spaced", "no private key", "signed and never named",
        "seen and named", "seen at no epoch",
    ])
    func damaged(_ kind: String) async throws {
        let (phone, desk) = try await Phone.ready()
        let text = String(decoding: try #require(phone.item), as: UTF8.self)
        let bytes: String
        switch kind {
        case "changed": bytes = text.replacingOccurrences(of: #""generation":1"#, with: #""generation":0"#)
        case "spaced": bytes = text + " "
        case "no private key": bytes = text.replacingOccurrences(of: #""privateKey":"AQ==""#, with: #""privateKey":"""#)
        case "signed and never named":
            var record = KeyRecord(MadeKey(privateKey: Data([1]), publicKey: publicKey(1)))
            record.signed = KeyRecord.Signed(
                version: 1, fingerprint: String(repeating: "a", count: 64), revisions: HighestRevisions())
            bytes = String(decoding: try record.bytes(), as: UTF8.self)
        case "seen and named", "seen at no epoch":
            var record = KeyRecord(MadeKey(privateKey: Data([1]), publicKey: publicKey(1)))
            record.seen = KeyRecord.RootPlace(
                generation: 1, recoveryKey: try key(200).fingerprint.hex, epoch: kind == "seen and named" ? 1 : 0)
            if kind == "seen and named" { record.naming = record.seen }
            bytes = String(decoding: try record.bytes(), as: UTF8.self)
        default: bytes = kind
        }
        try #require(bytes != text)
        phone.put(Data(bytes.utf8))
        #expect(try await desk.standing() == .damaged)
        #expect(try await desk.makeKey(replacing: nil) == .waiting(try key(2)))
    }

    @Test("What cannot be read now, or a newer version wrote, stops every step and is never written over")
    func unreadable() async throws {
        let (phone, desk) = try await Phone.ready()
        phone.setUnreadable(true)
        await #expect(throws: DeskRefusal.storeNotReadable) { try await desk.standing() }
        await #expect(throws: DeskRefusal.storeNotReadable) { try await desk.makeKey(replacing: nil) }
        phone.setUnreadable(false)
        #expect(try await desk.last() == nil)
        let newer = Data(#"{"schemaVersion":2}"#.utf8)
        phone.put(newer)
        await #expect(throws: DeskRefusal.storeNotReadable) { try await desk.makeKey(replacing: nil) }
        #expect(phone.item == newer)
    }
}
