import Foundation
import Testing
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// A bank of invented lines: a driver, who needs a licence the app can ask for and has a close trade, a nurse, whose
/// degree the app has no question for, a pilot, who needs a permit it has none for and has a close trade, and a
/// warehouse worker.
private struct BankStub: PhraseBankReading {
    static let curatedHash = FormHash(String(repeating: "a", count: 64))!
    static let openHash = FormHash(String(repeating: "b", count: 64))!
    let named: [NamedBankFile]

    init() throws {
        named = [
            NamedBankFile(file: try .decoded(from: Data(Self.curated.utf8)), hash: Self.curatedHash),
            NamedBankFile(file: try .decoded(from: Data(Self.open.utf8)), hash: Self.openHash),
        ]
    }

    func namedFiles(of market: Market) async -> [NamedBankFile] { market == .italy ? named : [] }

    static let curated = """
        {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
         "trades": [
          {"id": "driver", "names": {"shown": "Autista", "aliases": []}, "occupations": [],
           "needs": "driving-licence", "closeTrade": "warehouse", "qualifications": ["driving-licence", "haccp"],
           "lines": ["it.p1", "it.d1", "it.food"]},
          {"id": "nurse", "names": {"shown": "Infermiere/a", "masculine": "Infermiere", "feminine": "Infermiera",
           "aliases": []}, "occupations": [], "needs": "invented-degree", "qualifications": ["invented-degree"],
           "lines": ["it.n1"]},
          {"id": "pilot", "names": {"shown": "Pilota", "aliases": []}, "occupations": [],
           "needs": "invented-permit", "closeTrade": "warehouse", "qualifications": ["invented-permit"],
           "lines": ["it.d1"]},
          {"id": "warehouse", "names": {"shown": "Magazziniere", "aliases": []}, "occupations": [],
           "qualifications": [], "lines": ["it.w1", "it.gap"]}],
         "lines": [
          {"id": "it.p1", "section": "profile", "texts": ["Guido da {years|anno|anni}."], "source": "prestocv"},
          {"id": "it.d1", "section": "duty", "texts": ["Consegne in città."], "source": "prestocv"},
          {"id": "it.food", "section": "skill", "texts": ["Trasporto di alimenti"], "needs": "haccp",
           "source": "prestocv"},
          {"id": "it.n1", "section": "duty", "texts": ["Rilevazione dei parametri vitali."], "source": "prestocv"},
          {"id": "it.w1", "section": "skill", "texts": ["Uso del muletto"], "source": "prestocv"},
          {"id": "it.gap", "section": "duty", "texts": ["Gestione di {shelves} scaffali."], "source": "prestocv"}]}
        """
    static let open = """
        {"schema": 1, "market": "it-IT", "part": "open", "minimumBuild": 1,
         "trades": [{"id": "driver", "names": {"shown": "Autista", "aliases": []}, "occupations": [],
           "qualifications": [], "lines": ["open.d1"]}],
         "lines": [{"id": "open.d1", "section": "duty", "texts": ["Controllo del veicolo."], "machine": true,
           "source": "53-3032.00"}]}
        """
}

@Suite("#720 · what the bank offers a CV")
struct ReadyLinesWorkflowTests {
    private let cv = CVID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
    private let job = EntryID(1)!

    private let records = CoachRecordsInMemory()

    private func workflow(isOffered: Bool = true) throws -> ReadyLinesWorkflow {
        ReadyLinesWorkflow(bank: try BankStub(), records: records, kinds: .standard, offered: { isOffered })
    }

    /// What the bank offers the CV of a person of `trade` who gave the coach these answers.
    private func offer(_ trade: String, holding flags: Set<String> = [], refused: Set<String> = [],
                       gender: Gender? = nil, years: Int? = nil, market: Market = .italy, job: EntryID?,
                       told: [String: Bool?] = [:],
                       in language: DocumentLanguage? = nil) async throws -> ReadyLinesOffer {
        var qualifications = Dictionary(uniqueKeysWithValues: refused.map { ($0, false) })
        for flag in flags { qualifications[flag] = true }
        try await records.save(CoachRecord(
            cv: cv, market: market, trade: trade, gender: gender, years: years, qualifications: qualifications))
        return await (try workflow()).offer(for: cv, in: language, job: job, qualifications: told)
    }

    private func lines(_ offer: ReadyLinesOffer) throws -> OfferedLines {
        guard case .lines(let lines) = offer else { throw NoLines(offer: offer) }
        return lines
    }

    private struct NoLines: Error { let offer: ReadyLinesOffer }

