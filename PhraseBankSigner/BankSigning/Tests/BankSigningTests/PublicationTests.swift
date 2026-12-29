import BankSigning
import Foundation
import PhraseBankUpdates
import Testing
import TradeCVs

@Suite("Signing app - what a publication changes")
struct ReviewTests {
    private func first() throws -> PhraseBankFile { try Made.file(["l1": "Uno", "l2": "Due", "l3": "Tre"]) }

    @Test("The first publication of a key is the whole bank, against nothing")
    func whole() async throws {
        let (_, desk) = try await Phone.ready()
        let open = try Made.file(["o1": "Aperta"], part: "open")
        let bytes = try Made.next([(open, 5), (try first(), 1)])
        let publication = try await desk.review(bytes)
        #expect((publication.epoch, publication.version) == (1, 1))
        #expect(publication.previousVersion == nil)
        #expect(publication.fileCount == 2)
        #expect(publication.leftOut.isEmpty)
        #expect(publication.changes.map(\.part) == ["curated", "open"])
        #expect(publication.changes.map(\.changes.added.count) == [3, 1])
        #expect(publication.changes.map(\.lineCount) == [3, 1])
        #expect(publication.changes.first?.addedTrades.map(\.names.shown) == ["Cuoco/a"])
        let message = try SigningFile(bytes, cryptography: cryptography).message
        #expect(publication.fingerprint == message.fingerprint(by: cryptography))
    }

    @Test("A later one is told against the last signed set, with the lines added, changed and removed")
    func later() async throws {
        let (phone, desk) = try await Phone.ready()
        let last = try await desk.publish([(try first(), 1)])
        let second = try Made.file(["l1": "Uno", "l2": "Due volte", "l4": "Quattro"])
        // Another start of the app: what it compares with is what the phone keeps.
        let publication = try await phone.desk().review(try Made.next([(second, 2), (try first(), 1)], after: last))
        #expect(publication.previousVersion == 1)
        #expect(publication.listed == [Made.entry(second, revision: 2)])
        let file = try #require(publication.changes.first)
        #expect(publication.changes.count == 1)
        #expect((file.old?.revision, file.new?.revision) == (1, 2))
        #expect(file.changes.added.map(\.id) == ["l4"])
        #expect(file.changes.changed.map(\.old.texts) == [["Due"]])
        #expect(file.changes.changed.map(\.new.texts) == [["Due volte"]])
        #expect(file.changes.removed.map(\.id) == ["l3"])
        #expect((file.oldBuild, file.newBuild) == (1, 1))
    }

    @Test("A withdrawn file is told against the older one, whose lines come from the last signed set")
    func withdrawn() async throws {
        let (_, desk) = try await Phone.ready()
        let second = try Made.file(["l1": "Uno", "l9": "Falso"])
        let last = try await desk.publish([(second, 2), (try first(), 1)])
        let publication = try await desk.review(try Made.next([(try first(), 1)], after: last))
        #expect(publication.listed.isEmpty)
        #expect(publication.leftOut == [Made.entry(second, revision: 2)])
        #expect(publication.changes.map(\.changes.removed.count) == [1])
        #expect(publication.changes.first?.lines.last == .removed(try #require(second.lines.last)))
    }

    // MARK: The sample and the search

    @Test("A sample takes the first lines drawn of each kind, and a larger one adds to it")
    func sample() async throws {
        let (_, desk) = try await Phone.ready()
        let last = try await desk.publish([(try first(), 1)])
        let second = try Made.file(["l1": "Uno nuovo", "l4": "Quattro", "l5": "Cinque", "l6": "Sei"])
        let publication = try await desk.review(try Made.next([(second, 2)], after: last))
        let file = try #require(publication.changes.first)
        func ids(_ count: Int) -> [String] {
            file.sample(count).map { line in
                switch line {
                case .added(let line): "+\(line.id)"
                case .changed(let old, let new): "\(old.id)=\(new.id)"
                case .removed(let line): "-\(line.id)"
                }
            }
        }
        // The draw of the tests has the last first.
        #expect(ids(1) == ["+l6", "l1=l1", "-l3"])
        #expect(ids(2) == ["+l6", "+l5", "l1=l1", "-l3", "-l2"])
        #expect(ids(10).count == file.lines.count)
    }

    @Test("The search finds a changed line by every word of it, old or new, in any case and without accents")
    func search() async throws {
        let (_, desk) = try await Phone.ready()
        let last = try await desk.publish([(try Made.file(["l1": "Uno", "l2": "Due"]), 1)])
        let second = try Made.file(["l1": "Uno", "l2": "Qualità del caffè", "l3": "Pane e caffè"])
        let publication = try await desk.review(try Made.next([(second, 2)], after: last))
        #expect(publication.lines(with: "CAFFE").count == 2)
        #expect(publication.lines(with: "caffe qualita").count == 1)
        #expect(publication.lines(with: "due").count == 1)
        #expect(publication.lines(with: "uno").isEmpty)
        #expect(publication.lines(with: " ").isEmpty)
        #expect(publication.lines(with: "l3").map(\.revision) == [2])
    }
}

