import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif
@testable import PrestoCVCoachFiles
import PrestoCVApplication
import PrestoCVCoreTestSupport
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

// MARK: - The world of a test

/// A cook's form, with a flag and an employer type the coach asks about.
enum CoachFileFixtures {
    static let provenance = Provenance(promptVersion: "fixture-1", date: "2026-12-20", inputsHash: "0")

    static let cook = TradeCV(
        trade: "cook", market: .italy, language: "it",
        names: TradeNames(shown: "Cuoco/a", gendered: GenderedName(masculine: "Cuoco", feminine: "Cuoca"),
                          aliases: ["chef"]),
        vocabulary: Vocabulary(slots: ["years", "employer"], flags: ["haccp"], roles: [], employerTypes: ["canteen"],
                               acronyms: ["HACCP"]),
        summary: Band.allCases.map { band in
            SummaryBand(band: band, sentences: [
                Line(id: "s1", forms: [.neutral("Lavoro in cucina da {years|anno|anni}.")],
                     requires: [], core: false, origin: .written, source: "fixture"),
            ])
        },
        roles: [], skills: [], norms: [], provenance: provenance)

    static func cookForm() throws -> TradeForm {
        TradeForm(cv: cook, hash: try #require(FormHash(String(repeating: "0123456789abcdef", count: 4))))
    }

    /// The cook's form under a trade id longer than any the session's file keeps: a session over it would not read
    /// back.
    static func formTheFileCannotName() throws -> TradeForm {
        let trade = String(repeating: "c", count: CoachSessionFileV1.maxIDCharacters + 1)
        let renamed = TradeCV(trade: trade, market: cook.market, language: cook.language, names: cook.names,
                              vocabulary: cook.vocabulary, summary: cook.summary, roles: cook.roles,
                              skills: cook.skills, norms: cook.norms, provenance: cook.provenance)
        return TradeForm(cv: renamed, hash: try cookForm().hash)
    }

    static let seed = CVID(UUID(uuidString: "5A1E5A1E-0000-4000-8000-000000000874") ?? UUID())
    static let thisYear = 2026
    static let languages = ["it", "de", "en", "es", "fr", "pt"]
    static let italian = DocumentLanguage("it") ?? .english
    /// A start with a fraction of a second, which the store keeps as whole seconds.
    static let started = Date(timeIntervalSince1970: 1_797_000_000.75)

    /// A session over `form` with Anna's answers up to the employer, and the city skipped.
    static func halfway(_ form: TradeForm?) throws -> PendingCoachSession {
        var session = CoachSession(script: form.map { Script(form: $0.cv, languages: languages) }
            ?? .withoutForm(searchedFor: "", languages: languages))
        try session.handle(.answer(.text("Anna Rossi")), thisYear: thisYear)
        let role: Answer = form == nil ? .text("Cuoca di linea") : .choice(.roleName(.feminine))
        try session.handle(.answer(role), thisYear: thisYear)
        try session.handle(.answer(.text("12")), thisYear: thisYear)
        try session.handle(.answer(.text("Trattoria da Ada")), thisYear: thisYear)
        try session.handle(.skip, thisYear: thisYear)
        return PendingCoachSession(language: italian, questions: italian, leftIn: [:], market: .italy, seed: seed,
                                   form: form, session: session,
                                   started: started, changed: started.addingTimeInterval(60))
    }

    /// The pending session as the store gives it back: the same, with its times in whole seconds.
    static func asStored(_ pending: PendingCoachSession) -> PendingCoachSession {
        PendingCoachSession(language: pending.language, questions: pending.questions, leftIn: pending.leftIn,
                            market: pending.market, seed: pending.seed,
                            form: pending.form, session: pending.session,
                            started: Date(timeIntervalSince1970: pending.started.timeIntervalSince1970.rounded(.down)),
                            changed: Date(timeIntervalSince1970: pending.changed.timeIntervalSince1970.rounded(.down)))
    }
}

/// The forms a test has on hand, by trade.
struct FormsOnHand: TradeForms {
    let forms: [String: TradeForm]

    func trades(in market: Market) async -> [TradeEntry] {
        forms.values.filter { $0.cv.market == market }.map { TradeEntry($0.cv) }
    }

    func form(of trade: String, in market: Market) async throws(TradeFormFailure) -> TradeForm {
        guard let form = forms[trade], form.cv.market == market else { throw .missing }
        return form
    }
}

/// Forms that fail to open, each with the same failure.
struct FormsThatFail: TradeForms {
    let failure: TradeFormFailure

    func trades(in market: Market) async -> [TradeEntry] { [] }

    func form(of trade: String, in market: Market) async throws(TradeFormFailure) -> TradeForm { throw failure }
}

/// A store's folder in the temporary folder, its store and its log.
struct World {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("coach-\(UUID().uuidString)", isDirectory: true)
    let logger = RecordingLogger()

    var file: URL { folder.appendingPathComponent("session.json") }
    var quarantine: URL { folder.appendingPathComponent("Quarantine", isDirectory: true) }

    /// The instant every store of a test says, unless the test gives it another.
    static let start = Date(timeIntervalSince1970: 1_780_000_000)

