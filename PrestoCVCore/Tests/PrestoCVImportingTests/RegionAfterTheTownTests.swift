import Foundation
import Testing
@testable import PrestoCVImporting

/// A job line "Role at Employer, Town, Region" (#771). After a connector each part after the employer is read alone, so
/// a region the lists know only as a region ("Ohio", "Hessen", "Québec") went to the details and its country to the
/// text not imported, while the town stayed the place. The region, or the region and its country, joins the town where
/// the place reader reads them as one place and they end their line; anything else stays where it was, details that
/// start with a region included. A region's code joins only with evidence that it is one: its country after it, or a
/// town the lists know in its region; "London, OR" may name an operating room.
@Suite("A region or a country after the town of a job's place")
struct RegionAfterTheTownTests {

    private func imported(_ lines: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText("""
        Anna Weber
        person@example.com

        Experience
        \(lines)

        Analyst
        Larkin Ltd
        2015 – 2017
        """)
    }

    /// A job line, the role and the employer the connector names, and the place it gives.
    struct Line: CustomTestStringConvertible, Sendable {
        let text: String
        let role: String
        let employer: String
        let place: String

        var testDescription: String { text }

        /// The line with its parts in capitals and its connector as written ("NURSE at CLINIC, AKRON, OHIO").
        var inCapitals: Line {
            let words = text.split(separator: " ", omittingEmptySubsequences: false).map { word in
                ["at", "bei", "presso", "chez", "en", "em"].contains(word) ? String(word) : word.uppercased()
            }
            return Line(text: words.joined(separator: " "), role: role.uppercased(), employer: employer.uppercased(),
                        place: place.uppercased())
        }
    }

    static let regions: [Line] = [
        Line(text: "Registered Nurse at Harbor Clinic, Akron, Ohio", role: "Registered Nurse",
             employer: "Harbor Clinic", place: "Akron, Ohio"),
        Line(text: "Registered Nurse at Harbor Clinic, Medford, Ohio", role: "Registered Nurse",
             employer: "Harbor Clinic", place: "Medford, Ohio"),
        Line(text: "Registered Nurse at Harbor Clinic, Medford, New Jersey", role: "Registered Nurse",
             employer: "Harbor Clinic", place: "Medford, New Jersey"),
        Line(text: "Registered Nurse at Harbor Clinic, Akron, OH", role: "Registered Nurse", employer: "Harbor Clinic",
             place: "Akron, OH"),
        Line(text: "Pflegefachkraft bei Klinikum Nordstern, Kassel, Hessen", role: "Pflegefachkraft",
             employer: "Klinikum Nordstern", place: "Kassel, Hessen"),
        Line(text: "Infermiere presso Ospedale San Raffaele, Londra, Inghilterra", role: "Infermiere",
             employer: "Ospedale San Raffaele", place: "Londra, Inghilterra"),
        Line(text: "Infirmière chez Clinique Belvédère, Montréal, Québec", role: "Infirmière",
             employer: "Clinique Belvédère", place: "Montréal, Québec"),
        Line(text: "Enfermera en Clínica Alameda, Calgary, Alberta", role: "Enfermera", employer: "Clínica Alameda",
             place: "Calgary, Alberta"),
        Line(text: "Enfermeiro em Clínica Alvorada, São Paulo, SP", role: "Enfermeiro", employer: "Clínica Alvorada",
             place: "São Paulo, SP"),
        Line(text: "Infirmière chez Clinique Belvédère, Montréal, QC", role: "Infirmière",
             employer: "Clinique Belvédère", place: "Montréal, QC"),
        Line(text: "Registered Nurse at Harbor Clinic, Boston, MA", role: "Registered Nurse", employer: "Harbor Clinic",
             place: "Boston, MA"),
    ]

