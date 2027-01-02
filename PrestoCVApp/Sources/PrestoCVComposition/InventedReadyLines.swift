#if DEBUG
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Synchronization

/// Invented ready lines, in place of the phrase bank's, for the tests of their card and their page (#720). They hold no
/// one's data and are in no bank. They exist in Debug builds only (`ReleaseHygieneTests`) and are chosen by the
/// composition from a launch argument (`LaunchFixtures`).
final class InventedReadyLines: ReadyLinesOffering {
    /// What the bank would hold for the trade
    enum Bank: String, CaseIterable, Equatable, Sendable {
        /// Skills and phrases written for the bank
        case curated
        /// Skills of the public databases only, some translated by a machine, and so no phrase to copy
        case open
        /// Both: the open skills come under the curated ones
        case both
        /// A trade whose qualification is asked before any line is offered
        case asks
        /// The same, with no close trade for a no
        case alone
    }

    static let qualification = "oss-qualification"
    /// The skill that asks for it, "Imballaggio"
    private static let needsTheQualification = "c-k2"

    let bank: Bank
    /// The answers given on each CV's page, while the app is open: nothing is written.
    private let kept = Mutex<[CVID: [String: Bool]]>([:])

    init(bank: Bank) { self.bank = bank }

    @concurrent func offer(
        for cv: CVID, in language: DocumentLanguage?, qualifications: [String: Bool?]
    ) async -> ReadyLinesOffer {
        switch bank {
        case .curated: Self.lines(Self.curated, Self.phrases, trade: "Magazziniera")
        case .open: Self.lines(Self.open, [], trade: "Sarta")
        case .both: Self.lines(Self.curated + Self.open, Self.phrases, trade: "Magazziniera")
        case .asks, .alone:
            switch qualifications[Self.qualification] ?? kept.withLock({ $0[cv]?[Self.qualification] }) {
            case nil: .asks(qualification: Self.qualification, trade: "Operatrice socio-sanitaria")
            case let holds?:
                Self.lines(holds || bank == .asks ? Self.curated : [], holds || bank == .asks ? Self.phrases : [],
                           trade: holds ? "Operatrice socio-sanitaria" : "Assistente familiare", holds: holds)
            }
        }
    }

    @concurrent func keep(_ answer: ChangedAnswer, for cv: CVID) async throws(CoachRecordFailure) {
        kept.withLock { $0[cv, default: [:]][answer.qualification] = answer.holds }
    }

    private struct Skill {
        let id: String
        let words: String
        let source: ReadyLineSource

        init(_ id: String, _ words: String, _ source: ReadyLineSource) {
            self.id = id
            self.words = words
            self.source = source
        }

        var proposal: LineProposal? {
            guard let id = LineID(id), let line = TradeLine(id: id, source: "invented"),
                  let hash = FormHash(String(repeating: "0", count: 64)) else { return nil }
            return LineProposal(
                line: line, form: hash, place: .skills, pieces: [.text(words)], label: .typicalOfTheTrade)
        }
    }

    private static func lines(
        _ skills: [Skill], _ phrases: [PhraseExample], trade: String, holds: Bool? = nil
    ) -> ReadyLinesOffer {
        let reserved: Set<String> = holds == false ? [needsTheQualification] : []
        let offered = skills.filter { !reserved.contains($0.id) }.compactMap { skill in
            skill.proposal.map { (proposal: $0, source: skill.source) }
        }
        return .lines(OfferedLines(
            trade: trade, isCloseTrade: holds == false && !skills.isEmpty, isInAnotherLanguage: false,
            answered: holds.map {
                [QualificationAnswer(qualification: qualification, holds: $0, isRequired: true, name: "Attestato OSS")]
            } ?? [],
            unanswered: [], skills: offered.map(\.proposal),
            sources: Dictionary(
                offered.map { ($0.proposal.line.id, $0.source) }, uniquingKeysWith: { first, _ in first }),
            examples: phrases, reserved: [qualification: Set(reserved.compactMap(LineID.init))]))
    }

    private static let own = ReadyLineSource(origin: .prestoCV, isCurated: true, isMachineTranslated: false)
    private static let esco = ReadyLineSource(origin: .esco, isCurated: false, isMachineTranslated: false)
    private static let onet = ReadyLineSource(origin: .onet, isCurated: false, isMachineTranslated: true)

    private static let phrases: [PhraseExample] = [
        ("c-p1", .profile, "Lavoro in magazzino con ordine e attenzione alla merce."),
        ("c-p2", .profile, "Abituata ai turni e ai ritmi delle spedizioni."),
        ("c-p3", .profile, "Uso ogni giorno terminali e lettori di codici."),
        ("c-p4", .profile, "Lavoro bene in squadra e rispetto le consegne."),
        ("c-d1", .duties, "Ricevo la merce e controllo i documenti di trasporto."),
        ("c-d2", .duties, "Preparo gli ordini con il lettore di codici a barre."),
        ("c-d3", .duties, "Sistemo la merce sugli scaffali."),
        ("c-d4", .duties, "Imballo i colli e preparo i bancali."),
        ("c-d5", .duties, "Carico e scarico i camion."),
        ("c-d6", .duties, "Tengo aggiornate le giacenze."),
        ("c-d7", .duties, "Faccio l’inventario a fine mese."),
        ("c-d8", .duties, "Segnalo la merce rovinata."),
    ].compactMap { (id: String, place: PhraseExample.Place, text: String) in
        LineID(id).map { PhraseExample(id: $0, text: text, place: place) }
    }

    private static let curated: [Skill] = [
        Skill("c-k1", "Preparazione degli ordini", own),
        Skill("c-k2", "Imballaggio", own),
        Skill("c-k3", "Inventario", own),
        Skill("c-k4", "Lettore di codici", own),
        Skill("c-k5", "Carico e scarico", own),
        Skill("c-k6", "Etichettatura", own),
        Skill("c-k7", "Uso del transpallet", own),
        Skill("c-k8", "Controllo delle consegne", own),
    ]

    private static let open: [Skill] = [
        Skill("o-k1", "Cucire a macchina", esco),
        Skill("o-k2", "Leggere i modelli", onet),
        Skill("o-k3", "Ricamare", esco),
        Skill("o-k4", "Scegliere i tessuti", esco),
        Skill("o-k5", "Stirare i capi finiti", onet),
        Skill("o-k6", "Riparare cuciture e orli", esco),
    ]
}
#endif
