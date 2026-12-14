import Foundation
import Testing
@testable import PrestoCVImporting

/// A year or another date alone beside a skill or an interest (#775): in a PDF table whose rows keep their cells
/// (a line across the page) and in a pasted table, a cell that is one date and nothing else is no skill and no
/// interest; it stays visible as text not imported, never dropped and never joined to the name beside it. A skill or
/// an interest that holds a number, or a year inside its own cell, is read as before. Every value here is invented.
@Suite("A date alone in a list of skills or interests")
struct DateAloneInAListTests {

    /// The rows of a list section in one language, a date alone for each row, and the dates as the text not imported
    /// shows them when it differs: a cell's brackets are no part of its text.
    struct DatedList: Sendable, CustomTestStringConvertible {
        let heading: String
        let rows: [String]
        let dates: [String]
        var shown: [String]?
        var testDescription: String { "\(heading): \(dates[0])" }
        var visible: [String] { shown ?? dates }

        func cased(capitals: Bool) -> DatedList {
            guard capitals else { return self }
            return DatedList(heading: heading.uppercased(), rows: rows.map { $0.uppercased() },
                             dates: dates.map { $0.uppercased() }, shown: shown?.map { $0.uppercased() })
        }

        /// The same rows with a bare year beside each, the issue's case.
        var withYears: DatedList { DatedList(heading: heading, rows: rows, dates: ["2019", "2020", "2021"]) }
    }

    static let skills = [
        DatedList(heading: "Skills", rows: ["Project Management", "Data Analysis", "Team Leadership"],
                  dates: ["since 2019", "since 2020", "since 2021"]),
        DatedList(heading: "Kenntnisse", rows: ["Projektleitung", "Datenanalyse", "Teamführung"],
                  dates: ["seit 2019", "seit 2020", "seit 2021"]),
        DatedList(heading: "Competenze", rows: ["Gestione progetti", "Analisi dei dati", "Guida del gruppo"],
                  dates: ["(2019)", "(2020)", "(2021)"], shown: ["2019", "2020", "2021"]),
        DatedList(heading: "Compétences", rows: ["Gestion de projet", "Analyse des données", "Animation d'équipe"],
                  dates: ["mars 2019", "mars 2020", "mars 2021"]),
        DatedList(heading: "Habilidades", rows: ["Gestión de proyectos", "Análisis de datos", "Liderazgo de equipos"],
                  dates: ["2019 – actualidad", "2020 – actualidad", "2021 – actualidad"]),
        DatedList(heading: "Competências", rows: ["Gestão de projetos", "Análise de dados", "Liderança de equipas"],
                  dates: ["03/2019", "03/2020", "03/2021"]),
    ]

    static let interests = [
        DatedList(heading: "Interests", rows: ["Hiking", "Photography", "Chess"],
                  dates: ["2019 – 2021", "2020 – 2022", "2021 – 2023"]),
        DatedList(heading: "Interessen", rows: ["Wandern", "Fotografie", "Schach"],
                  dates: ["seit 2019", "seit 2020", "seit 2021"]),
        DatedList(heading: "Interessi", rows: ["Escursionismo", "Fotografia", "Scacchi"],
                  dates: ["dal 2019", "dal 2020", "dal 2021"]),
        DatedList(heading: "Centres d'intérêt", rows: ["Randonnée", "Photographie", "Échecs"],
                  dates: ["depuis 2019", "depuis 2020", "depuis 2021"]),
        DatedList(heading: "Intereses", rows: ["Senderismo", "Fotografía", "Ajedrez"],
                  dates: ["marzo 2019", "marzo 2020", "marzo 2021"]),
        DatedList(heading: "Interesses", rows: ["Caminhadas", "Fotografia", "Xadrez"],
                  dates: ["2019-03", "2020-03", "2021-03"]),
    ]

    // MARK: A PDF table whose rows keep their cells

    /// Where the date stands: right of its row, on the line under it, or left of it.
    enum Place: String, CaseIterable, Sendable { case right, under, left }

    /// The line across the page that keeps a table's rows whole: a sentence under the e-mail, or a job's sentence in a
    /// section under the list.
    enum Line: String, CaseIterable, Sendable { case above, below }