    static let regionsAndCountries: [Line] = [
        Line(text: "Registered Nurse at Harbor Clinic, Akron, Ohio, USA", role: "Registered Nurse",
             employer: "Harbor Clinic", place: "Akron, Ohio, USA"),
        Line(text: "Registered Nurse at Harbor Clinic, Manchester, England, United Kingdom", role: "Registered Nurse",
             employer: "Harbor Clinic", place: "Manchester, England, United Kingdom"),
        Line(text: "Pflegefachkraft bei Klinikum Nordstern, Kassel, Hessen, Deutschland", role: "Pflegefachkraft",
             employer: "Klinikum Nordstern", place: "Kassel, Hessen, Deutschland"),
        Line(text: "Infermiere presso Ospedale San Raffaele, Londra, Inghilterra, Regno Unito", role: "Infermiere",
             employer: "Ospedale San Raffaele", place: "Londra, Inghilterra, Regno Unito"),
        Line(text: "Infirmière chez Clinique Belvédère, Montréal, Québec, Canada", role: "Infirmière",
             employer: "Clinique Belvédère", place: "Montréal, Québec, Canada"),
        Line(text: "Enfermera en Clínica Alameda, Calgary, Alberta, Canadá", role: "Enfermera",
             employer: "Clínica Alameda", place: "Calgary, Alberta, Canadá"),
        Line(text: "Enfermeiro em Clínica Alvorada, São Paulo, SP, Brasil", role: "Enfermeiro",
             employer: "Clínica Alvorada", place: "São Paulo, SP, Brasil"),
        Line(text: "Registered Nurse at Harbor Clinic, Akron, OH, USA", role: "Registered Nurse",
             employer: "Harbor Clinic", place: "Akron, OH, USA"),
        Line(text: "Infirmière chez Clinique Belvédère, Montréal, QC, Canada", role: "Infirmière",
             employer: "Clinique Belvédère", place: "Montréal, QC, Canada"),
    ]