    func store(forms: [String: TradeForm]) -> CoachSessionFiles {
        CoachSessionFiles(folder: folder, forms: FormsOnHand(forms: forms),
                          languages: CoachFileFixtures.languages, logger: logger,
                          clock: FixedTimeSource(Self.start))
    }

    func store() throws -> CoachSessionFiles { store(forms: ["cook": try CoachFileFixtures.cookForm()]) }

    /// A store whose clock says `now`.
    func store(at now: Date) throws -> CoachSessionFiles {
        CoachSessionFiles(folder: folder, forms: FormsOnHand(forms: ["cook": try CoachFileFixtures.cookForm()]),
                          languages: CoachFileFixtures.languages, logger: logger, clock: FixedTimeSource(now))
    }

    func store(over forms: any TradeForms) -> CoachSessionFiles {
        CoachSessionFiles(folder: folder, forms: forms,
                          languages: CoachFileFixtures.languages, logger: logger, clock: FixedTimeSource(Self.start))
    }

    func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func bytes() -> Data? { FileManager.default.contents(atPath: file.path) }

    func quarantined() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: quarantine.path)) ?? []).sorted()
    }

    /// What each copy in the quarantine holds, in the order of the texts.
    func quarantinedTexts() -> [String] {
        quarantined().compactMap { name in
            (try? Data(contentsOf: quarantine.appendingPathComponent(name))).map { String(decoding: $0, as: UTF8.self) }
        }.sorted()
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: elsewhere)
    }

    /// A folder beside the store's, which a link in the store may point to.
    var elsewhere: URL { folder.appendingPathExtension("elsewhere") }

    /// A link in place of the quarantine, to a folder outside the store that holds one file of its own.
    func linkQuarantineElsewhere() throws {
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try Data("not the coach's".utf8).write(to: elsewhere.appendingPathComponent("keep.txt"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: quarantine, withDestinationURL: elsewhere)
    }

    /// The names in the folder outside the store.
    func elsewhereNames() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: elsewhere.path)) ?? []).sorted()
    }

    /// A link in place of the coach's folder, to a folder outside the store laid out as the store's own: a session's
    /// file holding `kept`, and in its quarantine a copy older than the retention, which a purge would remove.
    func linkFolderElsewhere(holding kept: String) throws {
        let quarantine = elsewhere.appendingPathComponent("Quarantine", isDirectory: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: true)
        try Data(kept.utf8).write(to: elsewhere.appendingPathComponent("session.json"))
        let copy = quarantine.appendingPathComponent("1~session.json")
        try Data("an old damaged copy".utf8).write(to: copy)
        let expired = Self.start.addingTimeInterval(-QuarantineRetention.seconds - 86_400)
        try FileManager.default.setAttributes([.modificationDate: expired], ofItemAtPath: copy.path)
        try FileManager.default.createSymbolicLink(at: folder, withDestinationURL: elsewhere)
    }

    /// Every entry under the folder outside the store, by its path there: a file with its text, a folder as such.
    func elsewhereEntries() -> [String: String] {
        var entries: [String: String] = [:]
        let walk = FileManager.default.enumerator(atPath: elsewhere.path)
        while let path = walk?.nextObject() as? String {
            let url = elsewhere.appendingPathComponent(path)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { continue }
            entries[path] = isFolder.boolValue
                ? "a folder" : String(decoding: FileManager.default.contents(atPath: url.path) ?? Data(), as: UTF8.self)
        }
        return entries
    }

    /// The answer to a question, in the language of that JSON.
    static func text(of question: String, in language: String) -> String {
        #"[{"question": "\#(question)", "answer": {"kind": "text", "text": "5"}, "language": \#(language)}]"#
    }

    /// The answer to the question on the qualities with one pick, the pick and the answer each with that JSON in it.
    static func quality(_ pick: String, language: String = "") -> String {
        #"[{"question": "qualities", "answer": {"kind": "picks", "picks": [{\#(pick)}]}\#(language)}]"#
    }

    /// A file of schema 1 written by hand, with `answers` as its answers' JSON and `extra` added at the top level.
    static func file(
        language: String = "it", questions: String = "it", trade: String? = "cook", answers: String,
        skipped: String = "[]", extra: String = ""
    ) -> String {
        """
        {"schemaVersion": 1, "language": "\(language)", "questions": "\(questions)", "market": "it-IT", \
        \(trade.map { "\"trade\": \"\($0)\", " } ?? "")\
        "seed": "5A1E5A1E-0000-4000-8000-000000000874", "started": "2026-12-12T10:00:00Z", \
        "changed": "2026-12-12T10:01:00Z", "answers": \(answers), "skipped": \(skipped)\(extra)}
        """
    }
}

// MARK: - The contract

@Suite("The coach's session closed halfway, kept in one file (R12)")
struct CoachSessionFilesTests {
    private static let tooLong = String(repeating: "a", count: AnswerLimits.maxCharacters + 1)
    let fixtures = CoachFileFixtures.self

    @Test("No session kept reads as none")
    func noneKept() async throws {
        let world = World()
        defer { world.remove() }
        #expect(try await world.store().load(thisYear: fixtures.thisYear) == nil)
    }

