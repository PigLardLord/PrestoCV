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
        #expect(publication.changes.first?.addedTrades.map(\.trade.names.shown) == ["Cuoco/a"])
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
        // All that it lists, not the one file that it brings.
        #expect(publication.fileCount == 2)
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

    @Test("A search finds a line by a word that only its form for a man or for a woman has")
    func genderedSearch() async throws {
        let (_, desk) = try await Phone.ready()
        let file = try PhraseBankFile.decoded(from: Data(Self.whole.utf8))
        let publication = try await desk.review(try Made.next([(file, 1)]))
        for word in ["pronto", "PRONTA"] {
            #expect(publication.lines(with: word).map(\.line) == [.added(try #require(file.lines.first))], "\(word)")
        }
        #expect(publication.lines(with: "pronti").isEmpty)
    }

    // MARK: Every field of a file

    /// A file with a value in every field.
    private static let whole = #"""
        {"schema":1,"market":"it-IT","part":"open","minimumBuild":1,"trades":[\#
        {"id":"driver","names":{"shown":"Autista","masculine":"Autista","feminine":"Conducente",\#
        "aliases":["corriere"]},\#
        "occupations":["http://data.europa.eu/esco/occupation/11111111-1111-1111-1111-111111111111"],\#
        "needs":"adr","closeTrade":"porter","qualifications":["adr","forklift"],"lines":["l1","l2","l3"]},\#
        {"id":"porter","names":{"shown":"Facchino/a","aliases":[]},"occupations":[],"qualifications":[],\#
        "lines":["l3","l4"]},\#
        {"id":"mover","names":{"shown":"Traslocatore","aliases":[]},"occupations":[],"qualifications":[],\#
        "lines":["l4"]}],\#
        "qualificationNames":{"adr":"Patentino ADR"},"lines":[\#
        {"id":"l1","section":"duty","texts":["Uno"],"gendered":[{"m":"Pronto","f":"Pronta"}],"needs":"adr",\#
        "machine":true,"source":"prestocv"},\#
        {"id":"l2","section":"duty","texts":["Due"],"source":"prestocv"},\#
        {"id":"l3","section":"duty","texts":["Tre"],"source":"prestocv"},\#
        {"id":"l4","section":"duty","texts":["Quattro"],"source":"prestocv"}]}
        """#

    /// All that the changes of a file show, in short.
    private func shown(_ file: FileChanges) -> [String] {
        let trades = file.changedTrades.map { trade in
            "\(trade.id): \(trade.fields.map { "\($0)" }.joined(separator: " "))"
        }
        let lines = file.lines.map { line in
            switch line {
            case .added(let line): "+\(line.id)"
            case .changed(let old, let new): old == new ? "\(old.id) is the same" : "~\(new.id)"
            case .removed(let line): "-\(line.id)"
            }
        }
        return (file.oldBuild == file.newBuild ? [] : ["build \(file.oldBuild ?? 0) to \(file.newBuild ?? 0)"])
            + file.addedTrades.map { "+\($0.trade.id) at \($0.place)" } + trades
            + file.removedTrades.map { "-\($0.id)" }
            + (file.tradeOrder.map { ["order \($0.old) to \($0.new)"] } ?? [])
            + file.changes.qualificationNames.map { "\($0.token) \($0.old ?? "none") to \($0.new ?? "none")" } + lines
    }

    /// Another value for each field of the file, of a trade and of a line, and all that is then shown.
    static let changedFields: [(old: String, new: String, shown: [String])] = [
        (#""minimumBuild":1"#, #""minimumBuild":7"#, ["build 1 to 7"]),
        (#""Patentino ADR""#, #""ADR""#, ["adr Patentino ADR to ADR"]),
        (#""qualificationNames":{"adr":"Patentino ADR"},"#, "", ["adr Patentino ADR to none"]),
        (#""id":"mover""#, #""id":"loader""#, ["+loader at 3", "-mover"]),
        (#""shown":"Autista""#, #""shown":"Camionista""#, ["driver: names"]),
        (#""masculine":"Autista""#, #""masculine":"Camionista""#, ["driver: names"]),
        (#""feminine":"Conducente""#, #""feminine":"Autista""#, ["driver: names"]),
        (#"["corriere"]"#, "[]", ["driver: names"]),
        ("11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222", ["driver: occupations"]),
        (#""needs":"adr","closeTrade""#, #""needs":"forklift","closeTrade""#, ["driver: needs"]),
        (#""closeTrade":"porter","#, "", ["driver: closeTrade"]),
        (#"["adr","forklift"]"#, #"["adr"]"#, ["driver: qualifications"]),
        (#"["l1","l2","l3"]"#, #"["l1","l2"]"#, ["driver: lines"]),
        (#"["l1","l2","l3"]"#, #"["l2","l1","l3"]"#, ["driver: lines"]),
        (#"{"id":"l2","section":"duty""#, #"{"id":"l2","section":"skill""#, ["~l2"]),
        (#""Due""#, #""Due volte""#, ["~l2"]),
        (#""f":"Pronta""#, #""f":"Capace""#, ["~l1"]),
        (#""needs":"adr","machine""#, #""machine""#, ["~l1"]),
        (#""machine":true,"#, "", ["~l1"]),
        (#"["Due"],"source":"prestocv""#, #"["Due"],"source":"00-0000.00""#, ["~l2"]),
    ]

    @Test("Another value in any field of a file is shown, and nothing else is", arguments: changedFields)
    func everyField(_ field: (old: String, new: String, shown: [String])) async throws {
        try #require(Self.whole.components(separatedBy: field.old).count == 2)
        let old = try PhraseBankFile.decoded(from: Data(Self.whole.utf8))
        let changed = Self.whole.replacingOccurrences(of: field.old, with: field.new)
        let new = try PhraseBankFile.decoded(from: Data(changed.utf8))
        let (_, desk) = try await Phone.ready()
        let last = try await desk.publish([(old, 1)])
        let publication = try await desk.review(try Made.next([(new, 2), (old, 1)], after: last))
        let file = try #require(publication.changes.first)
        #expect(shown(file) == field.shown)
        for trade in file.changedTrades {
            #expect(trade.old == old.trades.first { $0.id == trade.id })
            #expect(trade.new == new.trades.first { $0.id == trade.id })
        }
        #expect(file.addedTrades.map(\.trade) == new.trades.filter { $0.id == "loader" })
        #expect(file.removedTrades == (file.addedTrades.isEmpty ? [] : old.trades.filter { $0.id == "mover" }))
    }

    /// What changes between two texts of the file, as the screens have it.
    private func changes(from old: String, to new: String) async throws -> FileChanges {
        let files = try [old, new].map { try PhraseBankFile.decoded(from: Data($0.utf8)) }
        let (_, desk) = try await Phone.ready()
        let last = try await desk.publish([(files[0], 1)])
        return try #require(try await desk.review(try Made.next([(files[1], 2)], after: last)).changes.first)
    }

    @Test("A trade that changes a field and its id together hides neither, on either side",
          arguments: changedFields.filter { $0.shown.first?.hasPrefix("driver: ") == true })
    func fieldWithNewID(_ field: (old: String, new: String, shown: [String])) async throws {
        func renamed(_ text: String) -> String {
            text.replacingOccurrences(of: #""id":"driver""#, with: #""id":"driver2""#)
        }
        let changed = Self.whole.replacingOccurrences(of: field.old, with: field.new)
        let same = try await changes(from: Self.whole, to: renamed(Self.whole)).changes
        #expect(try await changes(from: Self.whole, to: renamed(changed)).changes != same)
        #expect(try await changes(from: changed, to: renamed(Self.whole)).changes != same)
    }

    @Test("Another order of the trades that stay is shown")
    func tradeOrder() async throws {
        let old = try PhraseBankFile.decoded(from: Data(Self.whole.utf8))
        // The porter goes first.
        let porter = #"{"id":"porter""# + (Self.whole.components(separatedBy: #"{"id":"porter""#)[1]
            .components(separatedBy: #"{"id":"mover""#)[0])
        let turned = Self.whole.replacingOccurrences(of: porter, with: "")
            .replacingOccurrences(of: #""trades":["#, with: #""trades":["# + porter)
        let new = try PhraseBankFile.decoded(from: Data(turned.utf8))
        let (_, desk) = try await Phone.ready()
        let last = try await desk.publish([(old, 1)])
        let publication = try await desk.review(try Made.next([(new, 2)], after: last))
        #expect(shown(try #require(publication.changes.first))
            == [#"order ["driver", "porter", "mover"] to ["porter", "driver", "mover"]"#])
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

    // MARK: What was withdrawn

    @Test("A file withdrawn comes back under no revision the key has signed, whatever the last set holds",
          arguments: ["curated", "open"])
    func withdrawn(part: String) async throws {
        let (phone, desk) = try await Phone.ready()
        let good = try Made.file(["l1": "Uno"]), bad = try Made.file(["l1": "Falso"], part: part)
        var last = try await desk.publish([(bad, 5), (good, 1)])
        // The set after it lists an older file of the part, or none.
        last = try await desk.publish([(good, 1)], after: last)
        last = try await desk.publish([(good, 1)], after: last)
        let revision = DeskRefusal.signingFile(.message(.field("revision")))
        let other = try Made.file(["l1": "Altro"], part: part)
        // Another start of the app: what it signed is in what the phone keeps.
        for file in [(bad, 5), (other, 5), (other, 4)] {
            await #expect(throws: revision, "\(file.1)") {
                try await phone.desk().review(try Made.next([file, (good, 1)], after: last))
            }
        }
        let back = try await phone.desk().publish([(other, 6), (good, 1)], after: last)
        #expect(back.manifest.version == 4)
    }

    @Test("A new key starts with no revision signed")
    func newKeyStartsEmpty() async throws {
        let (_, desk) = try await Phone.ready()
        let file = try Made.file(["l1": "Uno"])
        _ = try await desk.publish([(try Made.file(["l1": "Due"]), 7)])
        _ = try await desk.makeKey(replacing: try key(1).fingerprint)
        _ = try await desk.importRootMessage(try Made.root(.key(try key(2)), epoch: 2))
        let publication = try await desk.review(try Made.next([(file, 1)], epoch: 2))
        #expect(publication.previousVersion == nil)
    }
}
