import Foundation
import Observation
import PrestoCVDomain
import PrestoCVIntegration
@testable import PrestoCVPresentation
import Testing
@testable import PrestoCVComposition

/// A CV exported to a PDF by the app and imported again keeps every detail in its field (#983), but for the
/// skills and interests that Compact and Minimal set apart by space alone, which are shown as one text, with the real
/// renderer, designs, headings and PDF reader. Every design in every heading language is in `OwnPDFTests` of the
/// import, as layouts recorded from such PDFs: this checks that a PDF printed today still reads as they do.
@MainActor
@Suite("Importing a PDF the app exported")
struct OwnPDFRoundTripTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let design: String
        let language: String
        let title: String
        let jobs: [String]
        let degree: String
        let skills: [String]
        let interests: [String]
        var testDescription: String { "\(design), \(language)" }
    }

    private nonisolated static let cases = [
        Case(design: "modern", language: "it", title: "Elettricista di cantiere",
             jobs: ["Elettricista di cantiere", "Manutentore elettrico"],
             degree: "Diploma di perito elettrotecnico",
             skills: ["Cablaggio", "Ricerca guasti", "Lettura disegni", "Primo soccorso"],
             interests: ["Ciclismo", "Canto corale"]),
        Case(design: "compact", language: "en", title: "Site Electrician",
             jobs: ["Site Electrician", "Maintenance Electrician"],
             degree: "Diploma in Electrical Installation",
             skills: ["Cable laying", "Fault finding", "Reading drawings", "First aid"],
             interests: ["Cycling", "Choir singing"]),
        Case(design: "minimal", language: "de", title: "Elektroniker für Gebäudetechnik",
             jobs: ["Elektroniker für Gebäudetechnik", "Betriebselektriker"],
             degree: "Ausbildung zum Elektroniker",
             skills: ["Verkabelung", "Fehlersuche", "Schaltpläne lesen", "Erste Hilfe"],
             interests: ["Radfahren", "Singen im Chor"]),
        Case(design: "professional", language: "fr", title: "Électricienne de chantier",
             jobs: ["Électricienne de chantier", "Électricienne de maintenance"],
             degree: "Brevet professionnel d'électricien",
             skills: ["Câblage", "Recherche de pannes", "Lecture de plans", "Premiers secours"],
             interests: ["Cyclisme", "Chant choral"]),
        Case(design: CatalogLookOptions.lineDesign, language: "it", title: "Impiegata amministrativa",
             jobs: ["Impiegata amministrativa", "Addetta alla fatturazione"],
             degree: "Diploma di ragioneria",
             skills: ["Prima nota", "Riconciliazioni bancarie", "Scadenzario", "Centralino"],
             interests: ["Coro", "Orto"])
    ]

    private static func cv(
        _ given: Case, name: String = "Harriet Lowell", isLastJobDated: Bool = true
    ) throws -> CV {
        let since = try #require(PartialDate(year: 2019, month: 3)),
            from = try #require(PartialDate(year: 2015, month: 9))
        let until = try #require(PartialDate(year: 2019, month: 2))
        let first = try #require(PartialDate(year: 2009)), last = try #require(PartialDate(year: 2012))
        let studied = Period(start: first, end: .date(last))
        return CV(
            id: CVID(UUID()), title: "Round trip",
            personal: PersonalDetails(
                fullName: name, professionalTitle: given.title, email: EmailAddress("harriet@example.org"),
                phone: PhoneNumber("+44 7700 900123"), location: "12 Mill Lane, Leeds"
            ),
            sections: CVSections(
                experiences: [
                    Experience(role: given.jobs[0], company: "Example Electrics", location: "Leeds",
                               period: Period(start: since, end: .current)),
                    Experience(role: given.jobs[1], company: "Acme Services", location: "Bradford",
                               period: isLastJobDated ? Period(start: from, end: .date(until)) : nil)
                ],
                education: [Education(degree: given.degree, school: "Example College", period: studied)],
                skills: given.skills.map { Skill(name: $0) }, interests: given.interests
            ),
            design: DesignChoice(design: given.design), language: DocumentLanguage(given.language)
        )
    }

    @Test("Every detail comes back in its field, and nothing is left out",
          .timeLimit(.minutes(1)), .printsForReal, arguments: cases)
    func roundTrip(_ given: Case) async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try CompositionTests.ready(await Composition.make(
            CompositionTests.inputs(paths, compileRules: CompositionTests.counting(CompositionTests.CompileCounter()))
        ))
        let cv = try Self.cv(given)
        _ = try await composition.repository.create(cv)
        let pdf = try await Self.exported(by: composition)

        let (read, notImported) = try await Self.imported(pdf, by: composition, in: paths)

        let person = read.personal
        // Modern prints the title in capitals, and its PDF holds no other form of it
        #expect(person.professionalTitle == (given.design == "modern" ? given.title.uppercased() : given.title))
        #expect(person.fullName == cv.personal.fullName)
        #expect(person.email == cv.personal.email)
        #expect(person.phone == cv.personal.phone)
        #expect(person.location == cv.personal.location)
        #expect(read.sections.experiences.map { [$0.role, $0.company, $0.location] }
            == cv.sections.experiences.map { [$0.role, $0.company, $0.location] })
        #expect(read.sections.experiences.map(\.period) == cv.sections.experiences.map(\.period))
        #expect(read.sections.education.map { [$0.degree, $0.school] } == [[given.degree, "Example College"]])
        // Compact and Minimal set the items of a list apart by space alone, no wider than some word spaces
        withKnownIssue("#983: the skills and interests of a line set apart by space alone stay one text") {
            #expect(read.sections.skills.map(\.name) == given.skills)
            #expect(read.sections.interests == given.interests)
            #expect(notImported == "")
        } when: {
            ["compact", "minimal"].contains(given.design)
        }
        let shown = (read.sections.skills.map(\.name) + read.sections.interests + [notImported]).joined(separator: " ")
        #expect((given.skills + given.interests).filter { !shown.contains($0) } == [])
    }

    @Test("A name whose first letters the engine would draw closer comes back whole from Modern's large type (#989)",
          .timeLimit(.minutes(1)), .printsForReal,
          arguments: ["Tommaso Valli", "Teresa Rossi", "Tania Moretti", "Taylor Brooks"])
    func tightPairs(name: String) async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try CompositionTests.ready(await Composition.make(
            CompositionTests.inputs(paths, compileRules: CompositionTests.counting(CompositionTests.CompileCounter()))
        ))
        let modern = try #require(Self.cases.first { $0.design == "modern" })
        _ = try await composition.repository.create(try Self.cv(modern, name: name))

        let (read, notImported) = try await Self.imported(try await Self.exported(by: composition), by: composition, in: paths)

        #expect(read.personal.fullName == name)
        #expect(read.personal.professionalTitle == modern.title.uppercased())
        #expect(notImported == "")
    }

    @Test("A job without dates stays a job of its own (#986)",
          .timeLimit(.minutes(1)), .printsForReal, arguments: cases)
    func undatedJob(_ given: Case) async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try CompositionTests.ready(await Composition.make(
            CompositionTests.inputs(paths, compileRules: CompositionTests.counting(CompositionTests.CompileCounter()))
        ))
        let cv = try Self.cv(given, isLastJobDated: false)
        _ = try await composition.repository.create(cv)

        let (read, _) = try await Self.imported(try await Self.exported(by: composition), by: composition, in: paths)

        #expect(read.sections.experiences.map { [$0.role, $0.company, $0.location] }
            == cv.sections.experiences.map { [$0.role, $0.company, $0.location] })
        #expect(read.sections.experiences.map(\.period) == cv.sections.experiences.map(\.period))
    }

    /// The PDF the export sheet makes of the only CV of the store.
    private static func exported(by composition: Composition) async throws -> Data {
        let list = composition.screens.makeCVList(
            untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New", numbered: { "\($0) (\($1))" }
        )
        await list.load()
        let row = try #require(list.rows.first)
        let editor = composition.screens.makeEditor(start: .stored(row.reference), copyTitle: { $0 }, storeChanged: {})
        await editor.load()
        let english = try #require(ExportLanguage("en"))
        let made = composition.screens.makeExportSheet(
            for: editor, appLanguage: english,
            fileNamePattern: { _ in "CV %@" },
            onLanguageChosen: { _ in }, onLanguageFound: { _ in }, onLookChosen: { _, _ in }
        )
        let sheet = try #require(made)
        sheet.start()
        for await exporting in Observations({ sheet.status == .exporting }) where !exporting { break }
        return try #require(sheet.document?.pdf, "the export ended with \(sheet.status)")
    }

    /// The CV the import screen reads from the PDF as a file the person chose, and the text it shows as not imported.
    private static func imported(
        _ pdf: Data, by composition: Composition, in paths: AppPaths
    ) async throws -> (CV, String) {
        let file = paths.temporary.appendingPathComponent("own.pdf")
        try pdf.write(to: file)
        let screen = composition.screens.makeImport(support: supportStub)
        screen.importFile(at: file)
        for await importing in Observations({ screen.status == .importing }) where !importing { break }
        let result = try #require(screen.result, "the import ended with \(screen.status)")
        guard case .draft(let draft) = result.start else { throw NoDraft() }
        return (draft.cv, result.review.notImported)
    }

    private struct NoDraft: Error {}
}
