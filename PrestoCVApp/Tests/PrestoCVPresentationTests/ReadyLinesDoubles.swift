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
        let qualifications: [String: Bool]
    }

    private let answer = Mutex<@Sendable (EntryID?, [String: Bool]) -> ReadyLinesOffer>({ _, _ in .none })
    private let received = Mutex<[Asked]>([])
    let gate = Gate()

    var asked: [Asked] { received.withLock { $0 } }

    func offers(_ offer: @escaping @Sendable (EntryID?, [String: Bool]) -> ReadyLinesOffer) {
        answer.withLock { $0 = offer }
    }

    func offer(for cv: CVID, job: EntryID?, qualifications: [String: Bool]) async -> ReadyLinesOffer {
        received.withLock { $0.append(Asked(job: job, qualifications: qualifications)) }
        let offer = answer.withLock { $0 }(job, qualifications)
        await gate.pass()
        return offer
    }
}

/// Invented lines of a cook: a sentence with a gap, a duty and a skill.
enum CookLines {
    static let source = ReadyLineSource(origin: .prestoCV, isCurated: true, isMachineTranslated: false)

    static func all(job: EntryID?) -> [LineProposal] {
        let years = LineSlot.counted("years", one: "anno", other: "anni")
        let gap = line("p1", .summary, [.text("Cucina da "), .gap(years), .text(".")])
        let duty = job.map { line("d1", .experience($0), [.text("Preparazione dei pasti.")]) }
        return [gap, duty, line("k1", .skills, [.text("Gestione delle scorte")])].compactMap { $0 }
    }

    static func offer(_ lines: [LineProposal], withoutAJob duties: Int = 0,
                      reserved: Set<LineID> = []) -> ReadyLinesOffer {
        .lines(OfferedLines(trade: "Cuoca", missing: nil, unanswered: [], lines: lines,
                            sources: Dictionary(uniqueKeysWithValues: lines.map { ($0.line.id, source) }),
                            dutiesWithoutAJob: duties, reserved: reserved))
    }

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
