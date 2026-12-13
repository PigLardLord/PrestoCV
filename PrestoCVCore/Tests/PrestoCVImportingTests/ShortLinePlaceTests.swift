import Testing
@testable import PrestoCVImporting

/// A short line under an entry that no word marks (#312). On a line of the entry's head, the line of its dates, its
/// role or its employer, it is the place, as before. On a line of its own it is the place only when it is shaped as a
/// place's name, and then the person checks it; a line that reads as text is a detail. Every check the reading before
/// gives stays. The people, employers and towns are invented or common public names.
@Suite("A short line under an entry: the place, or a detail")
struct ShortLinePlaceTests {

    private func imported(_ lines: [String]) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText((["Anna Example", "anna@example.com", ""] + lines).joined(separator: "\n"))
    }

    /// A section as the person wrote it, and what each entry must read: its place, and its details.
    fileprivate struct Shape: CustomTestStringConvertible, Sendable {
        let lines: [String]
        let places: [String?]
        let details: [[String]]
        var testDescription: String { lines.joined(separator: " / ") }
    }

    /// The places, the details and the checks of each entry of a section, experience or education.
    private struct Read {
        let places: [String?]
        let placeChecks: [CheckReason?]
        let details: [[String]]
    }

    private func read(_ result: ImportResult) -> Read {
        if result.cv.education.isEmpty {
            let jobs = result.cv.experience
            return Read(places: jobs.map { $0.location?.value }, placeChecks: jobs.map { $0.location?.check },
                        details: jobs.map { $0.details.map(\.value) })
        }
        let studies = result.cv.education
        return Read(places: studies.map { $0.location?.value }, placeChecks: studies.map { $0.location?.check },
                    details: studies.map { $0.details.map(\.value) })
    }

    // MARK: A line that reads as text

    fileprivate static let textLines: [Shape] = [
        // The two examples of the issue, in English and German
        Shape(lines: ["Experience", "Developer at Acme Ltd", "2020 – 2025", "Built the tools", "Cleaner at Verdi Ltd",
                      "2015 – 2020", "Cleaned the offices"],
              places: [nil, nil], details: [["Built the tools"], ["Cleaned the offices"]]),
        Shape(lines: ["Experience", "Developer, Acme Ltd, 2020 – 2025", "Wrote release notes"],
              places: [nil], details: [["Wrote release notes"]]),
        Shape(lines: ["Berufserfahrung", "Entwickler bei Acme GmbH", "2020 – 2025", "Baute die Werkzeuge",
                      "Reinigungskraft bei Verdi GmbH", "2015 – 2020", "Reinigte die Büros"],
              places: [nil, nil], details: [["Baute die Werkzeuge"], ["Reinigte die Büros"]]),
        Shape(lines: ["Berufserfahrung", "Entwickler, Acme GmbH, 2020 – 2025", "Schrieb die Versionshinweise"],
              places: [nil], details: [["Schrieb die Versionshinweise"]]),
        // Italian under the dates, French above them, Spanish after dates that come first
        Shape(lines: ["Esperienza lavorativa", "Sviluppatore presso Acme Srl", "2020 – 2025", "Gestione del magazzino"],
              places: [nil], details: [["Gestione del magazzino"]]),
        Shape(lines: ["Expérience professionnelle", "Développeur chez Acme SARL", "Gestion des stocks", "2020 – 2025"],
              places: [nil], details: [["Gestion des stocks"]]),
        Shape(lines: ["Expérience professionnelle", "Développeur chez Acme SARL", "2020 – 2025", "Gestion d'équipe"],
              places: [nil], details: [["Gestion d'équipe"]]),
        Shape(lines: ["Experiencia laboral", "2020 – 2025", "Desarrollador en Acme SL", "Coordinación del equipo"],
              places: [nil], details: [["Coordinación del equipo"]]),
        // A capitalised word with a digit is no place's name
        Shape(lines: ["Experience", "Developer at Acme Ltd", "2020 – 2025", "Covid-19 Response"],
              places: [nil], details: [["Covid-19 Response"]]),
        // A kind of contract, a grade with its number, an honour, under a study
        Shape(lines: ["Esperienza lavorativa", "Sviluppatore presso Acme Srl", "2020 – 2025", "Tempo pieno"],
              places: [nil], details: [["Tempo pieno"]]),
        Shape(lines: ["Education", "BSc Computer Science", "Northgate University", "2016 – 2019", "Grade 110/110"],
              places: [nil], details: [["Grade 110/110"]]),
        Shape(lines: ["Education", "BSc Computer Science", "Northgate University", "2016 – 2019", "Magna cum laude"],
              places: [nil], details: [["Magna cum laude"]]),
        Shape(lines: ["Formation", "Licence d'informatique", "Université de Lille", "2016 – 2019", "Mention très bien"],
              places: [nil], details: [["Mention très bien"]]),
    ]

    @Test("A short line of its own that reads as text is a detail of its entry, not its place", arguments: textLines)
    fileprivate func lineThatReadsAsText(shape: Shape) throws {
        let result = try imported(shape.lines)
        let found = read(result)
        #expect(found.places == shape.places, "\(shape.lines)")
        #expect(found.details == shape.details, "\(shape.lines)")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: A line of its own shaped as a place's name

    @Test("A short line of its own shaped as a place's name is the place, and the person checks it", arguments: [
        // Towns no list knows, with the hyphens and the particles of their names, each particle a place's name may hold
        "Medford", "Kleinmachnow", "Villeneuve-d'Ascq", "Alcalá de Henares", "Weil am Rhein", "Mülheim an der Ruhr",
        "Neumarkt im Hausruckkreis", "Rothenburg ob der Tauber", "Homburg vor der Höhe", "Newcastle upon Tyne",
        "Southend on Sea", "Boulogne sur Mer", "Fontenay sous Bois", "Villeneuve lès Avignon", "Bagnols les Bains",
        "Villanueva de los Infantes", "Valle de las Rosas", "Sesto al Reghena", "Lido sul Mare", "Reggio nell'Emilia",
        "Pieve sull'Adige",
        // A detail written as a name: it may be the place, so it is checked
        "Promoted", "Contract", "Full-time", "Schrieb Versionshinweise",
    ])
    func lineShapedAsAPlace(line: String) throws {
        for lines in [["Experience", "Developer at Acme Ltd", "2020 – 2025", line],
                      ["Experience", "Developer", "Acme Ltd", line, "2020 – 2025"]] {
            let result = try imported(lines)
            let found = read(result)
            #expect(found.places == [line], "\(lines)")
            #expect(found.placeChecks == [.locationByPosition], "\(lines): only its shape makes it a place")
            let item = ReviewItem(field: .experience(0), reason: .locationByPosition, text: line)
            #expect(result.reviewList.contains(item), "\(lines): the person sees it in the review list")
        }
    }

    // MARK: What stays as before

    @Test("A short part on a line of the entry's head is the place, unchecked, as before", arguments: [
        ["Developer, Acme Ltd, Medford, 2020 – 2025"],
        ["Developer at Acme Ltd | Medford", "2020 – 2025"],
        ["Developer\tAcme Ltd\tMedford\t2020 – 2025"],
        ["Developer\nAcme Ltd, Medford", "2020 – 2025"],
        ["Developer at Acme Ltd", "Medford | 2020 – 2025"],
        ["2020 – 2025, Medford", "Developer at Acme Ltd"],
    ])
    func partOnTheHeadsLine(lines: [String]) throws {
        let found = read(try imported(["Experience"] + lines))
        #expect(found.places == ["Medford"], "\(lines)")
        #expect(found.placeChecks == [nil], "\(lines)")
        #expect(found.details == [[]], "\(lines)")
    }

    @Test("A place a list knows, on a line of its own, is the place, unchecked", arguments: [
        "Berlin", "Milano (MI)", "Remote", "NY, USA", "Leeds, United Kingdom", "Frankfurt am Main",
    ])
    func knownPlaceOnItsOwnLine(line: String) throws {
        for lines in [["Experience", "Developer at Acme Ltd", "2020 – 2025", line],
                      ["Esperienza lavorativa", "2020 – 2025", "Sviluppatore presso Acme Srl", line],
                      ["Education", "BSc Computer Science", "Northgate University", "2016 – 2019", line]] {
            let found = read(try imported(lines))
            #expect(found.places == [line], "\(lines)")
            #expect(found.placeChecks == [nil], "\(lines)")
        }
    }

    @Test("A short line under one entry stays with it; the next entry keeps its parts and gets no place", arguments: [
        "Built the tools", "Medford", "Berlin",
    ])
    func lineBetweenTwoEntries(line: String) throws {
        let result = try imported(["Experience", "Developer at Acme Ltd", "2020 – 2025", line, "Cleaner at Verdi Ltd",
                                   "2015 – 2020"])
        #expect(result.cv.experience.map { $0.role?.value } == ["Developer", "Cleaner"], "\(line)")
        #expect(result.cv.experience.map { $0.employer?.value } == ["Acme Ltd", "Verdi Ltd"], "\(line)")
        #expect(result.cv.experience.last?.location == nil, "\(line)")
        #expect(result.cv.experience.last?.details.isEmpty == true, "\(line)")
    }

    // MARK: No check lost

    @Test("A study keeps the check the reading before gives, where a line it read as the place is now a detail",
          arguments: [
              ["Diploma", "Northgate School", "2016 – 2018", "Good grades, maths"],
              ["Diploma, Northgate School, 2016 – 2018", "Good grades, maths"],
          ])
    func studyKeepsItsCheck(lines: [String]) throws {
        let study = try #require(try imported(["Education"] + lines).cv.education.first)
        #expect(study.location == nil, "\(lines)")
        #expect(study.details.map(\.value) == ["Good grades", "maths"], "\(lines)")
        #expect(study.check == .roleOrEmployerByOrder, "\(lines): the reading before checked it")
    }
}
