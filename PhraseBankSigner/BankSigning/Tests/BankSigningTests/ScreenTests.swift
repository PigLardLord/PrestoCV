import BankSigning
import BankSigningPresentation
import Foundation
import PhraseBankUpdates
import Synchronization
import Testing
import TradeCVs

/// The files a test picks and the ones it is given to send.
private final class Files: IncomingFiles, OutgoingFiles {
    private let picked = Mutex<[URL: Data]>([:])
    private let sent = Mutex<(files: [String: Data], isFull: Bool)>(([:], false))
    var made: [String: Data] { sent.withLock { $0.files } }

    func pick(_ bytes: Data) -> URL {
        picked.withLock { picked in
            let file = URL(fileURLWithPath: "/picked/\(picked.count)")
            picked[file] = bytes
            return file
        }
    }

    func setFull(_ isFull: Bool) { sent.withLock { $0.isFull = isFull } }

    func bytes(of file: URL, limit: Int) async throws -> Data {
        guard let bytes = picked.withLock({ $0[file] }) else { throw Phone.Stopped() }
        return Data(bytes.prefix(limit + 1))
    }

    func place(_ bytes: Data, named name: String) async throws -> URL {
        try sent.withLock { sent in
            guard !sent.isFull else { throw Phone.Stopped() }
            sent.files[name] = bytes
            return URL(fileURLWithPath: "/sent/" + name)
        }
    }
}

@MainActor @Suite("Signing app - the screens' view models")
struct ScreenTests {
    private let files = Files()
    private func keyScreen(_ desk: SigningDesk) -> KeyViewModel {
        KeyViewModel(desk: desk, incomingFiles: files, outgoingFiles: files)
    }
    private func publicationScreen(_ desk: SigningDesk) -> PublicationViewModel {
        PublicationViewModel(desk: desk, incomingFiles: files, outgoingFiles: files)
    }

    @Test("The key's screen goes from no key to one that signs, and gives the file of the public key")
    func keyFlow() async throws {
        let screen = keyScreen(Phone().desk())
        await screen.makeKey()
        #expect(screen.standing == nil)
        await screen.load()
        #expect(screen.standing == KeyStanding.none)
        await screen.sendPublicKey()
        #expect(screen.outgoing == nil)
        await screen.makeKey()
        #expect(screen.fingerprint == (try key(1)).fingerprint.grouped)
        #expect(!screen.canReview)
        await screen.sendPublicKey()
        let name = "signing-key-\(try key(1).id).pub"
        #expect(screen.outgoing == .publicKey(URL(fileURLWithPath: "/sent/" + name)))
        #expect(files.made[name] == publicKey(1))
        await screen.importRootMessage(from: files.pick(try Made.root(.key(try key(1)), epoch: 1)))
        #expect(screen.canReview)
        #expect(screen.lastSigned == nil)
        #expect(!screen.isWorking)
    }

    @Test("A refused step leaves the key as the screen showed it, with the reason, until the next step")
    func keyRefusals() async throws {
        let screen = keyScreen(Phone().desk())
        await screen.load()
        await screen.makeKey()
        let standing = screen.standing
        await screen.importRootMessage(from: files.pick(try Made.root(.key(try key(7)), epoch: 1)))
        #expect(screen.refusal == .desk(.namesAnotherKey(try key(7).fingerprint)))
        await screen.importRootMessage(from: URL(fileURLWithPath: "/nowhere"))
        #expect(screen.refusal == .fileNotRead)
        files.setFull(true)
        await screen.sendPublicKey()
        #expect(screen.refusal == .fileNotMade)
        #expect(screen.standing == standing)
        await screen.load()
        #expect(screen.refusal == nil)
    }

    @Test("A publication is signed only after both comparisons, and its signature is a file named by its version")
    func signing() async throws {
        let (phone, desk) = try await Phone.ready()
        let screen = publicationScreen(desk)
        await screen.open(files.pick(try Made.next([(try Made.file(["l1": "Uno"]), 1)])))
        let fingerprint = try #require(screen.publication?.fingerprint.grouped)
        #expect(screen.fingerprint == fingerprint)
        for comparison in PublicationViewModel.Comparison.allCases {
            #expect(!screen.canSign)
            await screen.sign(reason: "")
            screen.set(comparison, done: true)
        }
        #expect(phone.reasons.isEmpty)
        #expect(screen.canSign)
        screen.set(.numbers, done: false)
        #expect(!screen.canSign)
        screen.set(.numbers, done: true)
        await screen.sign(reason: "Firma")
        #expect(phone.reasons == ["Firma"])
        #expect(screen.publication == nil)
        #expect(screen.fingerprint == fingerprint)
        #expect(screen.outgoing == URL(fileURLWithPath: "/sent/1.1.sig"))
        #expect(files.made["1.1.sig"] == screen.signed?.signature)
        #expect(files.made["1.1.sig"]?.count == 64)
    }

