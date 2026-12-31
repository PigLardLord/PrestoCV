import Foundation
import Testing
@testable import PrestoCVImporting

/// A CV whose title over its jobs is missing (a scan whose recognizer read no word of it, or a title the vocabulary does not
/// know and the text does not mark) gives its jobs right after the summary. They are not folded into the summary: where an
/// entry's shape begins after the summary's own sentences, the jobs open there, each one to be checked (#688). A summary
/// that only mentions a job keeps every line.
@Suite("Jobs under the summary when their title is missing (#688)")
struct JobsUnderTheSummaryTests {

    private func importText(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    // MARK: The corpus without the title of its jobs

    /// A fixture of the corpus and the title of its jobs: a line of a text, or the words of a PDF's title.
    struct Untitled: Sendable, CustomTestStringConvertible {
        let id: String
        let title: [String]
        var testDescription: String { id }
    }

    static let texts: [Untitled] = [
        Untitled(id: "it-marco/word", title: ["ESPERIENZE LAVORATIVE"]),
        Untitled(id: "it-marco/chat", title: ["## Esperienza professionale"]),
        Untitled(id: "it-marco/latex", title: ["Esperienza"]),
        Untitled(id: "en-james/word", title: ["EMPLOYMENT HISTORY"]),
        Untitled(id: "en-james/chat", title: ["## Work Experience"]),
        Untitled(id: "en-james/latex", title: ["Experience"]),
        Untitled(id: "de-jonas/word", title: ["BERUFLICHER WERDEGANG"]),
        Untitled(id: "de-jonas/chat", title: ["## Berufserfahrung"]),
        Untitled(id: "de-jonas/latex", title: ["Berufspraxis"]),
        Untitled(id: "de-lena/word", title: ["BERUFLICHER WERDEGANG"]),
        Untitled(id: "en-emily/word", title: ["EMPLOYMENT HISTORY"]),
        Untitled(id: "es-javier/word", title: ["EXPERIENCIA PROFESIONAL"]),
        Untitled(id: "es-lucia/word", title: ["EXPERIENCIA PROFESIONAL"]),
        Untitled(id: "fr-camille/word", title: ["PARCOURS PROFESSIONNEL"]),
        Untitled(id: "fr-thomas/word", title: ["PARCOURS PROFESSIONNEL"]),
        Untitled(id: "it-giulia/word", title: ["ESPERIENZE LAVORATIVE"]),
        Untitled(id: "pt-joao/word", title: ["PERCURSO PROFISSIONAL"]),
        Untitled(id: "pt-mariana/word", title: ["PERCURSO PROFISSIONAL"]),
    ]

    static let layouts: [Untitled] = [
        Untitled(id: "it-marco/railpdf", title: ["Esperienza"]),
        Untitled(id: "it-marco/wordpdf", title: ["Esperienze", "lavorative"]),
        Untitled(id: "en-james/railpdf", title: ["Experience"]),
        Untitled(id: "en-james/wordpdf", title: ["Employment", "History"]),
        Untitled(id: "de-jonas/railpdf", title: ["Berufspraxis"]),
        Untitled(id: "de-jonas/wordpdf", title: ["Beruflicher", "Werdegang"]),
    ]

    private static func entry(_ id: String) throws -> Corpus.Entry {
        try #require(try Corpus.entries().first { $0.id == id })
    }

    /// Every value the fixture states is read, and each job is marked for checking, as no title marks it.
    private func expectTheJobsOpen(_ result: ImportResult, as entry: Corpus.Entry) throws {
        let score = ContractTableTests.score(result, against: try Corpus.expected(of: entry))
        #expect(score.missed.isEmpty && score.wrong.isEmpty && score.extra.isEmpty,
                "\(entry.id): missed \(score.missed); wrong \(score.wrong); extra \(score.extra)")
        #expect(!result.cv.experience.isEmpty, "\(entry.id): no job")
        #expect(result.cv.experience.allSatisfy { $0.check == .experienceWithoutHeading && $0.heading == nil },
                "\(entry.id): \(result.cv.experience.map { ($0.role?.value, $0.check, $0.heading) })")
        #expect(result.ungrounded.isEmpty, "\(entry.id): \(result.ungrounded)")
        #expect(Coverage.lost(result).isEmpty, "\(entry.id): \(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("A pasted CV without the title of its jobs reads every value, the jobs marked for checking", arguments: texts)
    func pastedWithoutTheTitle(_ untitled: Untitled) throws {
        let entry = try Self.entry(untitled.id)
        let lines = try Corpus.text(of: entry).components(separatedBy: "\n")
        let kept = lines.filter { !untitled.title.contains($0.trimmingCharacters(in: .whitespaces)) }
        #expect(lines.count - kept.count == 1, "\(untitled.id): the title is one line")
        try expectTheJobsOpen(try importText(kept.joined(separator: "\n")), as: entry)
    }