@Suite("Signing app - what may be signed")
struct SigningRuleTests {
    @Test("A signing file whose files are not its entries', or that fails the text rule, is refused whole")
    func files() async throws {
        let (phone, desk) = try await Phone.ready()
        let file = try Made.file(["l1": "Uno"]), entry = Made.entry(file, revision: 1), bytes = file.written()
        let manifest = try Made.manifest([entry])
        let other = try Made.file(["l1": "Due"]).written()
        // Bytes that match their hash, with an address in a line.
        let bad = Data(String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "Uno", with: "www.a.it").utf8)
        let badHash = BankHash(of: bad, by: cryptography)
        let badManifest = try Made.manifest([
            BankEntry(market: "it-IT", part: "curated", revision: 1, schema: 1, hash: badHash, bytes: bad.count),
        ])
        #expect(throws: Never.self) { try SigningFile(
            Made.signing(manifest, with: [(entry.hash, bytes)]), cryptography: cryptography) }
        let refused: [(Data, (SigningFileRefusal) -> Bool)] = [
            (Made.signing(manifest, with: [(entry.hash, other)]), { $0 == .file(entry.hash, .notReceived) }),
            (Made.signing(manifest, with: []), { $0 == .missingFile(entry.hash) }),
            (Made.signing(manifest, with: [(badHash, bad)]), { $0 == .unnamedFile }),
            (Made.signing(manifest, with: [(entry.hash, bytes)]) + Data(" ".utf8), { $0 == .message(.syntax) }),
            (Made.signing(badManifest, with: [(badHash, bad)]), {
                if case .file(badHash, .unreadable) = $0 { true } else { false }
            }),
        ]
        for (index, (signing, isRight)) in refused.enumerated() {
            do {
                _ = try await desk.review(signing)
                Issue.record("\(index) was taken")
            } catch DeskRefusal.signingFile(let refusal) {
                #expect(isRight(refusal), "\(index): \(refusal)")
            }
        }
        #expect(phone.reasons.isEmpty)
    }

    @Test("Another epoch, version or previous manifest than the next one's is refused")
    func next() async throws {
        let (_, desk) = try await Phone.ready()
        let file = try Made.file(["l1": "Uno"]), entry = Made.entry(file, revision: 1)
        func review(_ manifest: BankManifestContent, with files: [(BankHash, Data)]) async -> DeskRefusal? {
            do throws(DeskRefusal) {
                _ = try await desk.review(Made.signing(manifest, with: files))
                return nil
            } catch {
                return error
            }
        }
        let new = [(entry.hash, file.written())], some = BankHash(String(repeating: "a", count: 64))
        #expect(await review(try Made.manifest(epoch: 2, [entry]), with: new) == .signingFile(.message(.epoch)))
        #expect(await review(try Made.manifest(version: 2, previous: some, [entry]), with: new)
            == .signingFile(.message(.field("version"))))
        let last = try await desk.publish([(file, 1)]).manifest.fingerprint
        let version = DeskRefusal.signingFile(.message(.field("version")))
        #expect(await review(try Made.manifest([entry]), with: new) == version)
        #expect(await review(try Made.manifest(version: 3, previous: last, [entry]), with: []) == version)
        #expect(await review(try Made.manifest(version: 2, previous: some, [entry]), with: [])
            == .signingFile(.message(.field("previous"))))
        #expect(await review(try Made.manifest(version: 2, previous: last, [entry]), with: []) == nil)
    }

    @Test("A signed hash with another revision, an older revision and a file brought twice are refused")
    func revisions() async throws {
        let (_, desk) = try await Phone.ready()
        let file = try Made.file(["l1": "Uno"]), other = try Made.file(["l1": "Due"])
        let last = try await desk.publish([(file, 3)])
        let revision = DeskRefusal.signingFile(.message(.field("revision")))
        await #expect(throws: revision) { try await desk.review(try Made.next([(file, 4)], after: last)) }
        await #expect(throws: revision) { try await desk.review(try Made.next([(file, 3), (other, 2)], after: last)) }
        let entry = Made.entry(file, revision: 3)
        let manifest = try Made.manifest(version: 2, previous: last.manifest.fingerprint, [entry])
        await #expect(throws: DeskRefusal.signedAlready(entry.hash)) {
            try await desk.review(Made.signing(manifest, with: [(entry.hash, file.written())]))
        }
    }
}