    @Test("A closed face check leaves the publication and the comparisons there")
    func closedCheck() async throws {
        let (phone, desk) = try await Phone.ready()
        let screen = publicationScreen(desk)
        await screen.open(files.pick(try Made.next([(try Made.file(["l1": "Uno"]), 1)])))
        PublicationViewModel.Comparison.allCases.forEach { screen.set($0, done: true) }
        phone.fail(.cancelled)
        await screen.sign(reason: "")
        #expect(screen.refusal == .desk(.custody(.cancelled)))
        #expect(screen.canSign)
        #expect(screen.outgoing == nil)
    }

    @Test("Another file starts again: no comparison, no sample, no search of the one before")
    func anotherFile() async throws {
        let (_, desk) = try await Phone.ready()
        let screen = publicationScreen(desk)
        await screen.open(files.pick(try Made.next([(try Made.file(["l1": "Uno"]), 1)])))
        PublicationViewModel.Comparison.allCases.forEach { screen.set($0, done: true) }
        screen.search = "uno"
        #expect(screen.found.count == 1)
        await screen.open(files.pick(try Made.next([(try Made.file(["l1": "Due"]), 1)])))
        #expect(screen.compared.isEmpty)
        #expect(screen.search.isEmpty)
        await screen.open(files.pick(Data("no".utf8)))
        #expect(screen.publication == nil)
        #expect(screen.refusal == .desk(.signingFile(.message(.syntax))))
        #expect(screen.fingerprint == nil)
    }

    @Test("The sample grows by the owner's request until every changed line is there")
    func sample() async throws {
        let (_, desk) = try await Phone.ready()
        let screen = publicationScreen(desk)
        let lines: KeyValuePairs = [
            "a": "A", "b": "B", "c": "C", "d": "D", "e": "E", "f": "F", "g": "G", "h": "H", "i": "I", "j": "J",
            "k": "K", "l": "L",
        ]
        await screen.open(files.pick(try Made.next([(try Made.file(lines), 1)])))
        #expect(screen.sample(ofFile: 0).count == 10)
        #expect(screen.hasMore(ofFile: 0))
        screen.showMore(ofFile: 0)
        #expect(screen.sample(ofFile: 0).count == 12)
        #expect(!screen.hasMore(ofFile: 0))
        #expect(screen.sample(ofFile: 1).isEmpty)
    }

    @Test("A signature whose file was not made can be sent again, from its screen and from the key's")
    func sendAgain() async throws {
        let (_, desk) = try await Phone.ready()
        let screen = publicationScreen(desk)
        await screen.open(files.pick(try Made.next([(try Made.file(["l1": "Uno"]), 1)])))
        PublicationViewModel.Comparison.allCases.forEach { screen.set($0, done: true) }
        files.setFull(true)
        await screen.sign(reason: "")
        #expect(screen.refusal == .fileNotMade)
        #expect(screen.signed?.manifest.version == 1)
        files.setFull(false)
        await screen.sendSignature()
        let sent = files.made["1.1.sig"]
        #expect(sent == screen.signed?.signature)
        let keys = keyScreen(desk)
        await keys.load()
        await keys.sendLastSignature()
        #expect(keys.outgoing == .signature(URL(fileURLWithPath: "/sent/1.1.sig")))
        #expect(files.made["1.1.sig"] == sent)
        keys.sent()
        #expect(keys.outgoing == nil)
    }

    @Test("A second tap while the face check is on the screen does nothing")
    func secondTap() async throws {
        let (phone, desk) = try await Phone.ready()
        let screen = publicationScreen(desk)
        await screen.open(files.pick(try Made.next([(try Made.file(["l1": "Uno"]), 1)])))
        PublicationViewModel.Comparison.allCases.forEach { screen.set($0, done: true) }
        phone.hold()
        let signing = Task { await screen.sign(reason: "") }
        await phone.faceCheck()
        #expect(!screen.canSign)
        screen.set(.numbers, done: false)
        #expect(screen.compared == Set(PublicationViewModel.Comparison.allCases))
        await screen.sign(reason: "")
        await screen.open(files.pick(Data()))
        #expect(screen.publication != nil)
        phone.letGo()
        await signing.value
        #expect(phone.reasons.count == 1)
        #expect(screen.signed != nil)
        #expect(screen.refusal == nil)
    }
}