    @Test("A PDF without the title of its jobs reads every value, the jobs marked for checking", arguments: layouts)
    func drawnWithoutTheTitle(_ untitled: Untitled) async throws {
        let entry = try Self.entry(untitled.id)
        let pages = try Corpus.pages(of: entry)
        let kept = pages.map { page in
            ExtractedPage(width: page.width, height: page.height, words: page.words.filter { !($0.isBold && untitled.title.contains($0.text)) })
        }
        #expect(pages.flatMap(\.words).count - kept.flatMap(\.words).count == untitled.title.count, "\(untitled.id): the title's words")
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages(kept)), limits: .standard).importPDF(Data([1]))
        try expectTheJobsOpen(result, as: entry)
    }

    // MARK: The rule, case by case

    /// A short CV: the name and a contact, then the lines given, each heading followed by its lines.
    private static func cv(_ lines: [String]) -> String {
        (["Anna Weber", "anna.weber@example.com", ""] + lines).joined(separator: "\n")
    }

    private static let sentence = "Calm and organised nurse with ten years on hospital wards."

    /// The summary as read, and the jobs as role, employer and check.
    private func read(_ lines: [String]) throws -> (summary: String?, jobs: [String]) {
        let result = try importText(Self.cv(lines))
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
        let jobs = result.cv.experience.map { job in
            [job.role?.value ?? "-", job.employer?.value ?? "-", job.check?.rawValue ?? "unchecked"].joined(separator: " / ")
        }
        return (result.cv.person.summary?.value, jobs)
    }

    /// A summary that names a job in a sentence, in three languages, and the job after it whose heading is missing.
    struct SentenceAndJob: Sendable, CustomTestStringConvertible {
        let language: String
        let lines: [String]
        let job: String
        var testDescription: String { language }
    }

    static let sentencesAndJobs: [SentenceAndJob] = [
        SentenceAndJob(language: "en", lines: [
            "PROFILE", "Since 2019 I have led a team of nurses at St Mary's Hospital in Leeds, after six years on surgical wards.",
            "Ward Manager", "St Mary's Hospital, Leeds", "2019 – present", "• Lead a team of 14 nurses",
        ], job: "Ward Manager / St Mary's Hospital / experienceWithoutHeading"),
        SentenceAndJob(language: "it", lines: [
            "PROFILO", "Dal 2019 coordino un gruppo di infermieri presso l'Ospedale Esempio di Bologna, dopo sei anni in chirurgia.",
            "Coordinatrice infermieristica", "Ospedale Esempio, Bologna", "2019 – oggi", "• Coordinamento di 14 infermieri",
        ], job: "Coordinatrice infermieristica / Ospedale Esempio / experienceWithoutHeading"),
        SentenceAndJob(language: "de", lines: [
            "KURZPROFIL", "Seit 2019 leite ich ein Team von Pflegekräften im Klinikum Beispiel in Hamburg, davor sechs Jahre in der Chirurgie.",
            "Stationsleitung", "Klinikum Beispiel, Hamburg", "2019 – heute", "• Leitung von 14 Pflegekräften",
        ], job: "Stationsleitung / Klinikum Beispiel / experienceWithoutHeading"),
    ]

    @Test("A sentence of the summary that names a job and its year stays the summary; the job after it opens, to be checked",
          arguments: sentencesAndJobs)
    func aSentenceStaysTheSummary(_ example: SentenceAndJob) throws {
        let found = try read(example.lines)
        #expect(found.summary == example.lines[1])
        #expect(found.jobs == [example.job])
    }

    @Test("A CV that has its own section of jobs keeps its summary as written, dated lines and all")
    func aCVWithItsJobsKeepsItsSummary() throws {
        let found = try read([
            "PROFILE", Self.sentence, "Ward Manager", "St Mary's Hospital, Leeds", "2019 – present",
            "", "EXPERIENCE", "Staff Nurse", "Leeds General Infirmary, Leeds", "2012 – 2019",
        ])
        #expect(found.summary == [Self.sentence, "Ward Manager", "St Mary's Hospital, Leeds", "2019 – present"].joined(separator: "\n"))
        #expect(found.jobs.count == 1 && found.jobs.allSatisfy { $0.hasPrefix("Staff Nurse / Leeds General Infirmary /") }, "\(found.jobs)")
        #expect(!found.jobs.contains { $0.hasSuffix("experienceWithoutHeading") }, "\(found.jobs)")
    }

    @Test("A heading of jobs over nothing holds no job: the job after the summary opens, to be checked")
    func aHeadingOverNothingHoldsNoJob() throws {
        let result = try importText(Self.cv([
            "PROFILE", Self.sentence, "Ward Manager", "St Mary's Hospital, Leeds", "2019 – present",
            "", "EXPERIENCE", "", "EDUCATION", "2009 – 2012: BSc Nursing, University of Leeds",
        ]))
        let jobs = result.cv.experience.map { [$0.role?.value, $0.employer?.value, $0.check?.rawValue] }
        #expect(result.cv.person.summary?.value == Self.sentence)
        #expect(jobs == [["Ward Manager", "St Mary's Hospital", "experienceWithoutHeading"]])
        #expect(result.unplaced.map(\.text) == ["EXPERIENCE"], "the heading's word shows as text not imported (#689)")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("A single date is no job's: an award with its hospital and its year stays in the summary")
    func aSingleDateStaysInTheSummary() throws {
        let award = "Nurse of the Year, St Mary's Hospital, 2021"
        let found = try read(["PROFILE", Self.sentence, award])
        #expect(found.summary == Self.sentence + "\n" + award)
        #expect(found.jobs.isEmpty)
    }

    @Test("Bullets with ranges and an employer are the summary's highlights, not jobs")
    func bulletsStayInTheSummary() throws {
        let bullets = ["• 2019 – 2020 · St Mary's Hospital · led the move to electronic records",
                       "• 2021 – 2022 · Example Care Ltd · trained new nurses"]
        let found = try read(["PROFILE", Self.sentence] + bullets)
        #expect(found.summary == ([Self.sentence] + bullets.map { String($0.dropFirst(2)) }).joined(separator: "\n"))
        #expect(found.jobs.isEmpty)
    }

    @Test("A summary with no line of its own before the job keeps its lines: nothing is left of it to tell it from the job")
    func aSummaryWithoutASentenceKeepsItsLines() throws {
        let lines = ["Ward Manager", "St Mary's Hospital, Leeds", "2019 – present"]
        let found = try read(["PROFILE"] + lines)
        #expect(found.summary == lines.joined(separator: "\n"))
        #expect(found.jobs.isEmpty)
    }

    @Test("Dates with no role or employer beside them stay in the summary: a driving licence, a voluntary role, a journey, a sentence with a connector",
          arguments: [
            "Führerschein Klasse B seit 2008",
            "Volontaria presso la Croce Rossa Italiana dal 2015",
            "Travelling, South America, 2019 – 2021",
            "Since 2019 ward manager at St Mary's Hospital",
          ])
    func datesWithNoJobBesideThemStay(_ line: String) throws {
        let found = try read(["PROFILE", Self.sentence, line, "", "EDUCATION", "2009 – 2012: BSc Nursing, University of Leeds"])
        #expect(found.summary == Self.sentence + "\n" + line)
        #expect(found.jobs.isEmpty)
    }

    @Test("Dates beside a line that names no role or employer stay in the summary, whatever employer a bullet under them names")
    func datesBesideNoJobStay() throws {
        let found = try read(["PROFILE", Self.sentence, "2019 – 2021", "Travelling in South America", "• Helped in hostels of Example Tours Ltd"])
        #expect(found.summary == [Self.sentence, "2019 – 2021", "Travelling in South America", "Helped in hostels of Example Tours Ltd"]
            .joined(separator: "\n"))
        #expect(found.jobs.isEmpty)
    }

    @Test("A summary of bullets keeps them; the job after them opens, to be checked")
    func aSummaryOfBulletsKeepsThem() throws {
        let found = try read(["PROFILE", "• Ten years on surgical wards", "• Calm under pressure",
                              "Ward Manager", "St Mary's Hospital, Leeds", "2019 – present"])
        #expect(found.summary == "Ten years on surgical wards\nCalm under pressure")
        #expect(found.jobs == ["Ward Manager / St Mary's Hospital / experienceWithoutHeading"])
    }

    @Test("A dated line beside its employer opens a job to check, the dates first or after the role")
    func aDatedRoleBesideItsEmployerOpensAJob() throws {
        let found = try read(["KURZPROFIL", "Examinierter Pflegefachmann mit zehn Jahren Erfahrung.", "Seit 2019 Stationsleitung",
                              "Klinikum Beispiel, Hamburg", "", "AUSBILDUNG", "2009 – 2012: Ausbildung zum Pflegefachmann, Berufsschule Hamburg"])
        #expect(found.summary == "Examinierter Pflegefachmann mit zehn Jahren Erfahrung.")
        #expect(found.jobs == ["Stationsleitung / Klinikum Beispiel / experienceWithoutHeading"])
    }

    @Test("A role with its dates opens a job to check, also with no employer beside it")
    func aRoleAloneOpensAJob() throws {
        let found = try read(["PROFILE", Self.sentence, "Staff Nurse", "2019 – present", "• Night shifts on a surgical ward"])
        #expect(found.summary == Self.sentence)
        #expect(found.jobs == ["Staff Nurse / - / experienceWithoutHeading"])
    }

    @Test("Lines that each hold a job, its parts parted by commas, open one job each, to check")
    func oneLineJobsOpen() throws {
        let found = try read(["PROFILE", "Experienced chef with twelve years in hotel kitchens and a love of seasonal food.",
                              "Head Chef, The Example Hotel, 2018 – present", "Sous Chef, Acme Restaurant Ltd, 2012 – 2018"])
        #expect(found.summary == "Experienced chef with twelve years in hotel kitchens and a love of seasonal food.")
        #expect(found.jobs.count == 2)
        #expect(found.jobs.allSatisfy { $0.hasSuffix("experienceWithoutHeading") }, "\(found.jobs)")
    }

    @Test("Studies are no jobs: a degree or a placement, with its school and the hospital of the placement, stays in the summary",
          arguments: ["BSc Nursing", "Nursing placement"])
    func studiesStayInTheSummary(_ study: String) throws {
        let lines = ["2019 – 2022", study, "University of Leeds and St Mary's Hospital"]
        let found = try read(["PROFILE", "Nursing student looking for a first post on a surgical ward."] + lines)
        #expect(found.summary == (["Nursing student looking for a first post on a surgical ward."] + lines).joined(separator: "\n"))
        #expect(found.jobs.isEmpty)
    }

    // MARK: The lines of the entries beside

    private static let wardManager = ["Ward Manager", "St Mary's Hospital, Leeds"]
    private static let degree = ["University of Leeds", "BSc Nursing"]
    private static let wardManagerAsAJob = "Ward Manager / St Mary's Hospital / experienceWithoutHeading"
    /// A study among the jobs, its heading missing too, is read as one more job to check, its school as the role.
    private static let degreeAsAJob = "University of Leeds / BSc Nursing / experienceWithoutHeading"

    /// Where each entry states its dates: on the line after its own lines, or on the line before them.
    struct DateOrder: Sendable, CustomTestStringConvertible {
        let datesFirst: Bool
        var testDescription: String { datesFirst ? "dates first" : "dates after" }

        func lines(_ entries: [(lines: [String], dates: String)]) -> [String] {
            entries.flatMap { datesFirst ? [$0.dates] + $0.lines : $0.lines + [$0.dates] }
        }
    }

    static let dateOrders = [DateOrder(datesFirst: false), DateOrder(datesFirst: true)]

    @Test("A study after the job, its heading missing too, does not keep the job in the summary: it opens, to check",
          arguments: dateOrders)
    func aStudyAfterTheJobDoesNotKeepIt(_ order: DateOrder) throws {
        let entries = order.lines([(Self.wardManager, "2019 – present"), (Self.degree, "2009 – 2012")])
        let found = try read(["PROFILE", Self.sentence] + entries)
        #expect(found.summary == Self.sentence)
        #expect(found.jobs == [Self.wardManagerAsAJob, Self.degreeAsAJob])
    }

    @Test("A study alone after the summary stays in it, its dates after its lines or first", arguments: dateOrders)
    func aStudyAloneStays(_ order: DateOrder) throws {
        let lines = order.lines([(Self.degree, "2009 – 2012")])
        let found = try read(["PROFILE", Self.sentence] + lines)
        #expect(found.summary == ([Self.sentence] + lines).joined(separator: "\n"))
        #expect(found.jobs.isEmpty)
    }

    @Test("A degree on the dated line is a study, the hospital of its placements beside it: it stays in the summary",
          arguments: dateOrders)
    func aDatedDegreeStays(_ order: DateOrder) throws {
        let lines = order.lines([(["St Mary's Hospital, Leeds"], "BSc Nursing, 2009 – 2012")])
        let found = try read(["PROFILE", Self.sentence] + lines)
        #expect(found.summary == ([Self.sentence] + lines).joined(separator: "\n"))
        #expect(found.jobs.isEmpty)
    }

    @Test("A course whose title and provider stand on either side of its dates opens as an entry to check",
          arguments: [
            ["First Aid Course", "2019 – 2020", "Example Hospital"],
            ["Example Hospital", "2019 – 2020", "First Aid Course"],
          ])
    func aCourseAcrossItsDatesOpensAnEntryToCheck(_ course: [String]) throws {
        let result = try importText(Self.cv(["PROFILE", Self.sentence] + course))
        #expect(result.cv.person.summary?.value == Self.sentence)
        #expect(result.cv.experience.count == 1, "\(result.cv.experience.map { [$0.role?.value, $0.employer?.value] })")
        #expect(result.cv.experience.allSatisfy { $0.check == .experienceWithoutHeading && $0.heading == nil })
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
        #expect(Coverage.overlaps(result.unplaced).isEmpty, "\(Coverage.overlaps(result.unplaced))")
    }

    @Test("Two jobs and a study after them, its heading missing too: the jobs open from the first, the study with them",
          arguments: dateOrders)
    func twoJobsAndAStudyOpen(_ order: DateOrder) throws {
        let found = try read(["PROFILE", Self.sentence] + order.lines([
            (Self.wardManager, "2019 – present"),
            (["Staff Nurse", "Leeds General Infirmary, Leeds"], "2012 – 2019"),
            (Self.degree, "2009 – 2012"),
        ]))
        #expect(found.summary == Self.sentence)
        let staffNurse = "Staff Nurse / Leeds General Infirmary / experienceWithoutHeading"
        #expect(found.jobs == [Self.wardManagerAsAJob, staffNurse, Self.degreeAsAJob])
    }

    @Test("A job on one line opens, to be checked, whatever study follows it with its heading missing too")
    func aOneLineJobBeforeAStudyOpens() throws {
        let job = "Ward Manager, St Mary's Hospital, 2019 – present"
        let found = try read(["PROFILE", Self.sentence, job] + Self.degree + ["2009 – 2012"])
        #expect(found.summary == Self.sentence)
        #expect(found.jobs.first == Self.wardManagerAsAJob, "\(found.jobs)")
        #expect(found.jobs.allSatisfy { $0.hasSuffix("experienceWithoutHeading") }, "\(found.jobs)")
    }

    @Test("A study before the job, its dates first, does not keep the job in the summary: both open, to be checked")
    func aStudyBeforeTheJobDoesNotKeepIt() throws {
        let order = DateOrder(datesFirst: true)
        let entries = order.lines([(Self.degree, "2009 – 2012"), (Self.wardManager, "2019 – present")])
        let found = try read(["PROFILE", Self.sentence] + entries)
        #expect(found.summary == Self.sentence)
        #expect(found.jobs == [Self.degreeAsAJob, Self.wardManagerAsAJob])
    }

    @Test("The lines of a summary are counted against the budget of the reading")
    func theLinesAreCounted() throws {
        let text = Self.cv(["PROFILE", Self.sentence, "Ward Manager", "St Mary's Hospital, Leeds", "2019 – present"])
        let (document, _) = DocumentBuilder.build(lines: PlainTextReader.lines(of: text).map { RawLine(text: $0) }, format: .pastedText)
        let summary = try #require(SectionSegmenter.sections(of: document).first { $0.kind == .summary })
        let unsplit = Section(kind: .summary, heading: summary.heading, blocks: document.blocks.filter { $0.index > summary.heading?.index ?? 0 }, languages: [])
        // Each line is read, and the dated one is looked at with the two lines before it
        let steps = unsplit.blocks.count + 3
        var enough = AnalysisWork(budget: steps)
        #expect(try JobsUnderTheSummary.split([unsplit], in: document, work: &enough).map(\.kind) == [.summary, .experience])
        var tooFew = AnalysisWork(budget: steps - 1)
        #expect(throws: LimitReached.self) { try JobsUnderTheSummary.split([unsplit], in: document, work: &tooFew) }
    }

    @Test("A summary of many dated lines with no job beside them is looked at once, not once for each date")
    func manyDatesAreLookedAtOnce() throws {
        try expectLinear("dated lines", whole: 1_000, steps: { count in
            let text = Self.cv(["PROFILE", Self.sentence] + Array(repeating: ["Plain words here", "2019 – 2021"], count: count).flatMap { $0 })
            let (document, _) = DocumentBuilder.build(lines: PlainTextReader.lines(of: text).map { RawLine(text: $0) }, format: .pastedText)
            var work = AnalysisWork.standard
            let sections = try SectionSegmenter.sections(of: document, work: &work)
            #expect(sections.map(\.kind) == [.header, .summary], "\(count) dated lines: \(sections.map(\.kind))")
            return work.steps
        })
    }
}
