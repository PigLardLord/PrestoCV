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
        /// Lines written for the bank, one of them with a gap
        case curated
        /// Lines of the public databases only, some translated by a machine
        case open
        /// Both: the open ones come under the curated ones
        case both
        /// A trade whose qualification is asked before any line is offered
        case asks
        /// The same, with no close trade for a no
        case alone
    }

    static let qualification = "oss-qualification"

    let bank: Bank
    /// The answers given on each CV's page, while the app is open: nothing is written.
    private let kept = Mutex<[CVID: [String: Bool]]>([:])

    init(bank: Bank) { self.bank = bank }

    @concurrent func offer(
        for cv: CVID, in language: DocumentLanguage?, job: EntryID?, qualifications: [String: Bool?]
    ) async -> ReadyLinesOffer {
        switch bank {
        case .curated: Self.lines(Self.curated, trade: "Magazziniera", job: job)
        case .open: Self.lines(Self.open, trade: "Sarta", job: job)
        case .both: Self.lines(Self.curated + Self.open, trade: "Magazziniera", job: job)
        case .asks, .alone:
            switch qualifications[Self.qualification] ?? kept.withLock({ $0[cv]?[Self.qualification] }) {
            case nil: .asks(qualification: Self.qualification, trade: "Operatrice socio-sanitaria")
            case let holds?:
                Self.lines(holds || bank == .asks ? Self.curated : [],
                           trade: holds ? "Operatrice socio-sanitaria" : "Assistente familiare",
                           holds: holds, job: job)
            }
        }
    }

    @concurrent func keep(_ answer: ChangedAnswer, for cv: CVID) async throws(CoachRecordFailure) {
        kept.withLock { $0[cv, default: [:]][answer.qualification] = answer.holds }
    }

    private struct Line {
        enum Section { case profile, duty, skill }

        let id: String
        let section: Section
        let pieces: [ProposalPiece]
        let source: ReadyLineSource

        init(_ id: String, _ section: Section, _ words: String, _ source: ReadyLineSource) {
            self.init(id, section, [.text(words)], source)
        }

        init(_ id: String, _ section: Section, _ pieces: [ProposalPiece], _ source: ReadyLineSource) {
            self.id = id
            self.section = section
            self.pieces = pieces
            self.source = source
        }

        func proposal(job: EntryID?) -> LineProposal? {
            let place: ProposalPlace? = switch section {
            case .profile: .summary
            case .duty: job.map(ProposalPlace.experience)
            case .skill: .skills
            }
            guard let place, let id = LineID(id), let line = TradeLine(id: id, source: "invented"),
                  let hash = FormHash(String(repeating: "0", count: 64)) else { return nil }
            return LineProposal(line: line, form: hash, place: place, pieces: pieces, label: .typicalOfTheTrade)
        }
    }

    private static func lines(
        _ lines: [Line], trade: String, holds: Bool? = nil, job: EntryID?
    ) -> ReadyLinesOffer {
        let offered = lines.compactMap { line in line.proposal(job: job).map { (proposal: $0, source: line.source) } }
        return .lines(OfferedLines(
            trade: trade, isCloseTrade: holds == false && !lines.isEmpty, isInAnotherLanguage: false,
            answered: holds.map {
                [QualificationAnswer(qualification: qualification, holds: $0, isRequired: true, name: "Attestato OSS")]
            } ?? [],
            unanswered: [], lines: offered.map(\.proposal),
            sources: Dictionary(
                offered.map { ($0.proposal.line.id, $0.source) }, uniquingKeysWith: { first, _ in first }),
            dutiesWithoutAJob: job == nil ? lines.count { $0.section == .duty } : 0, reserved: [:]))
    }

    private static let own = ReadyLineSource(origin: .prestoCV, isCurated: true, isMachineTranslated: false)
    private static let esco = ReadyLineSource(origin: .esco, isCurated: false, isMachineTranslated: false)
    private static let onet = ReadyLineSource(origin: .onet, isCurated: false, isMachineTranslated: true)

    private static let curated: [Line] = [
        Line("c-p1", .profile, "Lavoro in magazzino con ordine e attenzione alla merce.", own),
        Line("c-p2", .profile,
             [.gap(.counted("years", one: "anno", other: "anni")), .text(" di esperienza nei magazzini.")], own),
        Line("c-p3", .profile, "Abituata ai turni e ai ritmi delle spedizioni.", own),
        Line("c-p4", .profile, "Uso ogni giorno terminali e lettori di codici.", own),
        Line("c-p5", .profile, "Lavoro bene in squadra e rispetto le consegne.", own),
        Line("c-d1", .duty, "Ricevo la merce e controllo i documenti di trasporto.", own),
        Line("c-d2", .duty, "Preparo gli ordini con il lettore di codici a barre.", own),
        Line("c-d3", .duty, "Sistemo la merce sugli scaffali.", own),
        Line("c-d4", .duty, "Imballo i colli e preparo i bancali.", own),
        Line("c-d5", .duty, "Carico e scarico i camion.", own),
        Line("c-d6", .duty, "Tengo aggiornate le giacenze.", own),
        Line("c-d7", .duty, "Faccio l’inventario a fine mese.", own),
        Line("c-d8", .duty, "Segnalo la merce rovinata.", own),
        Line("c-k1", .skill, "Preparazione degli ordini", own),
        Line("c-k2", .skill, "Imballaggio", own),
        Line("c-k3", .skill, "Inventario", own),
        Line("c-k4", .skill, "Lettore di codici", own),
        Line("c-k5", .skill, "Carico e scarico", own),
        Line("c-k6", .skill, "Etichettatura", own),
        Line("c-k7", .skill, "Uso del transpallet", own),
        Line("c-k8", .skill, "Controllo delle consegne", own),
    ]

    private static let open: [Line] = [
        Line("o-p1", .profile, "Confeziona e ripara capi di abbigliamento.", esco),
        Line("o-d1", .duty, "Tagliare i tessuti secondo il modello.", esco),
        Line("o-d2", .duty, "Cucire parti di indumenti a macchina o a mano.", onet),
        Line("o-d3", .duty, "Prendere le misure ai clienti.", esco),
        Line("o-d4", .duty, "Stirare i capi finiti.", onet),
        Line("o-d5", .duty, "Riparare cuciture e orli.", onet),
        Line("o-d6", .duty, "Controllare la qualità dei tessuti.", esco),
        Line("o-k1", .skill, "Cucire a macchina", esco),
        Line("o-k2", .skill, "Leggere i modelli", esco),
        Line("o-k3", .skill, "Ricamare", esco),
        Line("o-k4", .skill, "Scegliere i tessuti", esco),
    ]
}
#endif