    /// The places and lines of a table. A date under its row has the line above the list: under a list of one-cell rows
    /// right before the jobs, a row in the shape of a name opens a head of its own, with or without dates (the rule for
    /// LinkedIn's sidebar), a case apart from the dates.
    static let layouts: [(Place, Line)] = [
        (.right, .above), (.right, .below), (.left, .above), (.left, .below), (.under, .above),
    ]

    private static let sentence =
        "Led a team of eight on the night shift, trained the new staff of the ward and wrote the reports"

    private func importedPDF(_ list: DatedList, place: Place, line: Line) async throws -> ImportResult {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
        sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
        var y = 86.0
        if line == .above {
            sketch.put(Self.sentence, x: 46, y: 74, size: 10)
            y = 98
        }
        sketch.put(list.heading, x: 70, y: y, size: 12, bold: true)
        y += 20
        for (row, date) in zip(list.rows, list.dates) {
            switch place {
            case .right:
                sketch.put(row, x: 70, y: y, size: 10)
                sketch.put(date, x: 370, y: y, size: 10)
            case .under:
                sketch.put(row, x: 70, y: y, size: 10)
                y += 14
                sketch.put(date, x: 70, y: y, size: 10)
            case .left:
                sketch.put(date, x: 70, y: y, size: 10)
                sketch.put(row, x: 220, y: y, size: 10)
            }
            y += 16
        }
        if line == .below {
            sketch.put("Experience", x: 70, y: y + 14, size: 12, bold: true)
            sketch.put("Nurse, Northgate Hospital", x: 70, y: y + 34, size: 10)
            sketch.put(Self.sentence, x: 46, y: y + 48, size: 10)
        }
        return try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
    }

    @Test(
        "In a PDF table with a line across the page, a date alone beside each skill is no skill and stays visible",
        arguments: skills, [false, true]
    )
    func datesBesideSkillsInAPDFTable(list: DatedList, capitals: Bool) async throws {
        for dated in [list.withYears, list] {
            let dated = dated.cased(capitals: capitals)
            for (place, line) in Self.layouts {
                let result = try await importedPDF(dated, place: place, line: line)
                let shape = "\(dated.dates[0]) \(place) of the row, line \(line)"
                #expect(result.cv.skills.map(\.value) == dated.rows, "\(shape)")
                #expect(result.unplaced.map(\.text) == dated.visible, "\(shape)")
                #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
            }
        }
    }

    @Test(
        "In a PDF table with a line across the page, a date alone beside an interest is no interest and stays visible",
        arguments: interests, [false, true]
    )
    func datesBesideInterestsInAPDFTable(list: DatedList, capitals: Bool) async throws {
        for dated in [list.withYears, list] {
            let dated = dated.cased(capitals: capitals)
            for (place, line) in Self.layouts {
                let result = try await importedPDF(dated, place: place, line: line)
                let shape = "\(dated.dates[0]) \(place) of the row, line \(line)"
                #expect(result.cv.interests.map(\.value) == dated.rows, "\(shape)")
                #expect(result.unplaced.map(\.text) == dated.visible, "\(shape)")
                #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
            }
        }
    }

    // MARK: A pasted table or list

    /// How a pasted text puts a date beside its row.
    enum Pasted: String, CaseIterable, Sendable {
        case bar, tab, markdown, nextLine, comma

        func lines(_ list: DatedList) -> String {
            let rows = zip(list.rows, list.dates).map { row, date in
                switch self {
                case .bar: "\(row) | \(date)"
                case .tab: "\(row)\t\(date)"
                case .markdown: "| \(row) | \(date) |"
                case .nextLine: "\(row)\n\(date)"
                case .comma: "\(row), \(date)"
                }
            }
            return ([list.heading] + rows).joined(separator: "\n")
        }
    }

    private func importedText(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText("Anna Weber\nanna.weber@example.com\n\n" + text)
    }

