import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach

// MARK: - The forms of the pilot

/// The forms the coach's integration tests run on (#874): the two Italian pilot forms of #507, the bricklayer and the
/// childcare worker, as JSON in `CoachForms/`, and the French bell polisher of the filler's tests, in code.
///
/// The JSON copies are the pilot's forms with the two changes this build's reader needs until the form schema takes
/// them: a requirement on the only employer type a person had (`only:`) reads as one on a type they had (`had:`), and
/// the role names of the form are left out. The lines, their wordings and their slots are the pilot's.
enum CoachForms {
    /// A form of `CoachForms/`, by its file's name without `.json`.
    static func pilot(_ name: String) throws -> TradeForm {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "CoachForms"))
        let data = try Data(contentsOf: url)
        return TradeForm(cv: try TradeCV.decoded(from: data), hash: try #require(FormHash(SHA256.hex(data))))
    }

    static func bricklayer() throws -> TradeForm { try pilot("bricklayer.it-IT") }
    static func childcare() throws -> TradeForm { try pilot("childcare-worker.it-IT") }

    static func french() throws -> TradeForm {
        TradeForm(cv: polisher, hash: try #require(FormHash(String(repeating: "f", count: 64))))
    }

    private static func line(_ id: String, _ forms: [Forms], core: Bool = false) -> Line {
        Line(id: id, forms: forms, requires: [], core: core, origin: .written, source: "fixture:\(id)")
    }

    /// The bell polisher in French: a summary of the junior band with an `{annees}` slot no question answers, which
    /// stays a gap, gendered and neutral duties, and skills.
    static let polisher = TradeCV(
        trade: "polisseur-de-cloches", market: .france, language: "fr",
        names: TradeNames(shown: "Polisseur/polisseuse de cloches",
                          gendered: GenderedName(masculine: "Polisseur de cloches", feminine: "Polisseuse de cloches"),
                          aliases: []),
        vocabulary: Vocabulary(slots: ["annees", "employer"], flags: [], roles: [], employerTypes: [], acronyms: []),
        summary: [
            SummaryBand(band: .junior, sentences: [
                line("s-j1", [.neutral("Polit des cloches depuis {annees} ans."),
                              .neutral("Travaille sur des cloches depuis {annees} ans.")]),
                line("s-j2", [.neutral("Formé·e chez {employer}.")]),
            ]),
            SummaryBand(band: .experienced, sentences: []),
            SummaryBand(band: .senior, sentences: []),
        ],
        roles: [
            line("rg-attentif", [
                .gendered(masculine: "Polisseur soigneux des patines anciennes",
                          feminine: "Polisseuse soigneuse des patines anciennes"),
                .gendered(masculine: "Polisseur respectueux des patines",
                          feminine: "Polisseuse respectueuse des patines"),
            ], core: true),
            line("rg-soin", [.neutral("Respect des patines du bronze"), .neutral("Soin des patines d'origine")]),
        ],
        skills: [line("k1", [.neutral("Pâtes abrasives")], core: true), line("k2", [.neutral("Alliages de cloches")])],
        norms: [], provenance: Provenance(promptVersion: "fixture-1", date: "2026-12-20", inputsHash: "0"))
}

// MARK: - People who finished the coach

/// A person's answers to the coach, and the session they finish.
struct CoachedPerson: CustomTestStringConvertible {
    let name: String
    let market: Market
    let form: TradeForm?
    let answers: [QuestionID: Answer]
    let seed: CVID

    var testDescription: String { name }

    static let thisYear = 2026

    /// The result of the session that answers each question asked with the person's answer, and skips the others.
    func result() throws -> CoachResult {
        var session = CoachSession(script: form.map { Script(form: $0.cv) } ?? Script.withoutForm(searchedFor: ""))
        for _ in 0..<200 {
            switch session.state {
            case .asking(let question, _, _):
                if let answer = answers[question.id] {
                    try session.handle(.answer(answer), thisYear: Self.thisYear)
                } else {
                    try session.handle(.skip, thisYear: Self.thisYear)
                }
            case .finished(let result):
                try session.handle(.finish, thisYear: Self.thisYear)
                return result
            case .editing:
                Issue.record("the walk edits nothing")
                throw CancellationError()
            }
        }
        Issue.record("the walk did not end in 200 questions")
        throw CancellationError()
    }

    static func seed(_ digit: Int) -> CVID {
        CVID(UUID(uuidString: "C0AC4000-0000-4000-8000-00000000087\(digit)") ?? UUID())
    }

