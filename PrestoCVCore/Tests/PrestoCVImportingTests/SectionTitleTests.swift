import Foundation
import Testing
@testable import PrestoCVImporting

/// Less common titles of a section (#665), and the lines of a CV that are no title. Every CV and line here is invented.
enum SectionTitles {

    /// A title the lists have, the kind of section it names and the language whose list has it.
    static let added: [(CVLanguage, String, SectionKind)] = [
        (.en, "Where I've Worked", .experience), (.en, "What I Bring", .skills),
        (.de, "Was ich mitbringe", .skills),
        (.es, "Dónde he trabajado", .experience),
        (.fr, "Mes atouts", .skills),
        (.it, "Dove ho lavorato", .experience),
        (.pt, "Onde trabalhei", .experience),
    ]

    /// Lines that are no title: a job title, a company, a name, a place, a skill, a degree, a label inside a job.
    static let notTitles = [
        "PROJECT MANAGER", "SENIOR CLOUD OPERATIONS MANAGER", "SUMMIT TRAINING SOLUTIONS", "Emily Carter", "SEATTLE, WA",
        "Customer Service", "BACHELOR OF SCIENCE IN BIOLOGY",
        "KFZ-MECHATRONIKER", "PROJEKTLEITER INFRASTRUKTUR", "BILDUNGSWERK NORD GMBH", "Jonas Becker", "HAMBURG, DEUTSCHLAND",
        "Teamarbeit", "BACHELOR OF ARTS IN ERZIEHUNGSWISSENSCHAFTEN",
        "JEFE DE COCINA", "AUXILIAR DE ENFERMERÍA", "FORMACIÓN Y EMPLEO LEVANTE S.L.", "Lucía Martín Gómez", "MÁLAGA, ESPAÑA",
        "Atención al detalle", "GRADO EN DERECHO",
        "CHEF DE RANG", "RESPONSABLE DE CRÈCHE", "COMPÉTENCES PLUS FORMATION SARL", "Camille Roux", "LYON, FRANCE",
        "Gestion d'équipe", "LICENCE EN SCIENCES DE L'ÉDUCATION",
        "ELETTRICISTA INDUSTRIALE SENIOR", "RESPONSABILE DI MAGAZZINO", "FORMAZIONE FUTURA S.R.L.", "Marco Esposito",
        "BOLOGNA, ITALIA", "Lavoro di squadra", "LAUREA IN INFORMATICA",
        "TÉCNICA DE ENFERMAGEM", "SUPERVISOR DE ALIMENTOS E BEBIDAS", "EDUCAÇÃO PARA TODOS LDA.", "Mariana Costa",
        "PORTO, PORTUGAL", "Principais Responsabilidades e Contribuições:", "Trabalho em equipe",
        // An added title inside a longer line of the text stays a line of the text
        "Where I've worked as a nurse", "What I bring to the team", "Mes atouts majeurs", "Dove ho lavorato: ospedale",
    ]

    /// The first job of the invented CVs, by language: its employer.
    static let employer = "Example Ltd"
}

@Suite("Less common titles of a section")
struct SectionTitleTests {

    private func importText(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    private func forms(of heading: String) -> [String] {
        [heading, heading.uppercased(), heading + ":", heading.replacingOccurrences(of: "'", with: "\u{2019}")]
    }

    @Test("Each added title names its kind of section, for its language only, in capitals and with a colon",
          arguments: SectionTitles.added)
    func addedTitles(language: CVLanguage, title: String, kind: SectionKind) {
        for form in forms(of: title) {
            let match = SectionVocabulary.kind(ofHeading: form)
            #expect(match?.kind == kind, "\(language) \(form): \(String(describing: match?.kind))")
            #expect(match?.languages == [language], "\(language) \(form): \(String(describing: match?.languages))")
        }
    }

    @Test("A line that is no title is read as no heading, as it stands and as a line of the text", arguments: SectionTitles.notTitles)
    func notATitle(line: String) throws {
        #expect(SectionVocabulary.kind(ofHeading: line) == nil, "\(line)")
        let result = try importText("""
        Alex Example
        Software Engineer

        \(line)
        First line under it
        """)
        let sections = SectionSegmenter.sections(of: result.document)
        #expect(sections.map(\.kind) == [.header], "\(line): \(sections.map(\.kind))")
    }

    // MARK: A whole CV

    private func experienceHeading(_ language: CVLanguage) throws -> String {
        try #require(SkillsHeadings.experience[language])
    }

    /// A CV whose jobs are under `heading` and whose skills are under the usual heading of the skills.
    private func jobsUnder(_ heading: String, in language: CVLanguage) throws -> String {
        """
        Alex Example
        Software Engineer

        \(heading)
        Software Engineer, \(SectionTitles.employer)
        03/2019 – 05/2024

        \(try #require(SkillsHeadings.skillsHeading[language]))
        Swift, SwiftUI, Combine
        Kotlin; Docker
        """
    }

    /// A CV whose skills are under `heading` and whose jobs are under the usual heading of the experience.
    private func skillsUnder(_ heading: String, in language: CVLanguage) throws -> String {
        """
        Alex Example
        Software Engineer

        \(try experienceHeading(language))
        Software Engineer, \(SectionTitles.employer)
        03/2019 – 05/2024

        \(heading)
        Swift, SwiftUI, Combine
        Kotlin; Docker
        """
    }

    @Test("A CV whose jobs or skills are under an added title imports them into the right section", arguments: SectionTitles.added)
    func wholeCV(language: CVLanguage, title: String, kind: SectionKind) throws {
        let text = kind == .experience ? try jobsUnder(title, in: language) : try skillsUnder(title, in: language)
        let result = try importText(text)
        #expect(result.cv.experience.count == 1, "\(title): \(result.cv.experience.count) jobs")
        #expect(result.cv.experience.first?.employer?.value == SectionTitles.employer, "\(title)")
        #expect(result.cv.skills.map(\.value) == SkillsHeadings.skills, "\(title): \(result.cv.skills.map(\.value))")
        #expect(result.unplaced.isEmpty, "\(title): text not imported: \(result.unplaced.map(\.text))")
    }
}