    @Test("each line goes to its place with its id, its source and the hash of its own file, the curated ones first")
    func places() async throws {
        let offered = try lines(try await offer("driver", holding: ["driving-licence", "haccp"], job: job))
        #expect(offered.lines.map(\.line.id.value) == ["it.p1", "it.d1", "it.food", "open.d1"])
        #expect(offered.lines.map(\.place) == [.summary, .experience(job), .skills, .experience(job)])
        #expect(offered.lines.map(\.form) 
            == [BankStub.curatedHash, BankStub.curatedHash, BankStub.curatedHash, BankStub.openHash])
        #expect(offered.lines.map(\.line.source) == ["prestocv", "prestocv", "prestocv", "53-3032.00"])
        #expect(offered.lines.allSatisfy { $0.state == .open })
        #expect(offered.trade == "Autista" && !offered.isCloseTrade && offered.unanswered.isEmpty)
        #expect(offered.dutiesWithoutAJob == 0)
    }

    @Test("a CV with nothing kept beside it, or with no trade of a list, is offered no line")
    func noRecord() async throws {
        #expect(await (try workflow()).offer(for: cv, in: nil, job: job, qualifications: [:]) == .none)
        try await records.save(CoachRecord(
            cv: cv, market: .italy, trade: nil, gender: nil, years: 6, qualifications: [:]))
        #expect(await (try workflow()).offer(for: cv, in: nil, job: job, qualifications: [:]) == .none)
    }

    @Test("a build that does not offer the coach offers no line")
    func notOffered() async throws {
        #expect(try await offer("warehouse", job: job) != .none)
        #expect(await (try workflow(isOffered: false)).offer(for: cv, in: nil, job: job, qualifications: [:]) == .none)
    }

    @Test("the trade goes by the name in the person's gender")
    func gender() async throws {
        let offer = try await offer("nurse", holding: ["invented-degree"], gender: .feminine, job: job)
        #expect(try lines(offer).trade == "Infermiera")
    }

    @Test("a line says where it comes from, and whether a machine translated it")
    func sources() async throws {
        let offered = try lines(try await offer("driver", holding: ["driving-licence"], job: job))
        let own = try #require(LineID("it.d1")), open = try #require(LineID("open.d1"))
        #expect(offered.sources[own] == ReadyLineSource(origin: .prestoCV, isCurated: true, isMachineTranslated: false))
        #expect(offered.sources[open] == ReadyLineSource(origin: .onet, isCurated: false, isMachineTranslated: true))
    }

    @Test("a line holds the person's answer, or the gap that waits for it, and says which it rests on")
    func pieces() async throws {
        let slot = LineSlot.counted("years", one: "anno", other: "anni")
        let empty = try lines(try await offer("driver", holding: ["driving-licence"], job: job))
        #expect(empty.lines.first?.pieces == [.text("Guido da "), .gap(slot), .text(".")])
        #expect(empty.lines.first?.label == .typicalOfTheTrade)
        let answered = try lines(try await offer(
            "driver", holding: ["driving-licence"], years: 6, job: job))
        #expect(answered.lines.first?.text == "Guido da 6 anni.")
        #expect(answered.lines.first?.label == .fromAnswers)
    }

    @Test("with no job the duties are left out and counted, so that the page can ask for one")
    func noJob() async throws {
        let offered = try lines(try await offer("driver", holding: ["driving-licence"], job: nil))
        #expect(offered.lines.map(\.line.id.value) == ["it.p1"])
        #expect(offered.dutiesWithoutAJob == 2)
    }

    @Test("a qualification the law asks for and the person said nothing of is asked before any line")
    func asks() async throws {
        #expect(try await offer("driver", job: job) == .asks(qualification: "driving-licence", trade: "Autista"))
    }

    @Test("a no, given here or to the coach, offers the close trade's lines and says what is missing")
    func refused() async throws {
        for offer in [try await offer("driver", job: job, told: ["driving-licence": false]),
                      try await offer("driver", refused: ["driving-licence"], job: job),
                      try await offer("driver", holding: ["driving-licence"], job: job,
                                      told: ["driving-licence": false])] {
            let offered = try lines(offer)
            #expect(offered.trade == "Magazziniere" && offered.isCloseTrade)
            #expect(offered.answered.first
                == QualificationAnswer(qualification: "driving-licence", holds: false, isRequired: true))
            #expect(offered.lines.map(\.line.id.value) == ["it.w1"], "a gap the app cannot ask for is not offered")
            #expect(offered.reserved["driving-licence"]?.map(\.value).sorted()
                == ["it.d1", "it.food", "it.p1", "open.d1"])
        }
    }

    @Test("each answer on a qualification is told, the trade's own first, with the lines each no keeps away")
    func answered() async throws {
        let offered = try lines(try await offer(
            "driver", holding: ["driving-licence"], refused: ["haccp", "plc"], job: job))
        #expect(offered.answered == [
            QualificationAnswer(qualification: "driving-licence", holds: true, isRequired: true),
            QualificationAnswer(qualification: "haccp", holds: false, isRequired: false),
        ])
        #expect(offered.reserved.mapValues { $0.map(\.value) } == ["haccp": ["it.food"]])
    }

    @Test("an answer changed or taken back on the page counts over the coach's, and is kept beside the CV when asked")
    func kept() async throws {
        let change: [String: Bool?] = ["driving-licence": nil, "haccp": false]
        let asked = try await offer("driver", holding: ["driving-licence", "haccp"], years: 6, job: job, told: change)
        #expect(asked == .asks(qualification: "driving-licence", trade: "Autista"))
        #expect(await records.record(of: cv)?.qualifications == ["driving-licence": true, "haccp": true])
        for (qualification, holds) in change {
            try await workflow().keep(
                ChangedAnswer(qualification: qualification, holds: holds, before: true), for: cv)
        }
        #expect(await records.record(of: cv) == CoachRecord(
            cv: cv, market: .italy, trade: "driver", gender: nil, years: 6, qualifications: ["haccp": false]))
        #expect(await (try workflow()).offer(for: cv, in: nil, job: job, qualifications: [:]) == asked)
    }

    @Test("an answer makes no record for a CV that has none")
    func keepsNothingWithoutARecord() async throws {
        try await workflow().keep(ChangedAnswer(qualification: "haccp", holds: true, before: nil), for: cv)
        #expect(await records.recorded().isEmpty)
    }

    @Test("an answer is kept over the record as it is then: a later no stays, and so do the other answers",
          arguments: [(holds: true, before: Bool?.none, kept: false), (true, false, true), (false, true, false)])
    func keptOverALaterAnswer(holds: Bool, before: Bool?, kept: Bool) async throws {
        _ = try await offer("driver", holding: ["driving-licence"], refused: ["haccp"], job: job)
        try await workflow().keep(ChangedAnswer(qualification: "haccp", holds: holds, before: before), for: cv)
        #expect(await records.record(of: cv)?.qualifications == ["driving-licence": true, "haccp": kept])
    }

    @Test("an answer that cannot be written is told")
    func notKept() async throws {
        _ = try await offer("driver", refused: ["haccp"], job: job)
        records.fails.withLock { $0 = true }
        await #expect(throws: CoachRecordFailure.self) {
            try await workflow().keep(ChangedAnswer(qualification: "haccp", holds: true, before: false), for: cv)
        }
    }

    @Test("a yes given here offers the trade's lines, over a no given to the coach, and tells what else may be asked")
    func yes() async throws {
        let offered = try lines(try await offer(
            "driver", refused: ["driving-licence"], job: job, told: ["driving-licence": true]))
        #expect(offered.trade == "Autista" && !offered.isCloseTrade)
        #expect(offered.unanswered == ["haccp"])
        #expect(!offered.lines.map(\.line.id.value).contains("it.food"))
        #expect(offered.reserved.isEmpty, "a line whose qualification is still to be asked is not kept from the person")
    }

    @Test("a qualification the app has no question for counts as not held, and with no close trade no line is offered")
    func unknownQualification() async throws {
        let offered = try lines(try await offer("nurse", job: job))
        #expect(offered.lines.isEmpty && !offered.isCloseTrade && offered.answered.isEmpty)
    }

    @Test("a trade that needs what the app has no question for offers nothing, and no close trade as if after a no")
    func unknownNeedWithACloseTrade() async throws {
        let unasked = try lines(try await offer("pilot", job: nil))
        #expect(unasked.trade == "Pilota" && !unasked.isCloseTrade && unasked.lines.isEmpty)
        #expect(unasked.dutiesWithoutAJob == 0 && unasked.unanswered.isEmpty)
        let refused = try lines(try await offer("pilot", refused: ["invented-permit"], job: job))
        #expect(refused.trade == "Magazziniere" && refused.isCloseTrade, "The person did say no")
    }

    @Test("a CV in another language than its market's is offered nothing new, and keeps its answers and what they need",
          arguments: ["en", "de-AT"])
    func anotherLanguage(tag: String) async throws {
        let language = DocumentLanguage(tag)
        let offered = try lines(try await offer(
            "driver", refused: ["driving-licence"], job: nil, in: language))
        #expect(offered.lines.isEmpty && offered.isInAnotherLanguage && !offered.isCloseTrade)
        #expect(offered.dutiesWithoutAJob == 0 && offered.unanswered.isEmpty)
        #expect(offered.answered.map(\.holds) == [false])
        #expect(offered.reserved["driving-licence"]?.map(\.value).sorted() == ["it.d1", "it.food", "it.p1", "open.d1"])
        let unasked = try lines(try await offer("driver", job: job, in: language))
        #expect(unasked.lines.isEmpty && unasked.answered.isEmpty, "Nothing is asked for lines that are not offered")
    }

    @Test("a CV in its market's language, in any region or not said, is offered the lines",
          arguments: ["it", "it-CH", nil])
    func ownLanguage(tag: String?) async throws {
        let offered = try lines(try await offer("warehouse", job: job, in: tag.flatMap { DocumentLanguage($0) }))
        #expect(offered.lines.map(\.line.id.value) == ["it.w1"] && !offered.isInAnotherLanguage)
    }

    @Test("a trade or a market the bank does not have offers nothing")
    func nothing() async throws {
        #expect(try await offer("florist", job: job) == .none)
        #expect(try await offer("driver", holding: ["driving-licence"], market: .germany, job: job) == .none)
    }
}
