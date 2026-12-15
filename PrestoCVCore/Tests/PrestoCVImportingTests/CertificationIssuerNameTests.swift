import Foundation
import Testing
import PrestoCVDomain
@testable import PrestoCVImporting

/// A course on one line and, on the next, only the organisation that gave it and a year, with no lead such as "Issued
/// by" (#789): "First Aid at Work" over "Northgate Training Centre, 2023". The line joins the course only when the name
/// has a shape no course's name has (a legal form, a training centre's, a university's or a college's); any other such
/// line stays a certification of its own, which the person checks, since a course with its year reads the same ("Food
/// Hygiene, 2021"). A course's name with an organisation's or a school's word ("ITIL Foundation", "Summer School")
/// never joins: a merge would lose a certification without a word. Every value here is invented.
@Suite("Reading a certification's issuer and year on the line under it")
struct CertificationIssuerNameTests {

    private static let course = "First Aid at Work"

    private func read(_ lines: [String]) -> Findings {
        let (document, sections) = pasted((["Certifications"] + lines).joined(separator: "\n"))
        var findings = Findings(document: document)
        for section in sections where section.kind == .certifications {
            CertificationReader.read(section, into: &findings)
        }
        return findings
    }

    private func imported(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    /// The certifications the review list asks the person to check.
    private func checked(_ result: ImportResult) -> [ReviewItem] {
        result.reviewList.filter { item in
            if case .certification = item.field { return true }
            return false
        }
    }

    // MARK: The name of an organisation joins the course above

    /// A name for each legal form the reader knows, with and without its last dot, in the six languages, and a name of
    /// four words before its form, the most the reader takes.
    private static let legalNames = [
        "Harlow Fire Safety Services Ltd", "Northgate Ltd", "Northgate Ltd.", "Northgate Limited", "Northgate Inc",
        "Harlow Safety Inc.", "Northgate LLC", "Northgate LLP", "Brenner GmbH", "Lindenhof gGmbH", "Weber & Söhne KG",
        "Brenner OHG", "Brenner KGaA", "Rettungsdienst Nord e.V.", "Brenner GmbH & Co. KG", "Delta Servizi Srl",
        "Delta Servizi Srls", "Formazione Rossi S.r.l.", "Formazione Rossi S.r.l", "Formazione Rossi S.r.l.s.",
        "Aurora S.p.A.", "Rossi S.n.c.", "Rossi S.a.s.", "Formatec SARL", "Formatec S.A.R.L.", "Formatec SASU",
        "Formaciones Norte S.L.", "Formaciones Norte S.L.U.", "Alameda Formación S.A.", "Formar Lda",
        "Alvorada Formação Lda.", "Formar Ltda",
    ]

    /// A name for each training centre's words, at the start or at the end of the name.
    private static let centreNames = [
        "Northgate Training Centre", "Lakeside Training Center", "Bildungszentrum Nord", "Schulungszentrum Weserland",
        "Ausbildungszentrum Lindenau", "Weiterbildungszentrum Nordstadt", "Trainingszentrum Weser",
        "Nordstadt Bildungszentrum", "Centro di formazione Aurora", "Centro formazione Galvani",
        "Ente di formazione Aurora", "Centro de formación Alameda", "Centre de formation Belvédère",
        "Centro de formação Alvorada",
    ]

    /// A name for each shape of a university's or a college's name.
    private static let schoolNames = [
        "Riverside College", "Lakewood University", "University of Lakewood", "Universität Lindenau",
        "Technische Universität Lindenau", "Hochschule für Gesundheit", "Technische Hochschule Nordstadt",
        "Fachhochschule Weserland", "Hochschule für angewandte Wissenschaften", "Universität der Künste",
        "Hochschule des Nordens", "Università di Lindenau", "Politecnico di Aurora", "Universidad de Alameda",
        "Université du Littoral", "Université d'Avignon", "Universidade da Beira", "Universidade do Minho",
    ]

    @Test("A line with only an organisation's name and a year is the issuer and the year of the course above",
          arguments: legalNames + centreNames + schoolNames)
    func joins(name: String) throws {
        let found = read([Self.course, "\(name), 2023"])
        let certification = try #require(found.cv.certifications.first)
        #expect(found.cv.certifications.count == 1, "\(name)")
        #expect(certification.name.value == Self.course)
        #expect(certification.issuer?.value == name)
        #expect(certification.year?.value == 2023)
        #expect(certification.check == nil)
        #expect(found.unplaced.isEmpty)
        #expect(found.leftOut.isEmpty)
    }

    @Test("The name joins in capitals and in lower case too",
          arguments: ["NORTHGATE TRAINING CENTRE", "brenner gmbh", "UNIVERSIDAD DE ALAMEDA",
                      "hochschule für gesundheit"])
    func casings(name: String) {
        let found = read([Self.course, "\(name), 2021"])
        #expect(found.cv.certifications.map { $0.issuer?.value } == [name])
        #expect(found.cv.certifications.map { $0.year?.value } == [2021])
    }

    @Test("The year stands after any separator the reader cuts a line at, as a part of its own",
          arguments: [", 2023", " | 2023", " - 2023", " – 2023", "\t2023", ", 03/2023", ", March 2023"])
    func separators(year: String) {
        let found = read([Self.course, "Northgate Training Centre\(year)"])
        #expect(found.cv.certifications.count == 1, "\(year)")
        #expect(found.cv.certifications.first?.issuer?.value == "Northgate Training Centre")
        #expect(found.cv.certifications.first?.year?.value == 2023)
    }

    @Test("Each course takes the issuer line under it, and the course with no such line keeps none")
    func everyPair() {
        let found = read([
            Self.course, "Northgate Ltd, 2023", "Manual Handling", "Food Hygiene Level 2", "Riverside College, 2021",
        ])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, "Manual Handling", "Food Hygiene Level 2"])
        #expect(found.cv.certifications.map { $0.issuer?.value } == ["Northgate Ltd", nil, "Riverside College"])
        #expect(found.cv.certifications.map { $0.year?.value } == [2023, nil, 2021])
        #expect(found.cv.certifications.allSatisfy { $0.check == nil })
    }

    @Test("The issue's example: two courses, each with its issuer and year, and nothing to check")
    func issueExample() throws {
        let result = try imported("""
        Lena Marsh
        lena@example.org

        Certifications
        First Aid at Work
        Northgate Training Centre, 2023
        Food Hygiene Level 2
        Riverside College, 2021
        """)
        let certifications = result.cv.certifications
        #expect(certifications.map(\.name.value) == ["First Aid at Work", "Food Hygiene Level 2"])
        #expect(certifications.map { $0.issuer?.value } == ["Northgate Training Centre", "Riverside College"])
        #expect(certifications.map { $0.year?.value } == [2023, 2021])
        #expect(checked(result).isEmpty)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("In a PDF the issuer line joins the course above, at the course's edge or indented in a smaller size",
          arguments: [(0.0, 9.5), (12.0, 8.5)])
    func pdf(indent: Double, size: Double) async throws {
        var sketch = PageSketch()
        sketch.put("Lena Marsh", x: 46, y: 50, size: 20, bold: true)
        sketch.put("Certifications", x: 46, y: 130, size: 11, bold: true)
        sketch.put("First Aid at Work", x: 46, y: 150, size: 9.5)
        sketch.put("Northgate Ltd, 2023", x: 46 + indent, y: 164, size: size)
        sketch.put("Food Hygiene Level 2", x: 46, y: 178, size: 9.5)
        let reader = ScriptedPDFReader(layout: .pages([sketch.page]))
        let result = try await ImportCV(pdfReader: reader, limits: .standard).importPDF(Data([1]))
        #expect(result.cv.certifications.map(\.name.value) == ["First Aid at Work", "Food Hygiene Level 2"])
        #expect(result.cv.certifications.map { $0.issuer?.value } == ["Northgate Ltd", nil])
        #expect(result.cv.certifications.map { $0.year?.value } == [2023, nil])
    }

    // MARK: Any other such line stays a certification of its own, and the person checks it

    /// Lines with one name and one year whose name no shape tells from a course's: an online school, a body with no
    /// word of an organisation, a person, an academy, a hospital, a legal form that names a course's subject too, a
    /// school's word in a course's name, a function word beside a school's words, a link the reader does not take, a
    /// year with no separator or in brackets.
    private static let doubtfulLines = [
        "Coursera, 2023", "Red Cross, 2023", "Dr. James Carter, 2023", "E-Learning Academy, 2022",
        "Northgate Hospital, 2023", "Belvédère Formation SAS, 2023", "Groupe Belvédère, 2023",
        "Istituto Tecnico Galvani, 2023", "Lycée Belvédère, 2023", "Riverside College 2021", "Riverside College (2021)",
        "Summer School, 2019", "ITIL Foundation, 2021", "Leadership Academy, 2022", "Universidad de verano, 2019",
        "Université d'été, 2019", "Preparing for College, 2018", "Buchhaltung für die GmbH, 2020",
        "Running a Training Centre, 2020", "GmbH, 2021", "Training Centre, 2021", "University, 2021",
        "Alpha Beta Gamma Delta Epsilon Ltd, 2021",
        "University of the Arts, 2021", "Hochschule für die Wirtschaft, 2021", "Sommerkurs der Universität Lindenau, 2019",
        "Università dell'Insubria, 2021",
    ]

    @Test("A name and a year that no shape vouches for stay a certification of its own, which the person checks",
          arguments: doubtfulLines)
    func doubtful(line: String) throws {
        let found = read([Self.course, line])
        #expect(found.cv.certifications.count == 2, "\(line)")
        #expect(found.cv.certifications.first?.issuer == nil)
        #expect(found.cv.certifications.first?.year == nil)
        let second = try #require(found.cv.certifications.last)
        #expect(second.year != nil)
        #expect(second.check == .descriptionOrEntryUnsure, "\(line)")
    }

    @Test("Through the import, the line that may be the issuer is in the review list")
    func reviewList() throws {
        let result = try imported("Lena Marsh\nlena@example.org\n\nCertifications\nFirst Aid at Work\nCoursera, 2023\n")
        #expect(result.cv.certifications.map(\.name.value) == ["First Aid at Work", "Coursera"])
        #expect(checked(result).map(\.reason) == [.descriptionOrEntryUnsure])
        #expect(checked(result).map(\.text) == ["Coursera"])
    }

    // MARK: Guards: what stays as it was (green before and after the rule)

    /// Courses whose names hold an organisation's or a school's word, in the six languages.
    private static let courseNames = [
        "ITIL Foundation", "Summer School", "Leadership Academy", "AWS Academy Cloud Foundations",
        "Group Fitness Instructor", "Hotel Management Certificate", "Bar Exam", "Basics of PLC", "Programming in SAS",
        "Preparing for College", "Summer University", "Running a Limited Company", "Doctoral School", "Sommerakademie",
        "Universitätslehrgang Marketing", "Hochschuldidaktik", "Buchhaltung für die GmbH", "Gründung einer UG",
        "Robotik AG", "Scuola estiva di statistica", "Università estiva", "Officina di fotografia", "Université d'été",
        "École d'été de statistique", "Atelier cuisine", "Création d'entreprise SARL", "Universidad de verano",
        "Escuela de verano", "Taller de cocina", "Universidade de verão", "Oficina de fotografia",
    ]

    @Test("Under a bare course, a course named with an organisation's or a school's word stays a certification",
          arguments: courseNames)
    func courseUnderACourse(name: String) {
        let found = read([Self.course, "\(name), 2021", "Manual Handling, 2020"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, name, "Manual Handling"], "\(name)")
        #expect(found.cv.certifications.map { $0.issuer?.value } == [nil, nil, nil])
        #expect(found.cv.certifications.map { $0.year?.value } == [nil, 2021, 2020])
    }

    @Test("A list with one course and its year on each line stays one certification per line, with nothing to check",
          arguments: courseNames)
    func listWithYears(name: String) {
        let found = read(["\(Self.course), 2022", "\(name), 2021", "Manual Handling, 2020"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, name, "Manual Handling"], "\(name)")
        #expect(found.cv.certifications.map { $0.year?.value } == [2022, 2021, 2020])
        #expect(found.cv.certifications.allSatisfy { $0.check == nil })
    }

    /// The function words of the six languages: one before a legal form makes the name a course's, "Buchhaltung für die
    /// GmbH"; an elided one too, "Création d'entreprise SARL".
    private static let functionWords = [
        "a", "an", "the", "of", "for", "to", "in", "on", "at", "by", "with", "from", "and", "or", "your", "my", "our",
        "own", "der", "die", "das", "den", "dem", "des", "ein", "eine", "einer", "einem", "einen", "eines", "für",
        "von", "vom", "zu", "zur", "zum", "mit", "im", "am", "auf", "aus", "bei", "und", "oder", "ihre", "ihrer",
        "seine", "meine", "eigene", "eigenen", "il", "lo", "la", "i", "gli", "le", "un", "uno", "una", "di", "del",
        "dello", "della", "dei", "degli", "delle", "da", "dal", "dalla", "per", "nel", "nella", "con", "su", "al",
        "alla", "e", "ed", "o", "tua", "tuo", "propria", "proprio", "dell'Arte", "dall'Alto", "nell'Arte", "sull'Arte",
        "all'Arte", "el", "los", "las", "de", "para", "por", "en", "y", "u", "sus", "tu", "propia", "propio", "les",
        "l'Arte", "une", "du", "d'Arte", "pour", "par", "dans", "avec", "au", "aux", "et", "ou", "sa", "son", "ses",
        "votre", "propre", "os", "as", "um", "uma", "do", "dos", "no", "na", "em", "com", "sua", "seu",
    ]

    @Test("A function word among the other words keeps the name from joining the course above",
          arguments: functionWords)
    func functionWord(word: String) {
        let found = read([Self.course, "Northgate \(word) Ltd, 2023"])
        #expect(found.cv.certifications.count == 2, "\(word)")
        #expect(found.cv.certifications.first?.issuer == nil, "\(word)")
    }

    private static let seasons = [
        "Summer", "Winter", "Spring", "Autumn", "Sommer", "Frühling", "Herbst", "Estate", "Estiva", "Estivo", "Inverno",
        "Invernale", "Primavera", "Autunno", "Verano", "Invierno", "Otoño", "Été", "Hiver", "Printemps", "Automne",
        "Verão", "Outono",
    ]

    @Test("A season among the other words keeps a school's name from joining the course above", arguments: seasons)
    func season(word: String) {
        let found = read([Self.course, "\(word) College, 2019"])
        #expect(found.cv.certifications.count == 2, "\(word)")
        #expect(found.cv.certifications.first?.issuer == nil, "\(word)")
    }

    @Test("Under a course with an issuer or a year, an organisation's line stays a certification of its own, unchecked",
          arguments: ["First Aid at Work - Red Cross", "First Aid at Work, 2022"])
    func courseWithIssuerOrYear(title: String) {
        let found = read([title, "Northgate Training Centre, 2023"])
        #expect(found.cv.certifications.map(\.name.value) == ["First Aid at Work", "Northgate Training Centre"])
        #expect(found.cv.certifications.allSatisfy { $0.check == nil })
    }

    /// Lines that are not one name, then one year: the date first, a period, two dates, more than six words, a second
    /// part, an address.
    private static let otherLines = [
        "2023, Northgate Ltd", "Northgate Ltd, 2021 – 2023", "Northgate Ltd, 2021, 2023",
        "Northgate Regional Safety and Rescue Training Board, 2023", "Northgate Ltd, Lakewood, 2023",
        "Northgate Ltd, 2023 https://northgate.example/first-aid",
    ]

    @Test("A line that is not one name, then one year, stays as it reads, unchecked", arguments: otherLines)
    func otherShapes(line: String) {
        let found = read([Self.course, line])
        #expect(found.cv.certifications.count == 2, "\(line)")
        #expect(found.cv.certifications.first?.issuer == nil, "\(line)")
        #expect(found.cv.certifications.allSatisfy { $0.check == nil }, "\(line)")
    }

    @Test("A line under the course's description is not the course's issuer, and stays unchecked")
    func underADescription() {
        let description = "Covers resuscitation and the safe use of a defibrillator."
        let found = read([Self.course, description, "Northgate Ltd, 2023"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, "Northgate Ltd"])
        #expect(found.cv.certifications.first?.issuer == nil)
        #expect(found.cv.certifications.last?.check == nil)
    }
}
