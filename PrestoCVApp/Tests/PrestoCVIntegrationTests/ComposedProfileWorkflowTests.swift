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

    func files(of market: Market) async -> [NamedBankFile] { [file] }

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

    private func answers(years: String?) -> [QuestionID: Answer] {
        var answers: [QuestionID: Answer] = [
            .goals: .text(Self.words),
            .qualities: .picks([.option(.quality("reliability"), label: "Affidabilità"), .ownWords("Pazienza")]),
        ]
        answers[.years] = years.map(Answer.text)
        return answers
    }

    private func composed(_ cv: CV, years: String?) async -> ComposedProfile? {
        let workflow = ComposedProfileWorkflow(answers: ProfileAnswers(answers(years: years)), market: .italy,
                                               texts: TextsStub())
        return await workflow.composer(for: cv).profile(of: cv)
    }

    /// The CV of a person of `trade` who ticked every profile line of the bank that has no gap.
    private func ticked(_ trade: String, years: String?) async throws -> (cv: CV, lines: [String]) {
        var cv = CV(id: id, personal: PersonalDetails(fullName: "Ada", summary: Self.words),
                    sections: CVSections(skills: [Skill(name: "Affidabilità"), Skill(name: "Pazienza")]))
        let slots = years.map { ["years": $0] } ?? [:]
        let person = TradeAnswers(trade: trade, gender: nil, band: nil, slots: slots, flags: [], roles: [],
                                  employerTypes: [], goals: [], qualities: [])
        let bank = ReadyLinesWorkflow(bank: try BankStub(), market: .italy, answers: person, refused: [],
                                      kinds: .standard)
        guard case .lines(let offer) = await bank.offer(for: id, job: nil, qualifications: [:]) else { return (cv, []) }
        let lines = offer.lines.filter { !$0.hasEmptyGap }
        for line in lines {
            try cv.keep(line)
            try cv.confirm(line: line.line.id)
        }
        return (cv, lines.compactMap(\.text))
    }

    @Test("for each trade, with any years, every sentence is a line, an answer or a fixed text of the app",
          arguments: BankStub.trades, [nil, "0", "1", "12"] as [String?])
    func onlyKnownWords(trade: String, years: String?) async throws {
        let (cv, lines) = try await ticked(trade, years: years)
        let profile = try #require(await composed(cv, years: years))
        let fixed = ["Affidabilità.", "Pazienza.", "1 anno di esperienza.", "12 anni di esperienza."]
        let known = Set(lines + fixed + [Self.words])
        #expect(known.isSuperset(of: profile.sentences.map(\.text)))
        #expect(Set(profile.sentences.map(\.text)).isSuperset(of: lines + ["Affidabilità.", "Pazienza.", Self.words]))
        let counts = profile.text.split { !$0.isNumber }.map(String.init)
        #expect(counts.count <= 1, "the years are said once")
        #expect(counts.allSatisfy { $0 == years })
    }

    @Test("the session's answers give the years, each quality with its option, and the person's words")
    func answersOfTheSession() {
        let read = ProfileAnswers(answers(years: "5"))
        #expect(read.years == 5 && read.yearsSlot == "years" && read.aboutThem == Self.words)
        #expect(read.qualities == [.init(label: "Affidabilità", token: "reliability"),
                                   .init(label: "Pazienza", token: nil)])
        let none = ProfileAnswers([:])
        #expect(none.years == nil && none.qualities.isEmpty && none.aboutThem == nil)
    }

    @Test("a text cut off is left out by the rule of the corrections, in the CV's language or else the market's",
          arguments: [(nil, true), ("it", true), ("en", false), ("pl", false)] as [(String?, Bool)])
    func cutOffText(language tag: String?, isLeftOut: Bool) async {
        let cv = CV(id: id, personal: PersonalDetails(summary: "Mi piace lavorare con"),
                    language: tag.flatMap { DocumentLanguage($0) })
        let profile = await composed(cv, years: "5")
        #expect(profile?.leftOut == (isLeftOut ? ["Mi piace lavorare con"] : []))
    }

    @Test("the texts are those of the CV's language, in the market's variety when it names only the language",
          arguments: [(nil, "pt-PT"), ("pt", "pt-PT"), ("pt-BR", "pt-BR"), ("en", "en")] as [(String?, String)])
    func language(of tag: String?, asks expected: String) async {
        let texts = TextsStub()
        let cv = CV(id: id, language: tag.flatMap { DocumentLanguage($0) })
        let workflow = ComposedProfileWorkflow(answers: ProfileAnswers([:]), market: .portugal, texts: texts)
        _ = await workflow.composer(for: cv)
        #expect(texts.asked == [expected])
    }

    @Test("with no market the texts are those of the CV's own language, and none when it says none",
          arguments: [("pt", ["pt"]), (nil, [])] as [(String?, [String])])
    func noMarket(language tag: String?, asks expected: [String]) async {
        let texts = TextsStub()
        let cv = CV(id: id, language: tag.flatMap { DocumentLanguage($0) })
        let workflow = ComposedProfileWorkflow(answers: ProfileAnswers([:]), market: nil, texts: texts)
        _ = await workflow.composer(for: cv)
        #expect(texts.asked == expected)
    }
}
