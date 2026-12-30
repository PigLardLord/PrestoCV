import Foundation
import Synchronization
import Testing
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// Italian texts for every tag, and the tags asked for.
private final class TextsStub: ProfileTextsReading {
    static let italian = ProfileTexts(
        oneYear: "{years} anno di esperienza.", years: "{years} anni di esperienza.", yearWords: ["anno", "anni"],
        ageBefore: ["ho"], ageAfter: [],
        qualities: ["reliability": "affidabilità", "precision": "attenzione ai dettagli"], and: "e")
    private let received = Mutex<[String]>([])

    var asked: [String] { received.withLock { $0 } }

    func texts(for tag: String) async -> ProfileTexts? {
        received.withLock { $0.append(tag) }
        return Self.italian
    }
}

/// An invented bank: a mason with a line on the years and one more, and a porter with no line on the years.
private struct BankStub: PhraseBankReading {
    static let trades = ["mason", "porter"]
    let file: NamedBankFile

    init() throws {
        file = NamedBankFile(file: try .decoded(from: Data(Self.json.utf8)),
                             hash: try #require(FormHash(String(repeating: "a", count: 64))))
    }

    func namedFiles(of market: Market) async -> [NamedBankFile] { [file] }

    static let json = """
        {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
         "trades": [
          {"id": "mason", "names": {"shown": "Muratore", "aliases": []}, "occupations": [],
           "qualifications": [], "lines": ["it.years", "it.walls"]},
          {"id": "porter", "names": {"shown": "Facchino", "aliases": []}, "occupations": [],
           "qualifications": [], "lines": ["it.loads"]}],
         "lines": [
          {"id": "it.years", "section": "profile", "texts": ["{years|anno|anni} nei cantieri."],
           "source": "prestocv"},
          {"id": "it.walls", "section": "profile", "texts": ["Pratica in tutte le fasi di un muro."],
           "source": "prestocv"},
          {"id": "it.loads", "section": "profile", "texts": ["Movimentazione dei carichi in sicurezza."],
           "source": "prestocv"}]}
        """
}

@Suite("#993 · the profile composed for a CV of the coach")
struct ComposedProfileWorkflowTests {
    private let id = CVID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
    private static let words = "Mi piace il lavoro fatto bene."

    private let records = CoachRecordsInMemory()
    private let profile = ProfileRecord(
        qualities: [.init(label: "Affidabilità", token: "reliability"), .init(label: "Pazienza", token: nil)],
        aboutThem: words, choice: .none)

    private func keepRecord(_ trade: String? = nil, years: Int? = nil, market: Market? = .italy) async throws {
        try await records.save(CoachRecord(
            cv: id, market: market, trade: trade, gender: nil, years: years, qualifications: [:], profile: profile))
    }

    private func workflow(_ texts: TextsStub = TextsStub(), isOffered: Bool = true) -> ComposedProfileWorkflow {
        ComposedProfileWorkflow(records: records, texts: texts, offered: { isOffered })
    }

    /// The CV of a person of `trade` who ticked every profile line of the bank that has no gap.
    private func ticked(_ trade: String, years: Int?) async throws -> (cv: CV, lines: [String]) {
        var cv = CV(id: id, personal: PersonalDetails(fullName: "Ada", summary: Self.words),
                    sections: CVSections(skills: [Skill(name: "Affidabilità"), Skill(name: "Pazienza")]))
        try await keepRecord(trade, years: years)
        let bank = ReadyLinesWorkflow(bank: try BankStub(), records: records, kinds: .standard, offered: { true })
        guard case .lines(let offer) = await bank.offer(for: id, in: nil, job: nil, qualifications: [:])
        else { return (cv, []) }
        let lines = offer.lines.filter { !$0.hasEmptyGap }
        for line in lines {
            try cv.keep(line)
            try cv.confirm(line: line.line.id)
        }
        return (cv, lines.compactMap(\.text))
    }