    private func expectOnePlace(_ result: ImportResult, _ line: Line,
                                sourceLocation: SourceLocation = #_sourceLocation) {
        let entry = result.cv.experience.first
        #expect(result.cv.experience.count == 2, "\(line.text): the job and the one after it",
                sourceLocation: sourceLocation)
        #expect(entry?.role?.value == line.role, "\(line.text)", sourceLocation: sourceLocation)
        #expect(entry?.employer?.value == line.employer, "\(line.text)", sourceLocation: sourceLocation)
        #expect(entry?.location?.value == line.place, "\(line.text): the town and its region are one place",
                sourceLocation: sourceLocation)
        #expect(entry?.details.map(\.value) == [], "\(line.text): the region is no detail",
                sourceLocation: sourceLocation)
        #expect(result.unplaced.map(\.text) == [], "\(line.text): the country is no text not imported",
                sourceLocation: sourceLocation)
    }

    // MARK: The town and its region are one place

    @Test("A region after the town joins the place", arguments: regions)
    func regionAfterTheTown(line: Line) throws {
        let result = try imported("\(line.text)\n2018 – 2021")
        expectOnePlace(result, line)
        let entry = result.cv.experience.first
        #expect(entry?.check == nil, "\(line.text): the parts are named, as before")
        #expect(entry?.location?.check == nil, "\(line.text): the lists name the region, as before the town")
    }

    @Test("A region and its country after the town join the place", arguments: regionsAndCountries)
    func regionAndCountryAfterTheTown(line: Line) throws {
        expectOnePlace(try imported("\(line.text)\n2018 – 2021"), line)
    }

    @Test("The same in capitals and with the dates first", arguments: regions + regionsAndCountries, [false, true])
    func inCapitalsAndDatesFirst(line: Line, datesFirst: Bool) throws {
        let line = line.inCapitals
        let result = try imported(datesFirst ? "2018 – 2021\n\(line.text)" : "\(line.text)\n2018 – 2021")
        expectOnePlace(result, line)
    }

    @Test("The same in a PDF", arguments: [regions[0], regions[3], regionsAndCountries[0], regionsAndCountries[4]])
    func inAPDF(line: Line) async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
        sketch.put("person@example.com", x: 70, y: 56)
        sketch.put("Experience", x: 70, y: 86, size: 12, bold: true)
        sketch.put(line.text, x: 70, y: 106)
        sketch.put("2018 – 2021", x: 70, y: 120)
        sketch.put("Analyst", x: 70, y: 142)
        sketch.put("Larkin Ltd", x: 70, y: 156)
        sketch.put("2015 – 2017", x: 70, y: 170)
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
        expectOnePlace(result, line)
    }

    @Test("An entry checked for its parts keeps its check when the region joins the place")
    func checkStays() throws {
        let line = Line(text: "Senior Engineer for Harbor Systems, Akron, Ohio", role: "Senior Engineer",
                        employer: "Harbor Systems", place: "Akron, Ohio")
        let result = try imported("\(line.text)\n2018 – 2021")
        expectOnePlace(result, line)
        #expect(result.cv.experience.first?.check == .roleOrEmployerByOrder, "the weak connector guessed the split")
    }

    // MARK: Anything else stays where it was

    /// A job line, and the place, the details and the text not imported it gives, as before #771.
    struct Kept: CustomTestStringConvertible, Sendable {
        let lines: String
        let employer: String
        let place: String
        let details: [String]
        var unplaced: [String] = []

        var testDescription: String { lines }

        /// The lines with their parts in capitals and their connector as written ("NURSE at CLINIC, LONDON, OR").
        var inCapitals: Kept {
            let words = lines.split(separator: " ", omittingEmptySubsequences: false).map { word in
                RegionAfterTheTownTests.connectors.contains(String(word)) ? String(word) : word.uppercased()
            }
            return Kept(lines: words.joined(separator: " "), employer: employer.uppercased(), place: place.uppercased(),
                        details: details.map { $0.uppercased() }, unplaced: unplaced.map { $0.uppercased() })
        }
    }

    /// The connectors of the six languages.
    static let connectors = ["at", "bei", "presso", "chez", "en", "em"]

    /// A code after the town that stands for something else: an operating room, an intensive care unit, an IT
    /// department, the public administration ("PA"). Each after the connector of each language, as written and in
    /// capitals.
    static let codesOfSomethingElse: [Kept] = [
        ("Registered Nurse", "Harbor Clinic", "London", "OR"), ("Nurse", "Clinic", "Berlin", "ICU"),
        ("Engineer", "Acme", "Paris", "IT"), ("Analyst", "Bank", "Milano", "PA"),
    ].flatMap { role, employer, town, code in
        connectors.flatMap { connector in
            let kept = Kept(lines: "\(role) \(connector) \(employer), \(town), \(code)", employer: employer,
                            place: town, details: [code])
            return [kept, kept.inCapitals]
        }
    }

    /// A code that has no evidence of its region: no country after it, or another country than its own, and a town
    /// the lists do not know in its region.
    static let codesWithoutEvidence: [Kept] = [
        Kept(lines: "Enfermeiro em Clínica Alvorada, Campinas, SP", employer: "Clínica Alvorada", place: "Campinas",
             details: ["SP"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Paris, TX", employer: "Harbor Clinic", place: "Paris",
             details: ["TX"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, London, OR, UK", employer: "Harbor Clinic", place: "London",
             details: ["OR"], unplaced: ["UK"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron, OH, Canada", employer: "Harbor Clinic", place: "Akron",
             details: ["OH"], unplaced: ["Canada"]),
    ]

    @Test("A code after the town stays a detail without its country or a town the lists know in its region",
          arguments: codesOfSomethingElse + codesWithoutEvidence + codesWithoutEvidence.map(\.inCapitals))
    func codeWithoutEvidence(kept: Kept) throws {
        try expectKept(kept)
        let entry = try imported("\(kept.lines)\n2018 – 2021").cv.experience.first
        #expect(entry?.check == nil, "\(kept.lines): as before")
        #expect(entry?.location?.check == nil, "\(kept.lines): as before")
    }

    @Test("A region that starts the details, or that the line goes on after, stays in the details", arguments: [
        Kept(lines: "Sales Lead at Harbor Clinic, Milano, Lombardia region sales lead for the north",
             employer: "Harbor Clinic", place: "Milano", details: ["Lombardia region sales lead for the north"]),
        Kept(lines: "Account Manager at Harbor Clinic, Akron, Ohio, Kentucky and Indiana", employer: "Harbor Clinic",
             place: "Akron", details: ["Ohio", "Kentucky and Indiana"]),
        Kept(lines: "Account Manager at Harbor Clinic, Boston, Texas, Ohio", employer: "Harbor Clinic", place: "Boston",
             details: ["Texas", "Ohio"]),
        Kept(lines: "Account Manager at Harbor Clinic, Boston, Texas, Ohio, USA", employer: "Harbor Clinic",
             place: "Boston", details: ["Texas", "Ohio"], unplaced: ["USA"]),
        Kept(lines: "Infermiere presso Ospedale San Raffaele, Londra, Inghilterra, Scozia",
             employer: "Ospedale San Raffaele", place: "Londra", details: ["Inghilterra", "Scozia"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron, Ohio, USA, Remote", employer: "Harbor Clinic",
             place: "Akron", details: ["Ohio"], unplaced: ["USA, Remote"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron, Ohio, Night shifts on the cardiac ward",
             employer: "Harbor Clinic", place: "Akron", details: ["Ohio", "Night shifts on the cardiac ward"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron, Ohio, Remote", employer: "Harbor Clinic", place: "Akron",
             details: ["Ohio"], unplaced: ["Remote"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron, Ohio (Remote)", employer: "Harbor Clinic",
             place: "Akron", details: ["Ohio"], unplaced: ["Remote"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron\nOhio", employer: "Harbor Clinic", place: "Akron",
             details: ["Ohio"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron,\nOhio", employer: "Harbor Clinic", place: "Akron",
             details: ["Ohio"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron | Ohio", employer: "Harbor Clinic", place: "Akron",
             details: ["Ohio"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron, – Ohio", employer: "Harbor Clinic", place: "Akron",
             details: ["Ohio"]),
    ])
    func regionThatStartsTheDetails(kept: Kept) throws {
        try expectKept(kept)
    }

    @Test("A part the lists do not know as a region, or a place the place reader does not read, stays", arguments: [
        Kept(lines: "Infermiere presso Ospedale San Raffaele, Bari, Puglia", employer: "Ospedale San Raffaele",
             place: "Bari", details: ["Puglia"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron, Night Shift, USA", employer: "Harbor Clinic",
             place: "Akron", details: ["Night Shift"], unplaced: ["USA"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, remote, Ohio", employer: "Harbor Clinic", place: "remote",
             details: ["Ohio"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Frankfurt am Main Höchst, Hessen", employer: "Harbor Clinic",
             place: "Frankfurt am Main Höchst", details: ["Hessen"]),
        Kept(lines: "Registered Nurse at Harbor Clinic, Remote, Akron, Ohio", employer: "Harbor Clinic",
             place: "Remote, Akron", details: ["Ohio"]),
    ])
    func partThatIsNoRegion(kept: Kept) throws {
        try expectKept(kept)
    }

    @Test("A place that is only a town, and an employer whose name holds a region, stay as they are", arguments: [
        Kept(lines: "Registered Nurse at Harbor Clinic, Akron", employer: "Harbor Clinic", place: "Akron", details: []),
        Kept(lines: "Analyst at Banca Popolare di Lombardia, Milano", employer: "Banca Popolare di Lombardia",
             place: "Milano", details: []),
        Kept(lines: "Analyst at Banca Popolare di Lombardia, Milano, Lombardia",
             employer: "Banca Popolare di Lombardia", place: "Milano, Lombardia", details: []),
        Kept(lines: "Infermiere presso Ospedale San Raffaele, Milano, Lombardia", employer: "Ospedale San Raffaele",
             place: "Milano, Lombardia", details: []),
    ])
    func townAloneAndRegionInTheEmployer(kept: Kept) throws {
        try expectKept(kept)
    }

    private func expectKept(_ kept: Kept, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let result = try imported("\(kept.lines)\n2018 – 2021")
        let entry = try #require(result.cv.experience.first, "\(kept.lines)", sourceLocation: sourceLocation)
        #expect(entry.employer?.value == kept.employer, "\(kept.lines)", sourceLocation: sourceLocation)
        #expect(entry.location?.value == kept.place, "\(kept.lines)", sourceLocation: sourceLocation)
        #expect(entry.details.map(\.value) == kept.details, "\(kept.lines)", sourceLocation: sourceLocation)
        #expect(result.unplaced.map(\.text) == kept.unplaced, "\(kept.lines)", sourceLocation: sourceLocation)
    }
}
