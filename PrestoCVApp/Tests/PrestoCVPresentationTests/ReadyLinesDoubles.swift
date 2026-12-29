import Foundation
import Synchronization
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The bank as a test sets it: it gives `offer` for the job it is asked for, and records what it was asked.
final class OfferingFake: ReadyLinesOffering {
    struct Asked: Equatable {
        let job: EntryID?
        let qualifications: [String: Bool?]
    }

    private let answer = Mutex<@Sendable (EntryID?, [String: Bool]) -> ReadyLinesOffer>({ _, _ in .none })
    private let received = Mutex<[Asked]>([])
    private let keeps = Mutex<[[String: Bool?]]>([])
    let gate = Gate()

    /// What it was asked to keep beside the CV, in order.
    var kept: [[String: Bool?]] { keeps.withLock { $0 } }

    var asked: [Asked] { received.withLock { $0 } }

    func offers(_ offer: @escaping @Sendable (EntryID?, [String: Bool]) -> ReadyLinesOffer) {
        answer.withLock { $0 = offer }
    }

    func offer(for cv: CVID, job: EntryID?, qualifications: [String: Bool?]) async -> ReadyLinesOffer {
        received.withLock { $0.append(Asked(job: job, qualifications: qualifications)) }
        let offer = answer.withLock { $0 }(job, qualifications.compactMapValues(\.self))
        await gate.pass()
        return offer
    }

    func keep(_ qualifications: [String: Bool?], for cv: CVID) async { keeps.withLock { $0.append(qualifications) } }
}

/// Invented lines of a cook: a sentence with a gap, a duty and a skill.
enum CookLines {
    static let source = ReadyLineSource(origin: .prestoCV, isCurated: true, isMachineTranslated: false)
    static let esco = ReadyLineSource(origin: .esco, isCurated: false, isMachineTranslated: false)
    static let onet = ReadyLineSource(origin: .onet, isCurated: false, isMachineTranslated: true)

    static func all(job: EntryID?) -> [LineProposal] {
        let years = LineSlot.counted("years", one: "anno", other: "anni")
        let gap = line("p1", .summary, [.text("Cucina da "), .gap(years), .text(".")])
        let duty = job.map { line("d1", .experience($0), [.text("Preparazione dei pasti.")]) }
        return [gap, duty, line("k1", .skills, [.text("Gestione delle scorte")])].compactMap { $0 }
    }

    static func offer(_ lines: [LineProposal], withoutAJob duties: Int = 0,
                      answered: [QualificationAnswer] = [], reserved: Set<LineID> = [],
                      from source: ReadyLineSource = source) -> ReadyLinesOffer {
        offer(lines.map { ($0, source) }, withoutAJob: duties, answered: answered, reserved: reserved)
    }

    /// The lines each from a source of its own.
    static func offer(_ lines: [(LineProposal, ReadyLineSource)], withoutAJob duties: Int = 0,
                      answered: [QualificationAnswer] = [], reserved: Set<LineID> = []) -> ReadyLinesOffer {
        .lines(OfferedLines(trade: "Cuoca", isCloseTrade: false, answered: answered, unanswered: [],
                            lines: lines.map(\.0),
                            sources: Dictionary(uniqueKeysWithValues: lines.map { ($0.0.line.id, $0.1) }),
                            dutiesWithoutAJob: duties, reserved: ["haccp": reserved]))
    }

    /// `count` lines without a gap that go in `place`: `s1`, `s2`, …, by the first letter of their ids.
    static func many(_ count: Int, _ letter: String, in place: ProposalPlace) -> [LineProposal] {
        (1...count).map { line("\(letter)\($0)", place, [.text("Frase \(letter)\($0).")]) }
    }

    /// `count` duties for `job`, none without one.
    static func duties(_ count: Int, for job: EntryID?) -> [LineProposal] {
        job.map { many(count, "d", in: .experience($0)) } ?? []
    }

    /// A line of the summary with a gap for a number and one for words.
    static let twoGaps = line("p2", .summary, [
        .text("Da "), .gap(.counted("years", one: "anno", other: "anni")), .text(" presso "), .gap(.plain("employer")),
        .text("."),
    ])

    /// A skill with a value to write.
    static let gappedSkill = line("k9", .skills, [.text("Impasti fino a "), .gap(.plain("kilos"))])

    /// A duty with a gap, for `job`.
    static func gappedDuty(job: EntryID) -> LineProposal {
        line("d2", .experience(job), [.text("Pasti per "), .gap(.plain("meals")), .text(".")])
    }

    private static func line(_ id: String, _ place: ProposalPlace, _ pieces: [ProposalPiece]) -> LineProposal {
        guard let id = LineID(id), let line = TradeLine(id: id, source: "prestocv"),
              let hash = FormHash(String(repeating: "a", count: 64)),
              let proposal = LineProposal(line: line, form: hash, place: place, pieces: pieces,
                                            label: .typicalOfTheTrade)
        else { preconditionFailure("\(id) is a line") }
        return proposal
    }
}