    @Test(
        "In a pasted table or list, a date alone beside each skill is no skill and stays visible",
        arguments: skills, [false, true]
    )
    func datesBesideSkillsInPastedText(list: DatedList, capitals: Bool) throws {
        for dated in [list.withYears, list] {
            let dated = dated.cased(capitals: capitals)
            for pasted in Pasted.allCases {
                let result = try importedText(pasted.lines(dated))
                let shape = "\(dated.dates[0]) by \(pasted)"
                #expect(result.cv.skills.map(\.value) == dated.rows, "\(shape)")
                #expect(result.unplaced.map(\.text) == dated.visible, "\(shape)")
                #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
            }
        }
    }

    @Test(
        "In a pasted table or list, a date alone beside each interest is no interest and stays visible",
        arguments: interests, [false, true]
    )
    func datesBesideInterestsInPastedText(list: DatedList, capitals: Bool) throws {
        for dated in [list.withYears, list] {
            let dated = dated.cased(capitals: capitals)
            for pasted in Pasted.allCases {
                let result = try importedText(pasted.lines(dated))
                let shape = "\(dated.dates[0]) by \(pasted)"
                #expect(result.cv.interests.map(\.value) == dated.rows, "\(shape)")
                #expect(result.unplaced.map(\.text) == dated.visible, "\(shape)")
                #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
            }
        }
    }

    static let namesBeforeADate = [
        ("Skills", "Project Management: since 2019"), ("Kenntnisse", "Projektleitung: seit 2019"),
        ("Competenze", "Gestione progetti: dal 2019"), ("Compétences", "Gestion de projet : depuis 2019"),
        ("Habilidades", "Gestión de proyectos: 2019 – actualidad"), ("Competências", "Gestão de projetos: 03/2019"),
        ("Interests", "Hiking: 2019"), ("Interessi", "Escursionismo: marzo 2019"),
    ]

    @Test(
        "A value's name before a colon and a date alone is no group's label: the whole line stays visible",
        arguments: namesBeforeADate, [false, true]
    )
    func aNameBeforeAColonAndADate(row: (String, String), capitals: Bool) throws {
        let (heading, line) = row
        let cased = { (text: String) in capitals ? text.uppercased() : text }
        let result = try importedText(cased("\(heading)\nSwift, Kotlin\n\(line)"))
        let values = heading.hasPrefix("Interes") ? result.cv.interests.map(\.value) : result.cv.skills.map(\.value)
        #expect(values == [cased("Swift"), cased("Kotlin")])
        #expect(result.unplaced.map(\.text) == [cased(line)])
        #expect(result.leftOut.isEmpty, "\(result.leftOut.map(\.text))")
    }

    /// The list readers alone, without the sweep that shows the lines no reader took.
    private func readLists(_ text: String) -> Findings {
        let (document, sections) = pasted(text)
        var findings = Findings(document: document)
        for section in sections {
            switch section.kind {
            case .skills: ListReader.readSkills(section, into: &findings)
            case .interests: ListReader.readInterests(section, into: &findings)
            default: break
            }
        }
        return findings
    }

    @Test("The list readers show a date alone with its section themselves, not through the sweep after them")
    func theReadersShowTheDate() {
        for heading in ["Skills", "Interests"] {
            let found = readLists("\(heading)\nSwift | 2019\nKotlin | seit 2020")
            #expect(found.unplaced.map(\.text) == ["2019", "seit 2020"], "\(heading)")
            #expect(found.unplaced.map(\.heading) == [heading, heading], "\(heading)")
        }
    }

    // MARK: Guards: what stays as before

    @Test("A group's label before a list that holds a date alone is still left out; the date stays visible")
    func aGroupLabelBeforeADateStays() throws {
        let result = try importedText("Skills\nTools: Swift, Kotlin, 2019")
        #expect(result.cv.skills.map(\.value) == ["Swift", "Kotlin"])
        #expect(result.unplaced.map(\.text) == ["2019"])
        #expect(result.leftOut.map(\.text) == ["Tools"])
    }

    static let numberSkills = ["Python 3", "ISO 9001", "C++17", "Windows 11", "Office 365", "HTML5", "B2", "Level 3"]

