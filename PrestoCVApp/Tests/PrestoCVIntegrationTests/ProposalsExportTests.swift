import Testing
import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import PrestoCVIntegration
import CVRendering
import CVRenderingTestSupport
import CVBundledHeadings

// MARK: A CV the coach filled

private let years = LineSlot.counted("years", one: "anno", other: "anni")

/// The lines the person confirmed: written into the job's description and the skills, so they print.
private let confirmedLines = ["Preparazione dei pasti del giorno.", "Gestione delle scorte"]
/// The words of every line that waits or was removed, and the slot's token and nouns: none of them may print. (The fake
/// renderer prints the stylesheet too, so a brace or a bracket is no sign of a placeholder here: `documentIgnoresTheDraft`
/// shows that nothing of the draft reaches the document.)
private let waitingWords = ["Capo partita", "Lavoro in cucina", "Uso del forno a vapore", "Pulizia della cella", "years", "anno", "anni"]

private func proposal(_ id: String, _ place: ProposalPlace, _ pieces: [ProposalPiece], label: ProposalLabel = .typicalOfTheTrade,
                      state: ProposalState = .open) throws -> LineProposal {
    let line = try #require(LineID(id).flatMap { TradeLine(id: $0, source: "model") })
    let form = try #require(FormHash(String(repeating: "0123456789abcdef", count: 4)))
    return try #require(LineProposal(line: line, form: form, place: place, pieces: pieces, label: label, state: state))
}

/// Three open proposals (a duty with an empty gap, a summary sentence with its answer, a skill), a removed duty, and
/// two confirmed lines (a duty and a skill).
private func coachedCV() throws -> CV {
    var cv = CV(id: Fixtures.id, personal: PersonalDetails(fullName: "Ada Rossi", professionalTitle: "Cuoca", summary: "Cucina di stagione."),
                sections: CVSections(experiences: [Experience(role: "Cuoca", company: "Trattoria Rossi", description: "Primi piatti.")],
                                     skills: [Skill(name: "HACCP")]),
                language: DocumentLanguage("it"))
    let job = try #require(cv.sections.experiences.first?.id)
    try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: [
        try proposal("r1", .experience(job), [.text(confirmedLines[0])]),
        try proposal("k3", .skills, [.text(confirmedLines[1])]),
        try proposal("r9", .experience(job), [.text("Capo partita da "), .gap(years), .text(".")]),
        try proposal("sj1", .summary, [.text("Lavoro in cucina da "), .answer(years, "12"), .text(".")], label: .fromAnswers),
        try proposal("k7", .skills, [.text("Uso del forno a vapore")]),
        try proposal("r4", .experience(job), [.text("Pulizia della cella frigorifera.")], state: .removed),
    ]))
    for id in ["r1", "k3"] { try cv.confirm(line: try #require(LineID(id))) }
    return cv
}

private func workflow() throws -> ExportCVWorkflow {
    ExportCVWorkflow(renderer: FakePDFRenderer(), inspector: MinimalPDFInspector(),
                     headings: HeadingsCatalog(source: BundleHeadingTableSource()),
                     style: DocumentStyle(stylesheet: try ContractFixture.stylesheet(), palette: ContractFixture.palette, fonts: .system),
                     policy: .standard)
}

/// Every language the bundled headings have: the export is checked in each.
private let catalogLanguages: [String] = (try? HeadingsCatalog(source: BundleHeadingTableSource()).supportedLanguages()) ?? []

@Suite("ADR 0036 · the export prints only the lines the person confirmed")
struct ProposalsExportTests {
    @Test("the catalog has languages to export in, so the check below runs in each")
    func catalogHasLanguages() {
        #expect(catalogLanguages.count >= 6, "\(catalogLanguages)")
    }

    @Test("a CV with open, removed and confirmed lines prints each confirmed line once and nothing of the others, no gap's placeholder",
          arguments: catalogLanguages)
    func onlyConfirmedLinesPrint(tag: String) async throws {
        let cv = try coachedCV()
        #expect(cv.openProposals == ProposalCounts(open: 3, waitingForAnswer: 1, confirmed: 2, removed: 1))
        let language = try #require(DocumentLanguage(tag))
        let outcome = try await workflow().export(cv, language: language)
        let pdf = try #require(MinimalPDFInspector().text(of: outcome.pdf))
        for line in confirmedLines {
            #expect(pdf.components(separatedBy: line).count == 2, "\(line) is not in the PDF exactly once")
        }
        for words in waitingWords {
            #expect(!pdf.contains(words), "\(words) is in the PDF")
        }
    }

    @Test("the document does not depend on the draft: the CV maps to the document of its content alone, in every language",
          arguments: catalogLanguages)
    func documentIgnoresTheDraft(tag: String) throws {
        let cv = try coachedCV()
        let content = CV(id: cv.id, title: cv.title, personal: cv.personal, sections: cv.sections, design: cv.design, language: cv.language)
        let language = try #require(DocumentLanguage(tag))
        #expect(content.draft == nil)
        #expect(CVToDocumentMapper().map(cv, language: language) == CVToDocumentMapper().map(content, language: language))
    }
}