    @Test("for each trade, with any years, every sentence is a line, an answer or a fixed text of the app",
          arguments: BankStub.trades, [nil, 0, 1, 12] as [Int?])
    func onlyKnownWords(trade: String, years: Int?) async throws {
        let (cv, lines) = try await ticked(trade, years: years)
        let profile = try #require(await workflow().composer(for: cv)?.profile(of: cv))
        let fixed = ["Affidabilità.", "Pazienza.", "1 anno di esperienza.", "12 anni di esperienza."]
        let known = Set(lines + fixed + [Self.words])
        #expect(known.isSuperset(of: profile.sentences.map(\.text)))
        #expect(Set(profile.sentences.map(\.text)).isSuperset(of: lines + ["Affidabilità.", "Pazienza.", Self.words]))
        let counts = profile.text.split { !$0.isNumber }.map(String.init)
        #expect(counts.count <= 1, "the years are said once")
        #expect(counts.allSatisfy { Int($0) == years })
    }

    @Test("a CV with nothing kept beside it has no profile to propose, nor has any in a build without the coach")
    func nothingToPropose() async throws {
        let cv = CV(id: id, personal: PersonalDetails(summary: Self.words))
        #expect(await workflow().composer(for: cv) == nil)
        try await keepRecord(years: 5)
        #expect(await workflow(isOffered: false).composer(for: cv) == nil)
        #expect(await workflow().composer(for: cv)?.profile(of: cv)?.text == "5 anni di esperienza. " + Self.words)
    }

    @Test("a record written before the profile was kept gives the years")
    func recordWithNoProfile() async throws {
        try await records.save(CoachRecord(
            cv: id, market: .italy, trade: "mason", gender: nil, years: 5, qualifications: [:]))
        let cv = CV(id: id, personal: PersonalDetails(summary: Self.words))
        let profile = await workflow().composer(for: cv)?.profile(of: cv)
        #expect(profile?.sentences.map(\.source) == [.years, .text])
    }

    @Test("what the person decided is kept beside the CV, with all the rest, until it is taken back")
    func choice() async throws {
        try await keepRecord("mason", years: 5)
        let cv = CV(id: id)
        #expect(await workflow().composer(for: cv)?.choice == ProfileChoice.none)
        let choice = ProfileChoice(declined: ["5 anni di esperienza."],
                                   used: UsedProfile(before: Self.words, text: "Sono puntuale.", isEdited: true))
        try await workflow().keep(choice, for: id)
        #expect(await workflow().composer(for: cv)?.choice == choice)
        #expect(await records.record(of: id)?.trade == "mason")
        try await workflow().keep(.none, for: id)
        #expect(await records.record(of: id)?.profile == profile)
        records.fails.withLock { $0 = true }
        await #expect(throws: CoachRecordFailure.self) { try await workflow().keep(.none, for: id) }
    }

    @Test("a text cut off is left out by the rule of the corrections, in the CV's language or else the market's",
          arguments: [(nil, true), ("it", true), ("en", false), ("pl", false)] as [(String?, Bool)])
    func cutOffText(language tag: String?, isLeftOut: Bool) async throws {
        try await keepRecord(years: 5)
        let cv = CV(id: id, personal: PersonalDetails(summary: "Mi piace lavorare con"),
                    language: tag.flatMap { DocumentLanguage($0) })
        let profile = await workflow().composer(for: cv)?.profile(of: cv)
        #expect(profile?.leftOut == (isLeftOut ? ["Mi piace lavorare con"] : []))
    }

    @Test("the texts are of the CV's language, in the market's variety if it names none", arguments: [
        (nil, .portugal, ["pt-PT"]), ("pt", .portugal, ["pt-PT"]), ("pt-BR", .portugal, ["pt-BR"]),
        ("en", .portugal, ["en"]), ("pt", nil, ["pt"]), (nil, nil, []),
    ] as [(String?, Market?, [String])])
    func language(of tag: String?, market: Market?, asks expected: [String]) async throws {
        try await keepRecord(market: market)
        let texts = TextsStub()
        _ = await workflow(texts).composer(for: CV(id: id, language: tag.flatMap { DocumentLanguage($0) }))
        #expect(texts.asked == expected)
    }
}
