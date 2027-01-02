import Foundation
import Synchronization
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The bank as a test sets it: it gives `offer` for the answers, those kept too, and records what it was asked.
final class OfferingFake: ReadyLinesOffering {
    struct Asked: Equatable {
        let language: String?
        let qualifications: [String: Bool?]
    }

    private let answer = Mutex<@Sendable ([String: Bool]) -> ReadyLinesOffer>({ _ in .none })
    private let received = Mutex<[Asked]>([])
    private let keeps = Mutex<[[String: Bool?]]>([])
    private let beside = Mutex<[String: Bool]>([:])
    let gate = Gate()
    /// Whether nothing can be kept.
    let failsToKeep = Mutex(false)
    /// Runs as an answer is asked to be kept.
    let whenKeeping = Mutex<(@Sendable () async -> Void)?>(nil)

    /// What it kept beside the CV, in order.
    var kept: [[String: Bool?]] { keeps.withLock { $0 } }

    /// Keeps an answer given in another window.
    func answersElsewhere(_ qualification: String, holds: Bool) { beside.withLock { $0[qualification] = holds } }

    var asked: [Asked] { received.withLock { $0 } }

    func offers(_ offer: @escaping @Sendable ([String: Bool]) -> ReadyLinesOffer) {
        answer.withLock { $0 = offer }
    }

    func offer(
        for cv: CVID, in language: DocumentLanguage?, qualifications: [String: Bool?]
    ) async -> ReadyLinesOffer {
        received.withLock { $0.append(Asked(language: language?.tag, qualifications: qualifications)) }
        var told = beside.withLock { $0 }
        for (qualification, holds) in qualifications { told[qualification] = holds }
        let offer = answer.withLock { $0 }(told)
        await gate.pass()
        return offer
    }

    func keep(_ answer: ChangedAnswer, for cv: CVID) async throws(CoachRecordFailure) {
        await whenKeeping.withLock { $0 }?()
        if failsToKeep.withLock({ $0 }) { throw CoachRecordFailure() }
        keeps.withLock { $0.append([answer.qualification: answer.holds]) }
        beside.withLock { $0[answer.qualification] = answer.holds }
    }
}

/// The clipboard as a test sees it: each text copied, in order.
@MainActor
final class ClipboardSpy: TextCopying {
    private(set) var copied: [String] = []

    nonisolated init() {}

    func copy(_ text: String) { copied.append(text) }
}

extension ReadyLinesViewModel {
    /// The page beside `editor` over `bank`, whose phrases go to `clipboard`.
    static func over(
        _ bank: OfferingFake, beside editor: EditorViewModel, clipboard: ClipboardSpy = ClipboardSpy()
    ) -> ReadyLinesViewModel {
        ReadyLinesViewModel(
            editor: editor, offering: bank,
            examples: PhraseExamplesViewModel(editor: editor, clipboard: clipboard))
    }
}

/// Invented lines of a cook: three skills, and the lines with a gap a CV may have from when phrases were ticked.
enum CookLines {
    static let source = ReadyLineSource(origin: .prestoCV, isCurated: true, isMachineTranslated: false)
    static let esco = ReadyLineSource(origin: .esco, isCurated: false, isMachineTranslated: false)
    static let onet = ReadyLineSource(origin: .onet, isCurated: false, isMachineTranslated: true)

    static let skills = [
        line("k1", .skills, [.text("Gestione delle scorte")]), line("k2", .skills, [.text("Impiattamento")]),
        line("k3", .skills, [.text("Cottura a vapore")]),
    ]

    static func offer(_ skills: [LineProposal] = skills, examples: [PhraseExample] = [],
                      answered: [QualificationAnswer] = [], reserved: Set<LineID> = [],
                      from source: ReadyLineSource = source, inAnotherLanguage: Bool = false) -> ReadyLinesOffer {
        offer(skills.map { ($0, source) }, examples: examples, answered: answered, reserved: reserved,
              inAnotherLanguage: inAnotherLanguage)
    }

    /// The skills each from a source of its own.
    static func offer(_ skills: [(LineProposal, ReadyLineSource)], examples: [PhraseExample] = [],
                      answered: [QualificationAnswer] = [], reserved: Set<LineID> = [],
                      inAnotherLanguage: Bool = false) -> ReadyLinesOffer {
        .lines(OfferedLines(trade: "Cuoca", isCloseTrade: false, isInAnotherLanguage: inAnotherLanguage,
                            answered: answered, unanswered: [],
                            skills: skills.map(\.0),
                            sources: Dictionary(uniqueKeysWithValues: skills.map { ($0.0.line.id, $0.1) }),
                            examples: examples, reserved: ["haccp": reserved]))
    }

    /// `count` skills without a gap: `k1`, `k2`, …, by the first letter of their ids.
    static func many(_ count: Int, _ letter: String = "k") -> [LineProposal] {
        (1...count).map { line("\(letter)\($0)", .skills, [.text("Frase \(letter)\($0).")]) }
    }

    /// `count` phrases to copy in `place`: `p1`, … of the profile, `d1`, … of the duties.
    static func examples(_ count: Int, _ place: PhraseExample.Place) -> [PhraseExample] {
        let letter = place == .profile ? "p" : "d"
        return (1...count).map { number in
            guard let id = LineID("\(letter)\(number)") else { preconditionFailure("\(letter)\(number) is an id") }
            return PhraseExample(id: id, text: "Frase \(letter)\(number).", place: place)
        }
    }

    /// A line of the summary with a gap for a number.
    static let years = line("p1", .summary, [
        .text("Cucina da "), .gap(.counted("years", one: "anno", other: "anni")), .text("."),
    ])

    /// A line of the summary with a gap for a number and one for words.
    static let twoGaps = line("p2", .summary, [
        .text("Da "), .gap(.counted("years", one: "anno", other: "anni")), .text(" presso "), .gap(.plain("employer")),
        .text("."),
    ])

    /// A line of the summary with no gap.
    static let sentence = line("p3", .summary, [.text("Cucina di casa.")])

    /// A skill with a value to write.
    static let gappedSkill = line("k9", .skills, [.text("Impasti fino a "), .gap(.plain("kilos"))])

    /// A duty for `job`, with no gap.
    static func duty(job: EntryID) -> LineProposal {
        line("d1", .experience(job), [.text("Preparazione dei pasti.")])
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