    @Test("A session saved reads back the same, at the same question, with its times in whole seconds",
          arguments: [true, false])
    func savedAndLoaded(withTrade: Bool) async throws {
        let world = World()
        defer { world.remove() }
        let pending = try fixtures.halfway(withTrade ? fixtures.cookForm() : nil)
        try await world.store().save(pending)
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded == fixtures.asStored(pending))
        #expect(loaded.session.answer(for: .employer) == .text("Trattoria da Ada"))
        #expect(loaded.session.skipped == [.jobCity])
        #expect(world.quarantined().isEmpty)
    }

    @Test("What the search had typed is there again when the chat closed before the question on the role, however long",
          arguments: ["Pizzaiolo", String(repeating: "Pizzaiolo ", count: 2_000)])
    func searchedForKept(text: String) async throws {
        let world = World()
        defer { world.remove() }
        var session = CoachSession(script: .withoutForm(searchedFor: text, languages: fixtures.languages))
        try session.handle(.answer(.text("Anna Rossi")), thisYear: fixtures.thisYear)
        let pending = PendingCoachSession(
            language: fixtures.italian, questions: fixtures.italian, leftIn: [:], market: .italy,
            seed: fixtures.seed, form: nil, session: session,
            started: fixtures.started, changed: fixtures.started)

        try await world.store().save(pending)
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))

        #expect(loaded == fixtures.asStored(pending))
        guard case .text(let start)? = loaded.session.prefill(for: .roleForm) else {
            Issue.record("The question on the role starts empty")
            return
        }
        #expect(start.hasPrefix("Pizzaiolo") && text.hasPrefix(start))
    }

    @Test("A file with no trade and nothing typed, as one written before, starts the question on the role empty")
    func nothingSearchedFor() async throws {
        let world = World()
        defer { world.remove() }
        try world.write(World.file(trade: nil, answers: "[]"))
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded.session.script.searchedFor.isEmpty)
        try await world.store().save(loaded)
        let bytes = try #require(world.bytes())
        #expect(!String(decoding: bytes, as: UTF8.self).contains("searchedFor"))
    }

    @Test("A session for a CV in another language keeps it, and one no market speaks has no market in its file",
          arguments: [("en", Market.unitedKingdom), ("tlh", nil)] as [(String, Market?)])
    func languageKept(tag: String, market: Market?) async throws {
        let world = World()
        defer { world.remove() }
        let codes = Script.languages(fixtures.languages, first: tag)
        let pending = PendingCoachSession(
            language: try #require(DocumentLanguage(tag)), questions: fixtures.italian, leftIn: [:], market: market,
            seed: fixtures.seed, form: nil,
            session: CoachSession(script: .withoutForm(searchedFor: "", languages: codes)),
            started: fixtures.started, changed: fixtures.started)

        try await world.store().save(pending)

        #expect(try await world.store().load(thisYear: fixtures.thisYear) == fixtures.asStored(pending))
        #expect(String(decoding: try #require(world.bytes()), as: UTF8.self).contains("market") == (market != nil))
    }

    @Test("A save replaces the session kept before, and leaves only the session's file")
    func saveReplaces() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        var pending = try fixtures.halfway(fixtures.cookForm())
        try await store.save(pending)
        try pending.session.handle(.answer(.text("2015")), thisYear: fixtures.thisYear)
        try await store.save(pending)
        #expect(try await store.load(thisYear: fixtures.thisYear)?.session.answer(for: .startYear) == .text("2015"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: world.folder.path) == ["session.json"])
    }

    @Test("A session's file is written atomically, and on iOS with complete protection")
    func writingOptions() {
        #if os(iOS)
        #expect(CoachSessionFiles.writingOptions == [.atomic, .completeFileProtection])
        #else
        #expect(CoachSessionFiles.writingOptions == [.atomic], "a Mac does not apply the protection")
        #endif
    }

    @Test("A file of a newer schema is left as it is: a read, a save and a removal say upgradeRequired")
    func newerLeftAlone() async throws {
        let world = World()
        defer { world.remove() }
        try world.write(#"{"schemaVersion": 2, "whatever": "a newer app wrote"}"#)
        let before = world.bytes()
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.upgradeRequired(version: 2)) { try await store.load(thisYear: 2026) }
        await #expect(throws: CoachSessionFailure.upgradeRequired(version: 2)) {
            try await store.save(try fixtures.halfway(nil))
        }
        await #expect(throws: CoachSessionFailure.upgradeRequired(version: 2)) { try await store.remove() }
        #expect(world.bytes() == before)
        #expect(world.quarantined().isEmpty)
    }

    @Test("The questions' language and the texts left in another than the CV's come back as they were kept")
    func languages() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        let codes = Script.languages(fixtures.languages, first: "en")
        var session = CoachSession(script: .withoutForm(searchedFor: "", languages: codes))
        try session.handle(.answer(.text("Marta Galli")), thisYear: fixtures.thisYear)
        try session.handle(.answer(.text("Giostraia")), thisYear: fixtures.thisYear)
        while case .asking(let question, _, _) = session.state, question.id != .qualities {
            try session.handle(.skip, thisYear: fixtures.thisYear)
        }
        try session.handle(.answer(.picks([
            .option(.quality("precision"), label: "Precision"), .ownWords("Colpo d'occhio"), .ownWords("Patience"),
        ])), thisYear: fixtures.thisYear)
        let pending = PendingCoachSession(
            language: .english, questions: fixtures.italian,
            leftIn: [
                .roleForm: ["Giostraia": fixtures.italian], .qualities: ["Colpo d'occhio": fixtures.italian],
            ],
            market: .unitedKingdom, seed: fixtures.seed, form: nil, session: session, started: World.start,
            changed: World.start)
        try await store.save(pending)
        let loaded = try await store.load(thisYear: fixtures.thisYear)
        #expect(loaded == pending)
        #expect(world.bytes().map { String(decoding: $0, as: UTF8.self) }?.contains("\"questions\"") == true)
    }

    @Test("A file that does not decode goes to the quarantine with its bytes, and the store then holds none",
          arguments: [
            (#"not JSON"#, "noEnvelope"),
            (#"{"schemaVersion": 1, "language": "it", "questions": "it", "market": "it-IT"}"#, "notACoachFile"),
            (World.file(answers: "[]").replacingOccurrences(of: #""language": "it", "#, with: ""), "notACoachFile"),
            (World.file(answers: "[]").replacingOccurrences(of: #""it-IT""#, with: "null"), "notACoachFile"),
            (World.file(answers: "[]").replacingOccurrences(of: #""market": "it-IT", "#, with: ""), "invalid"),
            (World.file(language: "IT", answers: "[]"), "invalid"),
            (World.file(language: "en", answers: "[]"), "invalid"),
            (World.file(answers: "[]").replacingOccurrences(of: #""questions": "it", "#, with: ""), "notACoachFile"),
            (World.file(questions: "IT", answers: "[]"), "invalid"),
            (World.file(answers: World.text(of: "years", in: "null")), "notACoachFile"),
            (World.file(answers: World.text(of: "years", in: #""EN""#)), "invalid"),
            (World.file(answers: World.text(of: "years", in: #""it""#)), "invalid"),
            (World.file(answers: World.text(of: "years", in: #""it-CH""#)), "invalid"),
            (World.file(answers: #"[{"question": "goals", "answer": {"kind": "yes"}, "language": "en"}]"#), "invalid"),
            (World.file(answers: World.quality(#""ownWords": "Occhio", "language": "it""#)), "invalid"),
            (World.file(answers: World.quality(#""ownWords": "Occhio", "language": null"#)), "notACoachFile"),
            (World.file(answers: World.quality(#""ownWords": "Occhio""#, language: #", "language": "en""#)), "invalid"),
            (World.file(answers: World.quality(
                #""choice": "quality:precision", "label": "Precision", "language": "en""#)), "invalid"),
            (World.file(answers: "[]", extra: #", "favouriteColour": "blue""#), "notACoachFile"),
            (World.file(answers: #"[{"question": "name", "answer": {"kind": "shout", "text": "Anna"}}]"#), "invalid"),
            (World.file(answers: #"[{"question": "name", "answer": {"kind": "text"}}]"#), "invalid"),
            (World.file(answers: "[]", skipped: #"["name", "name"]"#), "invalid"),
            (World.file(answers: "[]", extra: #", "searchedFor": "Pizzaiolo""#), "invalid"),
            (World.file(trade: nil, answers: "[]", extra: #", "searchedFor": """#), "invalid"),
            (World.file(trade: nil, answers: "[]", extra: #", "searchedFor": " Pizzaiolo""#), "invalid"),
            (World.file(trade: nil, answers: "[]", extra: #", "searchedFor": null"#), "notACoachFile"),
            (World.file(trade: nil, answers: "[]", extra: #", "searchedFor": "\#(tooLong)""#), "invalid"),
            (World.file(answers: "[]").replacingOccurrences(of: "it-IT", with: "xx-XX"), "invalid"),
            (World.file(answers: "[]").replacingOccurrences(of: "5A1E5A1E", with: "NOTAUUID"), "invalid"),
            (World.file(answers: "[]").replacingOccurrences(of: "10:00:00Z", with: "10:00:00.5Z"), "invalid"),
            (World.file(answers: "[]").replacingOccurrences(of: "10:00:00Z", with: "yesterday"), "notACoachFile"),
          ])
    func corruptQuarantined(text: String, reason: String) async throws {
        let world = World()
        defer { world.remove() }
        try world.write(text)
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.corrupt(quarantined: true)) { try await store.load(thisYear: 2026) }
        #expect(world.bytes() == nil)
        let copies = world.quarantined()
        #expect(copies.count == 1)
        let copy = copies.first.map { world.quarantine.appendingPathComponent($0).path }
        #expect(copy.flatMap(FileManager.default.contents(atPath:)) == Data(text.utf8))
        let entry = try #require(world.logger.entry("coach.session.quarantined"))
        #expect(entry.level == .notice)
        #expect(entry.fields.map(\.key) == ["reason"])
        #expect(entry.fields.first?.value == .token(reason))
        #expect(try await store.load(thisYear: 2026) == nil)
    }

    @Test("Two damaged files in a row keep both copies in the quarantine")
    func quarantineKeepsEveryCopy() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        try world.write("first")
        _ = try? await store.load(thisYear: 2026)
        try world.write("second")
        _ = try? await store.load(thisYear: 2026)
        #expect(world.quarantined().count == 2)
    }

    @Test("A link in place of the quarantine is not used: a damaged file stays, and the linked folder is untouched")
    func quarantineLinkNotFollowed() async throws {
        let world = World()
        defer { world.remove() }
        try world.linkQuarantineElsewhere()
        try world.write("damaged")
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.corrupt(quarantined: false)) { try await store.load(thisYear: 2026) }
        #expect(world.bytes() == Data("damaged".utf8), "the damaged file stays where it is")
        #expect(world.elsewhereNames() == ["keep.txt"])
        #expect(world.logger.entry("coach.session.quarantineFailed") != nil)
    }

    @Test("Erase everything removes a link in place of the quarantine as a link, and not what it points to")
    func eraseRemovesTheQuarantineLink() async throws {
        let world = World()
        defer { world.remove() }
        try world.linkQuarantineElsewhere()
        let store = try world.store()
        try await store.save(try fixtures.halfway(nil))
        let report = await store.eraseAll()
        #expect(report.remaining.isEmpty)
        #expect(world.bytes() == nil)
        #expect(world.elsewhereNames() == ["keep.txt"], "the folder the link points to keeps its files")
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: world.quarantine.path)) == nil)
    }

    @Test("A file in place of the quarantine is no quarantine: a damaged file stays, and erasing removes that file")
    func quarantineThatIsAFile() async throws {
        let world = World()
        defer { world.remove() }
        try world.write("damaged")
        try Data("a file".utf8).write(to: world.quarantine)
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.corrupt(quarantined: false)) { try await store.load(thisYear: 2026) }
        #expect(world.bytes() == Data("damaged".utf8))
        #expect(await store.eraseAll().remaining.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: world.quarantine.path))
    }

    @Test("Erase everything removes every entry of the coach's folder, a copy left by a write that did not end too")
    func eraseRemovesEveryEntry() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        try world.write("damaged")
        _ = try? await store.load(thisYear: 2026)
        try await store.save(try fixtures.halfway(nil))
        let stray = world.folder.appendingPathComponent(".session.json.k7Qx2")   // a crashed atomic write
        try Data(World.file(answers: #"[{"question": "name", "answer": {"kind": "text", "text": "Anna"}}]"#).utf8)
            .write(to: stray)
        #expect(await store.eraseAll() == EraseAllReport(erased: 3))
        #expect(try FileManager.default.contentsOfDirectory(atPath: world.folder.path).isEmpty)
    }

    @Test("Erase everything removes a link in place of the coach's folder as a link, and not what it points to")
    func eraseRemovesAFolderLink() async throws {
        let world = World()
        defer { world.remove() }
        try world.linkFolderElsewhere(holding: World.file(answers: "[]"))
        let before = world.elsewhereEntries()
        let store = try world.store()
        let report = await store.eraseAll()
        #expect(report.remaining.isEmpty, "nothing of the person's is left in the store's own folder")
        #expect(world.elsewhereEntries() == before, "the folder the link points to is not the store's")
        #expect(!FileManager.default.fileExists(atPath: world.folder.path))
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: world.folder.path)) == nil)
        #expect(try await store.load(thisYear: fixtures.thisYear) == nil)
    }

    @Test("A link in place of the coach's folder fails load, save and remove as unreadable; its target is untouched",
          arguments: [World.file(answers: #"[{"question": "name", "answer": {"kind": "text", "text": "Anna"}}]"#),
                      "damaged"])
    func folderLinkNotFollowed(kept: String) async throws {
        let world = World()
        defer { world.remove() }
        try world.linkFolderElsewhere(holding: kept)
        let before = world.elsewhereEntries()
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.load(thisYear: fixtures.thisYear) }
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.save(try fixtures.halfway(nil)) }
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.remove() }
        #expect(world.elsewhereEntries() == before, "nothing through the link is purged, moved, written or removed")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: world.folder.path) == world.elsewhere.path)
        let refused = world.logger.entries("coach.session.folderRefused")
        #expect(refused.map(\.level) == [.error, .error, .error])
        #expect(refused.map { $0.value("of") } == [.token("load"), .token("save"), .token("remove")])
    }

    @Test("A file in place of the coach's folder fails load, save and remove as unreadable; erasing removes it")
    func folderThatIsAFile() async throws {
        let world = World()
        defer { world.remove() }
        try Data("a file".utf8).write(to: world.folder)
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.load(thisYear: fixtures.thisYear) }
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.save(try fixtures.halfway(nil)) }
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.remove() }
        #expect(FileManager.default.contents(atPath: world.folder.path) == Data("a file".utf8))
        #expect(await store.eraseAll() == EraseAllReport(erased: 1))
        #expect(!FileManager.default.fileExists(atPath: world.folder.path))
    }

    @Test("A quarantine that cannot be listed stays named in the report, and the log says so")
    func unlistedQuarantineLogged() async throws {
        let world = World()
        defer {
            _ = chmod(world.quarantine.path, 0o755)
            world.remove()
        }
        let store = try world.store()
        try world.write("damaged")
        _ = try? await store.load(thisYear: 2026)
        try #require(chmod(world.quarantine.path, 0) == 0)
        let report = await store.eraseAll()
        #expect(report.remaining == [RemainingItem(kind: .coachSession, name: "Quarantine")])
        let entry = try #require(world.logger.entry("coach.session.notWritten"))
        #expect(entry.fields.first?.value == .token("erase"))
    }

    @Test("A copy kept longer than the quarantine's retention is removed when the coach opens; a newer one stays")
    func quarantinePurgedAfterRetention() async throws {
        let world = World()
        defer { world.remove() }
        let day: TimeInterval = 86_400
        try world.write("damaged first")
        _ = try? await world.store(at: World.start).load(thisYear: 2026)
        try world.write("damaged second")
        _ = try? await world.store(at: World.start.addingTimeInterval(10 * day)).load(thisYear: 2026)
        let lastDay = World.start.addingTimeInterval(QuarantineRetention.seconds)
        #expect(try await world.store(at: lastDay).load(thisYear: 2026) == nil)
        #expect(world.quarantinedTexts() == ["damaged first", "damaged second"], "a copy as old as the retention stays")
        #expect(try await world.store(at: lastDay.addingTimeInterval(1)).load(thisYear: 2026) == nil)
        #expect(world.quarantinedTexts() == ["damaged second"])
        let entry = try #require(world.logger.entry("coach.session.quarantinePurged"))
        #expect(entry.level == .notice && entry.fields.first?.value == .count(1))
    }

    @Test("The quarantine keeps its newest copies only, so a file damaged again and again never fills the device")
    func quarantineKeepsTheNewest() async throws {
        let world = World()
        defer { world.remove() }
        for index in 1...7 {
            try world.write("damaged \(index)")
            _ = try? await world.store(at: World.start.addingTimeInterval(TimeInterval(index))).load(thisYear: 2026)
        }
        #expect(CoachSessionFiles.maxQuarantined == 5)
        #expect(world.quarantinedTexts() == ["damaged 3", "damaged 4", "damaged 5", "damaged 6", "damaged 7"])
    }

    @Test("A copy the purge cannot remove stays, the log says so, and the coach still opens")
    func purgeFailureLogged() async throws {
        let world = World()
        defer {
            _ = chmod(world.quarantine.path, 0o755)
            world.remove()
        }
        try world.write("damaged")
        _ = try? await world.store(at: World.start).load(thisYear: 2026)
        try #require(chmod(world.quarantine.path, 0o555) == 0)
        let later = World.start.addingTimeInterval(QuarantineRetention.seconds + 1)
        #expect(try await world.store(at: later).load(thisYear: 2026) == nil)
        #expect(world.quarantinedTexts() == ["damaged"])
        let entry = try #require(world.logger.entry("coach.session.notWritten"))
        #expect(entry.fields.first?.value == .token("purge"))
    }

    @Test("A file over the size cap is too large: it is not read, and it is left as it is")
    func tooLarge() async throws {
        let world = World()
        defer { world.remove() }
        try world.write(String(repeating: " ", count: CoachSessionFiles.maxBytes + 1))
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.tooLarge) { try await store.load(thisYear: 2026) }
        await #expect(throws: CoachSessionFailure.tooLarge) { try await store.save(try fixtures.halfway(nil)) }
        #expect(world.bytes()?.count == CoachSessionFiles.maxBytes + 1)
        #expect(world.quarantined().isEmpty)
    }

    @Test("A link in place of the file is unreadable, and it is left as it is")
    func linkUnreadable() async throws {
        let world = World()
        defer { world.remove() }
        try FileManager.default.createDirectory(at: world.folder, withIntermediateDirectories: true)
        let target = world.folder.appendingPathComponent("elsewhere.json")
        try Data(World.file(answers: "[]").utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: world.file, withDestinationURL: target)
        let store = try world.store()
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.load(thisYear: 2026) }
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.save(try fixtures.halfway(nil)) }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: world.file.path) == target.path)
    }

    @Test("A session that would not read back is not written: the file keeps the session before, and the log says why")
    func wouldNotReadBack() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        let pending = try fixtures.halfway(nil)
        try await store.save(pending)
        let before = world.bytes()
        let unnamed = try fixtures.halfway(fixtures.formTheFileCannotName())
        await #expect(throws: CoachSessionFailure.wouldNotReadBack) { try await store.save(unnamed) }
        #expect(world.bytes() == before)
        let entry = try #require(world.logger.entry("coach.session.writeRefused"))
        #expect(entry.level == .error && entry.fields.first?.value == .token("invalid"))
    }

    @Test("A language in the person's own words, as long as an answer may be and on two lines, is kept and read back")
    func ownLanguageKept() async throws {
        let world = World()
        defer { world.remove() }
        var pending = try fixtures.halfway(nil)
        while case .asking(let question, _, _) = pending.session.state, question.id != .languages {
            try pending.session.handle(.skip, thisYear: fixtures.thisYear)
        }
        let language = "Napoletano\n" + String(repeating: "a", count: AnswerLimits.maxCharacters - 11)
        try pending.session.handle(.answer(.picks([.ownWords(language)])), thisYear: fixtures.thisYear)
        try pending.session.handle(.answer(.choice(.level(.native))), thisYear: fixtures.thisYear)
        try await world.store().save(pending)
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded == fixtures.asStored(pending))
        #expect(loaded.session.answer(for: .languageLevel(.written(language))) == .choice(.level(.native)))
    }

    @Test("The file keeps as many picks of one answer, and as long an answer, as the coach takes")
    func fileKeepsWhatTheCoachTakes() {
        #expect(CoachSessionFileV1.maxPicks == AnswerLimits.maxPicks)
        #expect(CoachSessionFileV1.fits(String(repeating: "a", count: AnswerLimits.maxCharacters)))
    }

    @Test("What the person said of the work, of the latest job and of an earlier one, reads back by its stored id")
    func workReadsBack() async throws {
        let world = World()
        defer { world.remove() }
        try world.write(World.file(answers: """
            [{"question": "jobTasks", "answer": {"kind": "text", "text": "Preparo i primi"}},
             {"question": "jobTools", "answer": {"kind": "text", "text": "Forno"}},
             {"question": "earlierJobs", "answer": {"kind": "yes"}},
             {"question": "earlierJob:1:tasks", "answer": {"kind": "text", "text": "Lavavo i piatti"}},
             {"question": "earlierJob:1:result", "answer": {"kind": "text", "text": "Promossa in cucina"}}]
            """, skipped: #"["jobResult"]"#))
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded.session.answers == [
            .jobTasks: .text("Preparo i primi"), .jobTools: .text("Forno"), .earlierJobs: .yes,
            .earlierJob(1, .tasks): .text("Lavavo i piatti"), .earlierJob(1, .result): .text("Promossa in cucina"),
        ])
        #expect(loaded.session.skipped == [.jobResult])
        try await world.store().save(loaded)
        #expect(try await world.store().load(thisYear: fixtures.thisYear)?.session == loaded.session)
    }

    @Test("An answer to a question the session does not ask, or of an unknown kind of question, is ignored")
    func unknownQuestionIgnored() async throws {
        let world = World()
        defer { world.remove() }
        try world.write(World.file(answers: """
            [{"question": "name", "answer": {"kind": "text", "text": "Anna Rossi"}},
             {"question": "flag:crane", "answer": {"kind": "yes"}},
             {"question": "favouriteColour", "answer": {"kind": "text", "text": "blu"}},
             {"question": "earlierJob:99:role", "answer": {"kind": "text", "text": "Gruista"}}]
            """))
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded.session.answers == [.name: .text("Anna Rossi")])
        #expect(world.quarantined().isEmpty)
    }

    @Test("A trade no longer bundled resumes as no trade, with the answers its questions still take")
    func tradeNoLongerBundled() async throws {
        let world = World()
        defer { world.remove() }
        try await world.store().save(try fixtures.halfway(fixtures.cookForm()))
        let loaded = try #require(try await world.store(forms: [:]).load(thisYear: fixtures.thisYear))
        #expect(loaded.form == nil)
        #expect(loaded.session.script.form == nil)
        #expect(loaded.session.answer(for: .name) == .text("Anna Rossi"))
        #expect(loaded.session.answer(for: .years) == .text("12"))
        #expect(loaded.session.answer(for: .employer) == .text("Trattoria da Ada"))
        #expect(loaded.seed == fixtures.seed)
        guard case .asking(let question, _, _) = loaded.session.state else { Issue.record("nothing asked"); return }
        #expect(question.id == .roleForm)
        let entry = try #require(world.logger.entry("coach.session.tradeMissing"))
        #expect(entry.level == .notice && entry.fields.isEmpty, "the trade is not named: it says what the person does")
    }

    @Test("A trade whose form is there and does not read fails the load as unreadable, and leaves the file as it is")
    func formUnreadable() async throws {
        let world = World()
        defer { world.remove() }
        try await world.store().save(try fixtures.halfway(fixtures.cookForm()))
        let before = world.bytes()
        let store = world.store(over: FormsThatFail(failure: .unreadable))
        await #expect(throws: CoachSessionFailure.unreadable) { try await store.load(thisYear: fixtures.thisYear) }
        #expect(world.bytes() == before, "the trade and its answers are still in the file")
        #expect(world.quarantined().isEmpty)
        #expect(world.logger.entry("coach.session.formUnreadable")?.level == .error)
        let loaded = try await world.store().load(thisYear: fixtures.thisYear)
        #expect(loaded?.form?.cv.trade == "cook", "once the form reads again, the session resumes over it")
    }

    @Test("A trade no longer bundled, from forms that say so, resumes as no trade with its answers")
    func formMissing() async throws {
        let world = World()
        defer { world.remove() }
        try await world.store().save(try fixtures.halfway(fixtures.cookForm()))
        let loaded = try #require(try await world.store(over: FormsThatFail(failure: .missing))
            .load(thisYear: fixtures.thisYear))
        #expect(loaded.form == nil)
        #expect(loaded.session.answer(for: .employer) == .text("Trattoria da Ada"))
    }

    /// A trade of the bank, as the search gives it.
    static let nurse = TradeEntry(
        trade: "nurse",
        names: TradeNames(
            shown: "Infermiere/a", gendered: GenderedName(masculine: "Infermiere", feminine: "Infermiera"),
            aliases: ["Infermiere professionale"]),
        isCurated: true, needs: ["opi-registration"], qualifications: ["bls-d"],
        close: CloseTrade(
            names: TradeNames(shown: "Assistente familiare", aliases: []), qualifications: ["care-qualification"]),
        qualificationNames: ["opi-registration": "Iscrizione all'OPI", "bls-d": "Attestato BLSD"])

    @Test("A session over a trade of the bank resumes with its trade, its answers and the same questions after them")
    func bankTrade() async throws {
        let world = World()
        defer { world.remove() }
        let year = CoachFileFixtures.thisYear
        var session = CoachSession(script: Script(trade: Self.nurse, languages: CoachFileFixtures.languages))
        let answers: [Answer] = [
            .text("Anna Rossi"), .choice(.roleName(.feminine)), .no, .yes, .choice(.roleName(.shown)),
        ]
        for answer in answers { try session.handle(.answer(answer), thisYear: year) }
        let kept = PendingCoachSession(
            language: CoachFileFixtures.italian, questions: CoachFileFixtures.italian, leftIn: [:], market: .italy,
            seed: CoachFileFixtures.seed, form: nil,
            session: session,
            started: CoachFileFixtures.started, changed: CoachFileFixtures.started)
        try await world.store(forms: [:]).save(kept)
        let read = try #require(try await world.store(forms: [:]).load(thisYear: year))
        #expect(read.form == nil)
        #expect(read.session.answers == session.answers)
        #expect(read.session.state == session.state, "the next question is the close trade's qualification")
        let trade = try #require(read.session.script.trade)
        #expect(trade.trade == "nurse")
        #expect(trade.needs == Self.nurse.needs && trade.qualifications == Self.nurse.qualifications)
        #expect(trade.close == Self.nurse.close)
        #expect(trade.qualificationNames == Self.nurse.qualificationNames)
        #expect(trade.names.gendered == Self.nurse.names.gendered)
    }

    /// The JSON of a trade of the bank that reads, with the one place that holds `old` changed to `new`.
    static func storedTrade(_ old: String = "", _ new: String = "") -> String {
        let trade = #""id": "a", "names": {"shown": "X"}, "needs": ["b"], "qualifications": ["b"]"#
            + #", "qualificationNames": {"b": "B"}"#
        return #", "bankTrade": {\#(old.isEmpty ? trade : trade.replacingOccurrences(of: old, with: new))}"#
    }

    @Test("A file whose trade of the bank does not read is damaged; the same file with the trade whole reads", arguments: [
        (#"{"shown": "X"}"#, #"{"shown": "X", "masculine": "X"}"#), (#""id": "a""#, #""id": """#),
        (#""needs": ["b"]"#, #""needs": [""]"#), (#""id": "a""#, #""id": "a", "x": 1"#),
        (#"{"b": "B"}"#, #"{"b": ""}"#),
    ])
    func damagedBankTrade(old: String, new: String) async throws {
        let world = World()
        defer { world.remove() }
        try world.write(World.file(trade: nil, answers: "[]", extra: Self.storedTrade()))
        let read = try await world.store().load(thisYear: CoachFileFixtures.thisYear)
        #expect(read?.session.script.trade?.trade == "a")
        try world.write(World.file(trade: nil, answers: "[]", extra: Self.storedTrade(old, new)))
        await #expect(throws: CoachSessionFailure.corrupt(quarantined: true)) {
            _ = try await world.store().load(thisYear: CoachFileFixtures.thisYear)
        }
    }

    @Test("A file with a bundled trade and one of the bank is damaged: it says two trades")
    func twoTrades() async throws {
        let world = World()
        defer { world.remove() }
        try world.write(World.file(answers: "[]", extra: Self.storedTrade()))
        await #expect(throws: CoachSessionFailure.corrupt(quarantined: true)) {
            _ = try await world.store().load(thisYear: CoachFileFixtures.thisYear)
        }
    }

    @Test("Removing the session leaves none; removing none is no failure")
    func removal() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        try await store.remove()
        try await store.save(try fixtures.halfway(nil))
        try await store.remove()
        #expect(world.bytes() == nil)
        #expect(try await store.load(thisYear: fixtures.thisYear) == nil)
    }

    @Test("Erase everything removes the session kept and its copies in the quarantine")
    func eraseEverything() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        try world.write("damaged")
        _ = try? await store.load(thisYear: 2026)
        try await store.save(try fixtures.halfway(fixtures.cookForm()))
        let outcome = try await EraseEverything(maintenance: InMemoryCVRepository(), legacy: InMemoryLegacyStore([]),
                                                others: [store])()
        #expect(outcome == .erased(2))
        #expect(world.bytes() == nil)
        #expect(world.quarantined().isEmpty)
        #expect(try await store.load(thisYear: fixtures.thisYear) == nil)
        #expect(await store.eraseAll() == EraseAllReport(erased: 0))
    }

    @Test("No log line holds a word of the person's answers")
    func logHoldsNoAnswer() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        let shout = #"[{"question": "name", "answer": {"kind": "shout", "text": "Annabella"}}]"#
        try world.write(World.file(answers: shout))
        _ = try? await store.load(thisYear: 2026)
        var unnamed = try fixtures.halfway(fixtures.formTheFileCannotName())
        try unnamed.session.handle(.edit(.name), thisYear: fixtures.thisYear)
        try unnamed.session.handle(.answer(.text("Annabella")), thisYear: fixtures.thisYear)
        _ = try? await store.save(unnamed)
        #expect(world.logger.entries.count == 2)
        #expect(!world.logger.entries.contains { $0.line.contains("Annabella") })
    }
}
