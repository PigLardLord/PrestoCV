import Foundation
import Testing
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// A bank of invented lines: a driver, who needs a licence the app can ask for and has a close trade, a nurse, whose
/// degree the app has no question for, and a warehouse worker.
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

    func files(of market: Market) async -> [NamedBankFile] { market == .italy ? named : [] }

    static let curated = """
        {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
         "trades": [
          {"id": "driver", "names": {"shown": "Autista", "aliases": []}, "occupations": [],
           "needs": "driving-licence", "closeTrade": "warehouse", "qualifications": ["driving-licence", "haccp"],
           "lines": ["it.p1", "it.d1", "it.food"]},
          {"id": "nurse", "names": {"shown": "Infermiere/a", "masculine": "Infermiere", "feminine": "Infermiera",
           "aliases": []}, "occupations": [], "needs": "invented-degree", "qualifications": ["invented-degree"],
           "lines": ["it.n1"]},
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

    private func offer(_ trade: String, holding flags: Set<String> = [], refused: Set<String> = [],
                       slots: [String: String] = [:], market: Market? = .italy, job: EntryID?,
                       told: [String: Bool] = [:]) async throws -> ReadyLinesOffer {
        let answers = TradeAnswers(trade: trade, gender: nil, band: nil, slots: slots, flags: flags, roles: [],
                                   employerTypes: [], goals: [], qualities: [])
        let workflow = ReadyLinesWorkflow(bank: try BankStub(), market: market, answers: answers, refused: refused,
                                          kinds: .standard)
        return await workflow.offer(for: cv, job: job, qualifications: told)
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
        #expect(offered.trade == "Autista" && offered.missing == nil && offered.unanswered.isEmpty)
        #expect(offered.dutiesWithoutAJob == 0)
    }

    @Test("a session with no market is offered no line")
    func noMarket() async throws {
        #expect(try await offer("driver", holding: ["driving-licence"], market: nil, job: job) == .none)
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
            "driver", holding: ["driving-licence"], slots: ["years": "6"], job: job))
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
            #expect(offered.trade == "Magazziniere" && offered.missing == "driving-licence")
            #expect(offered.lines.map(\.line.id.value) == ["it.w1"], "a gap the app cannot ask for is not offered")
            #expect(offered.reserved.map(\.value).sorted() == ["it.d1", "it.food", "it.p1", "open.d1"])
        }
    }

    @Test("a yes given here offers the trade's lines, over a no given to the coach, and tells what else may be asked")
    func yes() async throws {
        let offered = try lines(try await offer(
            "driver", refused: ["driving-licence"], job: job, told: ["driving-licence": true]))
        #expect(offered.trade == "Autista" && offered.missing == nil)
        #expect(offered.unanswered == ["haccp"])
        #expect(!offered.lines.map(\.line.id.value).contains("it.food"))
        #expect(offered.reserved.isEmpty, "a line whose qualification is still to be asked is not kept from the person")
    }

    @Test("a qualification the app has no question for counts as not held, and with no close trade no line is offered")
    func unknownQualification() async throws {
        let offered = try lines(try await offer("nurse", job: job))
        #expect(offered.missing == "invented-degree" && offered.lines.isEmpty)
    }

    @Test("a trade or a market the bank does not have offers nothing")
    func nothing() async throws {
        #expect(try await offer("florist", job: job) == .none)
        #expect(try await offer("driver", holding: ["driving-licence"], market: .germany, job: job) == .none)
    }
}
