import Foundation
import Testing
@testable import PrestoCVImporting

/// A job line where a comma, a bar, a dash, a tab or a capitalised connector parts the role from the employer, and a
/// region's code ends the place: "Registered Nurse, Harbor Clinic, London, OR" (#781). The place reader read "London,
/// OR" as one place, "OR" as Oregon, with no check, though it may name an operating room. A code is the town's region
/// only with the evidence a line with a lower-case connector needs (#771): its own country after it, or a town the
/// lists know in its region. Without it the place stays as it was read, and the person checks it.
@Suite("A region's code after the town of a place, with or without evidence")
struct RegionCodeEvidenceTests {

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

    /// A role and an employer in one of the six languages, with the connector that parts them, written in capitals.
    struct Job: Sendable {
        let role: String
        let employer: String
        let connector: String
    }

    static let jobs: [Job] = [
        Job(role: "Registered Nurse", employer: "Harbor Clinic", connector: "AT"),
        Job(role: "Pflegefachkraft", employer: "Klinikum Nordstern", connector: "BEI"),
        Job(role: "Infermiere", employer: "Ospedale San Raffaele", connector: "PRESSO"),
        Job(role: "Infirmière", employer: "Clinique Belvédère", connector: "CHEZ"),
        Job(role: "Enfermera", employer: "Clínica Alameda", connector: "EN"),
        Job(role: "Enfermeiro", employer: "Clínica Alvorada", connector: "EM"),
    ]

    /// How a line parts the role, the employer and the place.
    enum Layout: CaseIterable, Sendable {
        case comma, bar, dash, connectorInCapitals, cells, placeOnItsOwnLine, placeInBrackets

        func lines(_ job: Job, _ place: String) -> String {
            switch self {
            case .comma: "\(job.role), \(job.employer), \(place)"
            case .bar: "\(job.role) | \(job.employer) | \(place)"
            case .dash: "\(job.role) – \(job.employer), \(place)"
            case .connectorInCapitals: "\(job.role) \(job.connector) \(job.employer), \(place)"
            case .cells: "\(job.role)\t\(job.employer)\t\(place)"
            case .placeOnItsOwnLine: "\(job.role), \(job.employer)\n\(place)"
            case .placeInBrackets: "\(job.role), \(job.employer) (\(place))"
            }
        }
    }

    /// A job's lines and the place they give, as before #781.
    struct Line: CustomTestStringConvertible, Sendable {
        let lines: String
        let place: String

        var testDescription: String { lines }

        var inCapitals: Line { Line(lines: lines.uppercased(), place: place.uppercased()) }
    }

    static func lines(_ places: [String], layouts: [Layout] = Layout.allCases) -> [Line] {
        places.flatMap { place in
            jobs.flatMap { job in
                layouts.map { Line(lines: $0.lines(job, place), place: place) }
            }
        }
    }

    // MARK: A code with no evidence keeps its place, checked

    /// A code that may stand for something else after a town the lists do not know in its region: an operating room,
    /// the public administration, a German or Italian place written as a code.
    static let codesWithoutEvidence = lines([
        "London, OR", "Milano, PA", "Berlin, DE", "Paris, CA", "Medford, IN", "Kassel, ME", "London, OR, UK",
    ])

    @Test("A code with no evidence after the town leaves the place as it was, and the person checks it",
          arguments: codesWithoutEvidence + codesWithoutEvidence.map(\.inCapitals))
    func codeWithoutEvidence(line: Line) throws {
        let result = try imported("\(line.lines)\n2018 – 2021")
        let entry = try #require(result.cv.experience.first, "\(line.lines)")
        #expect(result.cv.experience.count == 2, "\(line.lines): the job and the one after it")
        #expect(entry.location?.value == line.place, "\(line.lines): the place as before")
        #expect(entry.location?.check == .locationByPosition, "\(line.lines): the code may be no region")
    }

    // MARK: A code with evidence, a region named in full and a country stay as they were

    /// Places that open with a town the lists know.
    static let knownTowns = [
        "Akron, OH", "Boston, MA", "São Paulo, SP", "Montréal, QC", "Akron, OH, USA", "Montréal, QC, Canada",
        "Akron, Ohio, USA", "Kassel, Hessen", "Montréal, Québec, Canada", "Calgary, Alberta", "London, UK",
        "Akron, Summit County, OH",
    ]

    /// Places that open with a town no list knows.
    static let otherTowns = ["Portland, OR, USA", "Campinas, SP, Brasil", "Leeds, West Yorkshire, UK"]

    static let placesWithEvidence = lines(knownTowns)
        + lines(otherTowns, layouts: Layout.allCases.filter { $0 != .connectorInCapitals })

    /// A code before its own country or after a town the lists know in its region, a region named in full, a country.
    @Test("A code with evidence, a region and a country stay one place, unchecked",
          arguments: placesWithEvidence + placesWithEvidence.map(\.inCapitals))
    func placeWithEvidence(line: Line) throws {
        let result = try imported("\(line.lines)\n2018 – 2021")
        let entry = try #require(result.cv.experience.first, "\(line.lines)")
        #expect(result.cv.experience.count == 2, "\(line.lines): the job and the one after it")
        #expect(entry.location?.value == line.place, "\(line.lines): one place, as before")
        #expect(entry.location?.check == nil, "\(line.lines): as before")
    }