    @Test(
        "A skill that holds a number stays a skill, in a pasted list and beside a skill in a PDF table",
        arguments: [false, true]
    )
    func skillsWithANumberStay(capitals: Bool) async throws {
        let skills = Self.numberSkills.map { capitals ? $0.uppercased() : $0 }
        let heading = capitals ? "SKILLS" : "Skills"
        let pasted = try importedText("\(heading)\n" + skills.joined(separator: ", "))
        #expect(pasted.cv.skills.map(\.value) == skills)
        #expect(pasted.unplaced.isEmpty)
        let rows = ["Project Management", "Data Analysis", "Team Leadership", "Budgeting", "Scheduling", "Reporting",
                    "Negotiation", "Coaching"].map { capitals ? $0.uppercased() : $0 }
        let table = DatedList(heading: heading, rows: rows, dates: skills)
        for place in [Place.right, .left] {
            let result = try await importedPDF(table, place: place, line: .above)
            let pairs = zip(rows, skills).flatMap { row, skill in place == .right ? [row, skill] : [skill, row] }
            #expect(result.cv.skills.map(\.value) == pairs, "\(place)")
            #expect(result.unplaced.isEmpty, "\(place)")
        }
    }

    @Test(
        "A year inside a skill's or an interest's own cell is not cut out: the cell stays one value",
        arguments: [
            ("Skills", ["Office 2019", "SQL Server 2019", "Windows 2000", "Visual Studio 2022", "AutoCAD 2024"], ", "),
            ("Kenntnisse", ["Office 2019", "SQL Server 2019", "Windows 2000"], " | "),
            ("Interests", ["Berlin Marathon 2019", "Tour de France 2023"], ", "),
        ]
    )
    func aYearInsideAValueStays(heading: String, items: [String], separator: String) throws {
        let result = try importedText("\(heading)\n" + items.joined(separator: separator))
        let values = heading == "Interests" ? result.cv.interests.map(\.value) : result.cv.skills.map(\.value)
        #expect(values == items)
        #expect(result.unplaced.isEmpty)
    }

    static let languages = [
        DatedList(heading: "Languages", rows: ["Italian (native)", "French (fluent)", "Spanish (basic)"],
                  dates: ["2019", "2020", "2021"]),
        DatedList(heading: "Sprachen",
                  rows: ["Italienisch (Muttersprache)", "Französisch (fließend)", "Spanisch (Grundkenntnisse)"],
                  dates: ["seit 2019", "seit 2020", "seit 2021"]),
        DatedList(heading: "Lingue", rows: ["Italiano (madrelingua)", "Francese (fluente)", "Spagnolo (base)"],
                  dates: ["(2019)", "(2020)", "(2021)"]),
        DatedList(heading: "Langues", rows: ["Italien (maternelle)", "Anglais (courant)", "Espagnol (notions)"],
                  dates: ["mars 2019", "mars 2020", "mars 2021"]),
        DatedList(heading: "Idiomas", rows: ["Italiano (nativo)", "Francés (fluido)", "Inglés (básico)"],
                  dates: ["2019 – actualidad", "2020 – actualidad", "2021 – actualidad"]),
        DatedList(heading: "Idiomas", rows: ["Italiano (nativo)", "Francês (fluente)", "Espanhol (básico)"],
                  dates: ["03/2019", "03/2020", "03/2021"]),
    ]

    @Test(
        "In a PDF table with a line across the page, a date alone beside each language is no language, as before",
        arguments: languages, [false, true]
    )
    func datesBesideLanguagesInAPDFTable(list: DatedList, capitals: Bool) async throws {
        let list = list.cased(capitals: capitals)
        for place in Place.allCases {
            for line in Line.allCases {
                let result = try await importedPDF(list, place: place, line: line)
                let names = result.cv.languages.map(\.name.value)
                #expect(names.count == list.rows.count, "\(place), line \(line): \(names)")
                #expect(!names.contains { $0.contains { $0.isNumber } }, "\(place), line \(line): \(names)")
                let lost = Coverage.describe(Coverage.lost(result))
                #expect(lost.isEmpty, "\(place), line \(line): \(lost)")
            }
        }
    }
}