    /// A senior bricklayer with an earlier job, a study, two languages (one with no level) and two qualities.
    static func bricklayer() throws -> CoachedPerson {
        CoachedPerson(name: "bricklayer", market: .italy, form: try CoachForms.bricklayer(), answers: [
            .name: .text("Giuseppe Esposito"),
            .roleForm: .choice(.roleName(.masculine)),
            .years: .text("21"),
            .employer: .text("Edil Vesuvio Srl"),
            .jobCity: .text("Pozzuoli"),
            .startYear: .text("2012"),
            .stillThere: .yes,
            .employerType: .choice(.employerType("renovation")),
            .role("team-lead"): .yes,
            .flag("work-at-height"): .yes,
            .earlierJobs: .yes,
            .earlierJob(1, .role): .text("Manovale"),
            .earlierJob(1, .company): .text("Costruzioni Russo"),
            .earlierJob(1, .city): .text("Napoli"),
            .earlierJob(1, .from): .text("2004"),
            .earlierJob(1, .to): .text("2011"),
            .anotherJob(1): .no,
            .degree: .text("Licenza media"),
            .school: .text("Scuola media Pirandello"),
            .studyYear: .text("2003"),
            .languages: .picks([.option(.language("it"), label: "Italiano"), .ownWords("Napoletano")]),
            .languageLevel(.code("it")): .choice(.level(.native)),
            .qualities: .picks([.option(.quality("precision"), label: "Precisione"), .ownWords("Puntualità")]),
            .goals: .text("Capocantiere in un'impresa di restauro"),
            .phone: .text("+39 333 1234567"),
            .email: .text("giuseppe.esposito@example.com"),
            .homeCity: .text("Pozzuoli"),
        ], seed: seed(1))
    }

    /// A childcare worker in her first year, who skipped the employer, the goal and the phone, and typed an email the
    /// CV's field refuses.
    static func childcare() throws -> CoachedPerson {
        CoachedPerson(name: "childcare worker", market: .italy, form: try CoachForms.childcare(), answers: [
            .name: .text("Chiara Bianchi"),
            .roleForm: .choice(.roleName(.feminine)),
            .years: .text("1"),
            .jobCity: .text("Bologna"),
            .startYear: .text("2025"),
            .stillThere: .yes,
            .employerType: .choice(.employerType("nursery")),
            .earlierJobs: .no,
            .degree: .text("Laurea in Scienze dell'educazione"),
            .school: .text("Università di Bologna"),
            .studyYear: .text("2024"),
            .languages: .picks([.option(.language("it"), label: "Italiano"),
                                .option(.language("en"), label: "Inglese")]),
            .languageLevel(.code("it")): .choice(.level(.native)),
            .languageLevel(.code("en")): .choice(.level(.b1)),
            .qualities: .picks([.ownWords("Pazienza")]),
            .email: .text("chiara.bianchi@"),
            .homeCity: .text("Bologna"),
        ], seed: seed(2))
    }

    /// A French bell polisher in her second year, whose summary waits for an answer no question asks.
    static func french() throws -> CoachedPerson {
        CoachedPerson(name: "French bell polisher", market: .france, form: try CoachForms.french(), answers: [
            .name: .text("Camille Durand"),
            .roleForm: .choice(.roleName(.feminine)),
            .years: .text("2"),
            .employer: .text("Fonderie Paccard"),
            .jobCity: .text("Annecy"),
            .startYear: .text("2024"),
            .stillThere: .no,
            .endYear: .text("2025"),
            .earlierJobs: .no,
            .languages: .picks([.option(.language("fr"), label: "Français")]),
            .languageLevel(.code("fr")): .choice(.level(.native)),
            .qualities: .picks([.option(.quality("teamwork"), label: "Esprit d'équipe")]),
            .goals: .text("Restauratrice de cloches anciennes"),
            .phone: .text("06 12 34 56 78"),
            .email: .text("camille.durand@example.fr"),
        ], seed: seed(3))
    }

    /// A gardener of a trade the app has no form of, who skipped the start year but is still there.
    static func noTrade() -> CoachedPerson {
        CoachedPerson(name: "no trade", market: .italy, form: nil, answers: [
            .name: .text("Marta Galli"),
            .roleForm: .text("Giardiniera"),
            .years: .text("7"),
            .employer: .text("Vivai Galli"),
            .jobCity: .text("Pistoia"),
            .stillThere: .yes,
            .earlierJobs: .no,
            .degree: .text("Diploma di perito agrario"),
            .languages: .picks([.option(.language("it"), label: "Italiano")]),
            .languageLevel(.code("it")): .choice(.level(.native)),
            .qualities: .picks([.option(.quality("autonomy"), label: "Autonomia")]),
            .goals: .text("Manutenzione del verde pubblico"),
            .email: .text("marta.galli@example.com"),
        ], seed: seed(4))
    }

    static func everyone() throws -> [CoachedPerson] {
        [try bricklayer(), try childcare(), try french(), noTrade()]
    }
}