    /// A connector in capitals parts no employer from the role, so a place that opens with a town no list knows may
    /// hold the employer: it had its check before, and keeps it.
    @Test("With a connector in capitals, a place that opens with a town no list knows keeps the check it had",
          arguments: lines(otherTowns, layouts: [.connectorInCapitals]))
    func townNoListKnowsAfterAConnectorInCapitals(line: Line) throws {
        let entry = try #require(try imported("\(line.lines)\n2018 – 2021").cv.experience.first, "\(line.lines)")
        #expect(entry.location?.value == line.place, "\(line.lines): one place, as before")
        #expect(entry.location?.check == .locationByPosition, "\(line.lines): as before")
    }

    /// "MI" is Milano's province and Michigan's code: the place stays and is checked. The lists hold no code "BY".
    @Test("An Italian or a German code after its town: checked where the lists hold it as a state's code")
    func provinceCodes() throws {
        let milano = try #require(try imported("Infermiere, Ospedale San Raffaele, Milano, MI\n2018 – 2021")
            .cv.experience.first)
        #expect(milano.location?.value == "Milano, MI", "as before: MI is Michigan's code in the lists")
        #expect(milano.location?.check == .locationByPosition, "Milano is no town the lists know in Michigan")
        let muenchen = try #require(try imported("Pflegefachkraft, Klinikum Nordstern, München, BY\n2018 – 2021")
            .cv.experience.first)
        #expect(muenchen.location?.value == "München", "as before: the lists hold no code BY")
        #expect(muenchen.location?.check == nil, "as before")
        #expect(muenchen.details.map(\.value) == ["BY"], "as before")
    }

    @Test("A code that names no region the lists know stays a detail, unchecked, as before", arguments: [
        "Registered Nurse, Harbor Clinic, London, ICU", "Engineer | Acme | Paris, IT", "Nurse – Clinic, Berlin, HR",
        "Pflegefachkraft, Klinikum Nordstern, Kassel, NRW",
    ])
    func codeOfNoRegion(lines: String) throws {
        let entry = try #require(try imported("\(lines)\n2018 – 2021").cv.experience.first)
        let code = String(lines.split(separator: " ").last ?? "")
        #expect(entry.details.map(\.value) == [code], "\(lines)")
        #expect(entry.location?.check == nil, "\(lines)")
    }

    // MARK: Every check stays

    @Test("The checks given before stay, the place's and the entry's", arguments: [
        ("Nurse, Medford, OR", "Medford, OR", nil),
        ("Registered Nurse, Harbor Clinic, OR", "Harbor Clinic, OR", nil),
        ("Registered Nurse, Harbor Clinic, Washington, DC", "Harbor Clinic, Washington, DC", nil),
        ("Registered Nurse, Acme, London, OR", "London, OR", CheckReason.roleOrEmployerByOrder),
    ] as [(String, String, CheckReason?)])
    func checksStay(lines: String, place: String, entryCheck: CheckReason?) throws {
        let entry = try #require(try imported("\(lines)\n2018 – 2021").cv.experience.first)
        #expect(entry.location?.value == place, "\(lines)")
        #expect(entry.location?.check == .locationByPosition, "\(lines)")
        #expect(entry.check == entryCheck, "\(lines)")
    }

    // MARK: In a PDF

    @Test("The same in a PDF", arguments: [
        ("Registered Nurse, Harbor Clinic, London, OR", "London, OR", CheckReason.locationByPosition),
        ("Registered Nurse | Harbor Clinic | London, OR", "London, OR", CheckReason.locationByPosition),
        ("REGISTERED NURSE AT HARBOR CLINIC, LONDON, OR", "LONDON, OR", CheckReason.locationByPosition),
        ("Registered Nurse | Harbor Clinic | Portland, OR, USA", "Portland, OR, USA", nil),
        ("Registered Nurse, Harbor Clinic, Akron, OH", "Akron, OH", nil),
    ] as [(String, String, CheckReason?)])
    func inAPDF(line: String, place: String, check: CheckReason?) async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
        sketch.put("person@example.com", x: 70, y: 56)
        sketch.put("Experience", x: 70, y: 86, size: 12, bold: true)
        sketch.put(line, x: 70, y: 106)
        sketch.put("2018 – 2021", x: 70, y: 120)
        sketch.put("Analyst", x: 70, y: 142)
        sketch.put("Larkin Ltd", x: 70, y: 156)
        sketch.put("2015 – 2017", x: 70, y: 170)
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
        let entry = try #require(result.cv.experience.first, "\(line)")
        #expect(result.cv.experience.count == 2, "\(line)")
        #expect(entry.location?.value == place, "\(line)")
        #expect(entry.location?.check == check, "\(line)")
    }
}
