import Testing
@testable import PrestoCVImporting

/// The studies of a person who left school (#299): the school-leaving title is the degree and the named school is
/// the school, whatever words the two share ("High School Diploma" at "Jefferson High School"), in every layout, and
/// a school named only by its kind or level ("High School", "Oberschule") gives way to the school a line names. The
/// person is invented; the schools and towns are invented or common public names.
@Suite("School-leaver studies: the qualification is the degree, the named school the school")
struct SchoolLeaverStudyTests {

    private func importText(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    private func cv(_ heading: String, _ lines: [String]) -> String {
        (["Anna Example", "anna@example.com", "", heading] + lines).joined(separator: "\n")
    }

    /// A study as the person wrote it, and the parts it must read as.
    fileprivate struct Study: CustomTestStringConvertible, Sendable {
        let heading: String
        let lines: [String]
        let degree: String?
        let school: String?
        var place: String?
        var details: [String] = []
        var testDescription: String { lines.joined(separator: " / ") }
    }

    /// The study read from the shape: one study, its parts as the shape says, nothing lost and nothing left aside.
    private func expectRead(_ shape: Study, isChecked: Bool? = nil) throws {
        let found = try importText(cv(shape.heading, shape.lines))
        let reading = found.cv.education.map {
            "\($0.degree?.value ?? "-") | \($0.school?.value ?? "-") | \($0.location?.value ?? "-")"
        }
        let study = try #require(found.cv.education.first, "\(found.unplaced.map(\.text))")
        #expect(found.cv.education.count == 1, "\(reading)")
        #expect(study.degree?.value == shape.degree, "\(reading)")
        #expect(study.school?.value == shape.school, "\(reading)")
        #expect(study.location?.value == shape.place, "\(reading)")
        #expect(study.details.map(\.value) == shape.details, "\(reading)")
        if let isChecked { #expect((study.check != nil) == isChecked, "\(String(describing: study.check))") }
        #expect(found.unplaced.isEmpty, "\(found.unplaced.map(\.text))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    // MARK: A school-leaving title that shares its words with the school

    /// The same study in each layout a CV gives it: the dates first or last, on a line of their own or beside the
    /// title, the title or the school first, all on one line.
    private static func layouts(title: String, school: String, town: String, period: String,
                                heading: String) -> [Study] {
        let schoolLine = "\(school), \(town)"
        return [
            [period, title, schoolLine], [period, schoolLine, title],
            [title, schoolLine, period], [schoolLine, title, period],
            ["\(period)  \(title)", schoolLine], ["\(title), \(school), \(town), \(period)"],
            ["\(period) | \(title) | \(schoolLine)"], [title, schoolLine],
        ].map { Study(heading: heading, lines: $0, degree: title, school: school, place: town) }
    }

    fileprivate static let titlesWithASchoolWord =
        layouts(title: "High School Diploma", school: "Jefferson High School", town: "Dallas, TX",
                period: "2014 – 2018", heading: "Education")
        + layouts(title: "Allgemeine Hochschulreife", school: "Goethe-Gymnasium", town: "Leipzig",
                  period: "2012 – 2015", heading: "Schulbildung")
        + [Study(heading: "Education", lines: ["High School Diploma", "High School, Wexby", "2014 – 2018"],
                 degree: "High School Diploma", school: "High School", place: "Wexby")]

    @Test("A school-leaving title that holds a school's word is the degree, and the named school is the school",
          arguments: titlesWithASchoolWord)
    fileprivate func titleWithASchoolWord(_ shape: Study) throws {
        try expectRead(shape)
    }

    /// Each school-leaving title the lists name, after its school and a town no list knows: the title is the degree,
    /// so the town is the place and not the degree by its order.
    private static let titleAndSchool: [(heading: String, title: String, school: String)] = [
        ("Ausbildung", "Allgemeine Hochschulreife", "Goethe-Gymnasium"),
        ("Ausbildung", "Fachhochschulreife", "Berufskolleg Mitte"),
        ("Education", "GCSE", "Oakwood Academy"),
        ("Education", "GCSEs", "Oakwood Academy"),
        ("Education", "A-Level", "Kingsway Sixth Form College"),
        ("Education", "A-Levels", "Kingsway Sixth Form College"),
        ("Education", "GED", "Wexby Adult School"),
        ("Formation", "Brevet des collèges", "Collège Jules Ferry"),
        ("Formação", "Ensino Médio completo", "Colégio Estadual Dom Pedro II"),
    ]

    fileprivate static let titlesAfterTheirSchool = titleAndSchool.map { study in
        Study(heading: study.heading, lines: ["2012 – 2015", "\(study.school), Wexby", study.title],
              degree: study.title, school: study.school, place: "Wexby")
    }

    @Test("A school-leaving title after its school and a town is the degree, and the town the place",
          arguments: titlesAfterTheirSchool)
    fileprivate func titleAfterItsSchool(_ shape: Study) throws {
        try expectRead(shape)
    }

    @Test("A school whose name ends in a school's word after a hyphen is the school", arguments: [
        Study(heading: "Schulbildung", lines: ["2005 – 2013", "Goethe-Gymnasium, Leipzig"], degree: nil,
              school: "Goethe-Gymnasium", place: "Leipzig"),
        Study(heading: "Ausbildung",
              lines: ["2015 – 2020", "Goethe-Universität Frankfurt", "Master of Science Informatik"],
              degree: "Master of Science Informatik", school: "Goethe-Universität Frankfurt"),
    ])
    fileprivate func hyphenatedSchool(_ shape: Study) throws {
        try expectRead(shape)
    }

    // MARK: A school named only by its kind or level

    @Test("A school named only by its kind or level, beside a named school, is the degree, or a detail beside a title",
          arguments: [
              Study(heading: "Education", lines: ["2010 – 2014", "High School", "Lincoln High School, Omaha, NE"],
                    degree: "High School", school: "Lincoln High School", place: "Omaha, NE"),
              Study(heading: "Education", lines: ["Lincoln High School, Omaha, NE", "High School", "2010 – 2014"],
                    degree: "High School", school: "Lincoln High School", place: "Omaha, NE"),
              Study(heading: "Education", lines: ["High School, Lincoln High School, Omaha, NE, 2010 – 2014"],
                    degree: "High School", school: "Lincoln High School", place: "Omaha, NE"),
              Study(heading: "Education", lines: ["2010 – 2013", "Junior High School", "Lincoln Junior High School"],
                    degree: "Junior High School", school: "Lincoln Junior High School"),
              Study(heading: "Education",
                    lines: ["2010 – 2014", "High School", "Lincoln High School", "High School Diploma"],
                    degree: "High School Diploma", school: "Lincoln High School", details: ["High School"]),
              Study(heading: "Schulbildung",
                    lines: ["2006 – 2012", "Realschule", "Realschule am Park, Erfurt", "Mittlere Reife"],
                    degree: "Mittlere Reife", school: "Realschule am Park", place: "Erfurt", details: ["Realschule"]),
          ])
    fileprivate func kindBesideANamedSchool(_ shape: Study) throws {
        try expectRead(shape, isChecked: false)
    }

    /// Each word of a level, in the kind it names beside a school of that kind with a name.
    @Test("A school named only by its level, beside a school of that level with a name, is the degree",
          arguments: [
        ("Education", "High School", "Lincoln High School"),
        ("Education", "Secondary School", "Oakwood Secondary School"),
        ("Education", "Middle School", "Lincoln Middle School"),
        ("Education", "Primary School", "St Mary's Primary School"),
        ("Education", "Elementary School", "Lincoln Elementary School"),
        ("Education", "Junior High School", "Lincoln Junior High School"),
        ("Education", "Senior High School", "Rizal Senior High School"),
        ("Istruzione", "Scuola superiore", "Liceo Scientifico Galileo Galilei"),
        ("Istruzione", "Scuola secondaria", "Istituto Comprensivo Dante Alighieri"),
        ("Formación", "Escuela secundaria", "Escuela Secundaria Benito Juárez"),
        ("Formación", "Colegio secundario", "Colegio Nacional de Buenos Aires"),
        ("Formation", "École secondaire", "École secondaire Jean Moulin"),
    ])
    func levelBesideItsNamedSchool(heading: String, level: String, school: String) throws {
        try expectRead(Study(heading: heading, lines: ["2008 – 2013", level, school], degree: level, school: school),
                       isChecked: false)
    }

    // MARK: Guards: what reads right today stays so

    @Test("A school named only by its kind or level, with no named school beside it, stays the school",
          arguments: [
        Study(heading: "Ausbildung", lines: ["2005 – 2013", "Gymnasium", "Abitur"], degree: "Abitur",
              school: "Gymnasium"),
        Study(heading: "Schulbildung", lines: ["2006 – 2012", "Realschule", "Mittlere Reife"], degree: "Mittlere Reife",
              school: "Realschule"),
        Study(heading: "Istruzione", lines: ["2010 – 2015", "Scuola superiore", "Diploma di maturità"],
              degree: "Diploma di maturità", school: "Scuola superiore"),
        Study(heading: "Education", lines: ["2010 – 2014", "High School"], degree: nil, school: "High School"),
        Study(heading: "Ausbildung", lines: ["2005 – 2013", "Gymnasium, Leipzig"], degree: nil, school: "Gymnasium",
              place: "Leipzig"),
    ])
    fileprivate func kindAlone(_ shape: Study) throws {
        try expectRead(shape, isChecked: false)
    }

    @Test("A school's name that opens with a school's word keeps the school, though a subject or a title follows it",
          arguments: [
              Study(heading: "Education", lines: ["2014 – 2018", "Bachelor of Science", "School of Computer Science"],
                    degree: "Bachelor of Science", school: "School of Computer Science"),
              Study(heading: "Istruzione",
                    lines: ["2012 – 2017", "Laurea magistrale in Ingegneria", "Facoltà di Ingegneria"],
                    degree: "Laurea magistrale in Ingegneria", school: "Facoltà di Ingegneria"),
              Study(heading: "Istruzione",
                    lines: ["2008 – 2013", "Diploma di ragioniere", "Istituto Tecnico Commerciale Luigi Einaudi"],
                    degree: "Diploma di ragioniere", school: "Istituto Tecnico Commerciale Luigi Einaudi"),
              Study(heading: "Education",
                    lines: ["Lakewood University School of Engineering", "Bachelor of Engineering", "2012 – 2016"],
                    degree: "Bachelor of Engineering", school: "Lakewood University School of Engineering"),
              Study(heading: "Ausbildung",
                    lines: ["2012 – 2016", "Bachelor of Engineering", "Hochschule für Technik und Wirtschaft"],
                    degree: "Bachelor of Engineering", school: "Hochschule für Technik und Wirtschaft"),
              Study(heading: "Ausbildung",
                    lines: ["2012 – 2016", "Diplom-Ingenieur Elektrotechnik", "Fachhochschule Erfurt"],
                    degree: "Diplom-Ingenieur Elektrotechnik", school: "Fachhochschule Erfurt"),
              Study(heading: "Formación",
                    lines: ["2014 – 2019", "Grado en Ingeniería Informática", "Escuela Técnica Superior de Ingeniería"],
                    degree: "Grado en Ingeniería Informática", school: "Escuela Técnica Superior de Ingeniería"),
              Study(heading: "Ausbildung", lines: ["2005 – 2013", "Gymnasium Musterstadt (Abitur)"], degree: nil,
                    school: "Gymnasium Musterstadt (Abitur)"),
          ])
    fileprivate func schoolWordOpensTheName(_ shape: Study) throws {
        try expectRead(shape)
    }

    @Test("A study line that opens with its subject stays the degree, though it names its school too")
    func subjectOpensTheLine() throws {
        let line = "Ingegneria Informatica presso il Politecnico di Milano"
        try expectRead(Study(heading: "Istruzione", lines: ["2012 – 2017", line], degree: line, school: nil))
    }

    @Test("A school-leaving title read right today stays so, in each language", arguments: [
        Study(heading: "Istruzione",
              lines: ["2010 – 2015", "Diploma di maturità scientifica", "Liceo Scientifico Galileo Galilei, Roma"],
              degree: "Diploma di maturità scientifica", school: "Liceo Scientifico Galileo Galilei", place: "Roma"),
        Study(heading: "Formation", lines: ["2012 – 2015", "Baccalauréat scientifique", "Lycée Victor Hugo, Lyon"],
              degree: "Baccalauréat scientifique", school: "Lycée Victor Hugo", place: "Lyon"),
        Study(heading: "Formación",
              lines: ["2013 – 2015", "Bachillerato de Ciencias", "IES Miguel de Cervantes, Madrid"],
              degree: "Bachillerato de Ciencias", school: "IES Miguel de Cervantes", place: "Madrid"),
        Study(heading: "Formação", lines: ["2012 – 2015", "Ensino Secundário", "Escola Secundária de Camões, Lisboa"],
              degree: "Ensino Secundário", school: "Escola Secundária de Camões", place: "Lisboa"),
        Study(heading: "Schulbildung", lines: ["2006 – 2012", "Mittlere Reife", "Realschule am Park, Erfurt"],
              degree: "Mittlere Reife", school: "Realschule am Park", place: "Erfurt"),
    ])
    fileprivate func titleReadToday(_ shape: Study) throws {
        try expectRead(shape)
    }

    // MARK: A study read by its words keeps the check where it is unsure

    /// A study whose title a comma cuts, as the person wrote it, and the school it must read.
    fileprivate struct CutTitle: CustomTestStringConvertible, Sendable {
        let heading: String
        let lines: [String]
        let school: String
        var testDescription: String { lines.joined(separator: " / ") }
    }

    /// A title a comma cuts, in each layout of the class, beside a town no list knows ("Leeds"), towns and a country
    /// the lists know: its last subjects find no part, so the study is flagged for the person, as it was when its
    /// title was read by its order, wherever its place is read from.
    fileprivate static let titlesCutAtAComma: [CutTitle] = ["Leeds", "London", "Manchester", "United Kingdom"]
        .flatMap { town in
            let title = "A-Levels in Mathematics, Physics and Chemistry"
            let school = "Kingsway Sixth Form College, \(town)"
            let period = "2016 – 2018"
            return [
                [period, title, school], [period, school, title], [title, school, period], [school, title, period],
                ["\(period)  \(title)", school], ["\(period)  \(school)", title], ["\(title), \(school), \(period)"],
                ["\(period) | \(title) | \(school)"], ["\(school) – \(title) (\(period))"],
            ].map { CutTitle(heading: "Education", lines: $0, school: "Kingsway Sixth Form College") }
        }

    /// A title a comma cuts in other forms: subjects after "mit", "with … in", "em", a colon or two commas, subjects
    /// that hold a degree's word ("Maths and Science"), and a school with no place, where the subjects take the place.
    fileprivate static let titlesCutInOtherForms: [CutTitle] = [
        ("Ausbildung", "Abitur mit Leistungskursen Mathematik, Physik und Chemie", "Goethe-Gymnasium", "Leipzig"),
        ("Ausbildung", "Allgemeine Hochschulreife mit Mathematik, Physik und Chemie", "Goethe-Gymnasium", "Berlin"),
        ("Education", "High School Diploma with Honors in Math, Physics and Chemistry", "Jefferson High School",
         "Boston"),
        ("Formação", "Ensino Médio em Matemática, Física e Química", "Colégio Estadual Dom Pedro II", "Lisboa"),
        ("Education", "A-Levels in Mathematics, Physics, Chemistry", "Kingsway Sixth Form College", "London"),
        ("Education", "A-Levels: Mathematics, Physics, Chemistry", "Kingsway Sixth Form College", "London"),
        ("Education", "GCSEs in English, Maths and Science", "Oakwood Academy", "Manchester"),
        ("Education", "High School Diploma with Honors in Math, Physics and Chemistry", "Jefferson High School", nil),
        ("Ausbildung", "Abitur mit Leistungskursen Mathematik, Physik und Chemie", "Goethe-Gymnasium", nil),
    ].flatMap { (heading: String, title: String, school: String, town: String?) in
        let line = town.map { "\(school), \($0)" } ?? school
        let period = "2014 – 2018"
        return [[period, title, line], [line, title, period], ["\(title), \(line), \(period)"]]
            .map { CutTitle(heading: heading, lines: $0, school: school) }
    }

    /// A title a comma cuts on one line with its school and a place, or before a place with its school on a line of
    /// its own: a region or a country groups the cut subjects with it into the place ("Physics and Chemistry, Ohio",
    /// "Physics, Ohio"), a town leaves them in the details or a place word makes them the place ("Physics in London"),
    /// and the study keeps its check each way, a space before the comma too.
    fileprivate static let titlesCutBeforeAPlace: [CutTitle] = [
        ("Jefferson High School", ["2016 – 2018",
            "Jefferson High School, High School Diploma in Mathematics, Physics and Chemistry, Ohio"]),
        ("Jefferson High School",
         ["Jefferson High School, High School Diploma in Mathematics, Physics and Chemistry, Ohio, 2016 – 2018"]),
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry, United Kingdom"]),
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry, London"]),
        ("Goethe-Gymnasium", ["2012 – 2015", "Goethe-Gymnasium, Abitur mit Mathematik, Physik und Chemie, Sachsen"]),
        ("Kingsway Sixth Form College",
         ["2016 – 2018", "A-Levels in Mathematics, Physics and Chemistry, Ohio", "Kingsway Sixth Form College"]),
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "A-Levels in Mathematics, Physics and Chemistry, United Kingdom", "Kingsway Sixth Form College"]),
        ("Jefferson High School",
         ["2016 – 2018", "High School Diploma in Mathematics, Physics and Chemistry, Jefferson High School, Ohio"]),
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "A-Levels in Mathematics, Physics and Chemistry, Kingsway Sixth Form College, United Kingdom"]),
        ("Kingsway Sixth Form College",
         ["2016 – 2018", "A-Levels in Mathematics, Physics in London", "Kingsway Sixth Form College"]),
        ("Kingsway Sixth Form College",
         ["2016 – 2018", "Kingsway Sixth Form College, A-Levels in Mathematics, Physics, Ohio"]),
        ("Jefferson High School",
         ["2016 – 2018", "Jefferson High School, High School Diploma in Mathematics, Physics, TX"]),
        ("Kingsway Sixth Form College", ["2016 – 2018", "A-Levels in Mathematics , Physics and Chemistry",
                                         "Kingsway Sixth Form College, London"]),
    ].map { CutTitle(heading: "Education", lines: $0.1, school: $0.0) }

    /// A title a comma cuts before subjects that a mode of work or a postal code ends: the subjects with it are no
    /// place's name ("Physics and Chemistry via Remote Learning"), and the study keeps its check.
    fileprivate static let titlesCutBeforeAModeOfWork: [CutTitle] = [
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry via Remote Learning"]),
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "A-Levels in Mathematics, Physics and Chemistry via Remote Learning", "Kingsway Sixth Form College"]),
        ("Kingsway Sixth Form College",
         ["2016 – 2018", "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry Remote"]),
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry in Hybrid Learning"]),
        ("Kingsway Sixth Form College",
         ["2016 – 2018", "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry Online"]),
        ("Kingsway Sixth Form College", ["2016 – 2018",
            "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry by Distance Learning"]),
        ("Lycée Victor Hugo",
         ["2014 – 2018", "Lycée Victor Hugo, Baccalauréat en Mathématiques, Physique et Chimie à distance"]),
        ("Goethe-Gymnasium",
         ["2012 – 2015", "Goethe-Gymnasium, Abitur mit Mathematik, Physik und Chemie im Homeoffice"]),
        ("Kingsway Sixth Form College",
         ["2016 – 2018", "Kingsway Sixth Form College, A-Levels in Mathematics, Physics and Chemistry 10115 Berlin"]),
    ].map { CutTitle(heading: "Education", lines: $0.1, school: $0.0) }

    @Test("A study whose title a comma cuts stays flagged, whether the lists know its place or not",
          arguments: titlesCutAtAComma + titlesCutInOtherForms + titlesCutBeforeAPlace + titlesCutBeforeAModeOfWork)
    fileprivate func titleCutAtAComma(_ shape: CutTitle) throws {
        let found = try importText(cv(shape.heading, shape.lines))
        let study = try #require(found.cv.education.first)
        #expect(found.cv.education.count == 1)
        #expect(study.school?.value == shape.school)
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.check))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    @Test("A study without dates that takes the next one's title or school stays flagged", arguments: [
        ["Ensino Secundário", "Escola Secundária de Camões, Lisboa", "Ensino Médio completo",
         "Colégio Estadual Dom Pedro II, Curitiba"],
        ["Escola Secundária de Camões, Lisboa", "Ensino Secundário", "Colégio Estadual Dom Pedro II, Curitiba",
         "Ensino Médio completo"],
        ["Goethe-Gymnasium, Leipzig", "Allgemeine Hochschulreife", "Realschule am Park, Erfurt", "Mittlere Reife"],
        ["High School Diploma", "Jefferson High School, Dallas, TX", "GCSEs", "Oakwood Academy, Bristol"],
        ["Jefferson High School, Dallas, TX", "High School Diploma", "Oakwood Academy, Bristol", "GCSEs"],
    ])
    func undatedStudyHoldingTheNext(lines: [String]) throws {
        let found = try importText(cv("Education", lines))
        let study = try #require(found.cv.education.first)
        #expect(!study.details.isEmpty, "\(study.details.map(\.value))")
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.check))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    @Test("A study whose country no list knows stays flagged, its parts read by their words")
    func countryNoListKnows() throws {
        let line = "09/2013 - 05/2017, Oberschule, Zweites Gymnasium Maribor, Maribor, Slowenien"
        let found = try importText(cv("Ausbildung", [line]))
        let study = try #require(found.cv.education.first)
        #expect(study.degree?.value == "Oberschule" && study.school?.value == "Zweites Gymnasium Maribor")
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.check))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    @Test("A study read right is not flagged for a line of its own, a degree word in a detail, a place or a date",
          arguments: [
              Study(heading: "Education",
                    lines: ["2016 – 2018", "Diploma, Northgate School, Leeds", "Maths and science"],
                    degree: "Diploma", school: "Northgate School", place: "Leeds", details: ["Maths and science"]),
              Study(heading: "Education",
                    lines: ["2013 – 2016", "Certificate, Verdi College, Leeds", "Evening classes"],
                    degree: "Certificate", school: "Verdi College", place: "Leeds", details: ["Evening classes"]),
              Study(heading: "Education",
                    lines: ["2014 – 2018", "Bachelor of Science, Lakewood University, Wexby", "Graduated with honours"],
                    degree: "Bachelor of Science", school: "Lakewood University", place: "Wexby",
                    details: ["Graduated with honours"]),
              Study(heading: "Education", lines: ["2014 – 2018", "Bachelor of Science", "Lakewood University, Wexby"],
                    degree: "Bachelor of Science", school: "Lakewood University", place: "Wexby"),
              Study(heading: "Ausbildung",
                    lines: ["2015 – 2018", "Ausbildung Elektroniker", "Berufsschule Erfurt",
                            "Praktische Ausbildung im Betrieb."],
                    degree: "Ausbildung Elektroniker", school: "Berufsschule Erfurt",
                    details: ["Praktische Ausbildung im Betrieb."]),
              Study(heading: "Education",
                    lines: ["2016 – 2018", "Kingsway Sixth Form College, A-Levels, United Kingdom"],
                    degree: "A-Levels", school: "Kingsway Sixth Form College", place: "United Kingdom"),
              Study(heading: "Education",
                    lines: ["2014 – 2018", "Bachelor of Science", "First Class Honours", "Lakewood University, London"],
                    degree: "Bachelor of Science", school: "Lakewood University", place: "London",
                    details: ["First Class Honours"]),
              Study(heading: "Education",
                    lines: ["Bachelor of Science, 2014 – 2018, First Class Honours", "Lakewood University, London"],
                    degree: "Bachelor of Science", school: "Lakewood University", place: "London",
                    details: ["First Class Honours"]),
          ])
    fileprivate func studyReadRightIsNotFlagged(_ shape: Study) throws {
        try expectRead(shape, isChecked: false)
    }

    /// A study the new words read right keeps the check the reading before them gave its lines, where a part was read
    /// by its order: no check is lost against that reading, though the parts now stand right.
    @Test("A study read right keeps the check the reading before the school-leaving titles gives its lines",
          arguments: [
              Study(heading: "Education", lines: ["2016 – 2018", "A-Levels, London", "Kingsway Sixth Form College"],
                    degree: "A-Levels", school: "Kingsway Sixth Form College", place: "London"),
              Study(heading: "Education", lines: ["Kingsway Sixth Form College, A-Levels, 2016 – 2018"],
                    degree: "A-Levels", school: "Kingsway Sixth Form College"),
              Study(heading: "Education", lines: ["2016 – 2018", "Kingsway Sixth Form College, A-Levels, London"],
                    degree: "A-Levels", school: "Kingsway Sixth Form College", place: "London"),
              Study(heading: "Ausbildung",
                    lines: ["2012 – 2015", "Allgemeine Hochschulreife, Sachsen", "Goethe-Gymnasium"],
                    degree: "Allgemeine Hochschulreife", school: "Goethe-Gymnasium", place: "Sachsen"),
              Study(heading: "Ausbildung", lines: ["Oberschule, Goethe-Gymnasium", "2018"], degree: "Oberschule",
                    school: "Goethe-Gymnasium"),
              Study(heading: "Education", lines: ["2010 – 2014", "High School", "Lincoln High School, Wexby"],
                    degree: "High School", school: "Lincoln High School", place: "Wexby"),
              Study(heading: "Education", lines: ["2010 – 2014", "High School Diploma", "Jefferson High School, Wexby"],
                    degree: "High School Diploma", school: "Jefferson High School", place: "Wexby"),
          ])
    fileprivate func studyKeepsTheEarlierCheck(_ shape: Study) throws {
        try expectRead(shape, isChecked: true)
    }

    /// The new reading's own check stands too: the reading before the school-leaving titles marks each part by its
    /// words ("Allgemeine Hochschulreife" as the school), while the new one leaves the school to the order.
    @Test("A study whose school the new words leave to the order stays flagged")
    func schoolLeftToTheOrderStaysFlagged() throws {
        try expectRead(Study(heading: "Ausbildung",
                             lines: ["2005 – 2013", "Abitur", "Allgemeine Hochschulreife", "Bertha von Suttner"],
                             degree: "Abitur", school: "Bertha von Suttner", details: ["Allgemeine Hochschulreife"]),
                       isChecked: true)
    }

    /// Where the reading before the school-leaving titles found the start of each study doubtful, the studies keep that
    /// check, though the school's hyphenated name now parts their lines right.
    @Test("A study keeps the doubtful start the reading before the school-leaving titles found")
    func studyKeepsTheEarlierDoubtfulStart() throws {
        let found = try importText(cv("Ausbildung", ["", "Schulischer Bildungsweg", "", "2000 – 2004", "",
            "Grundschule am Waldrand", "", "2004 – 2012", "", "Albert-Einstein-Gymnasium, Musterstadt, Abitur"]))
        let reading = found.cv.education.map { "\($0.degree?.value ?? "-") | \($0.school?.value ?? "-")" }
        #expect(reading == ["- | Grundschule am Waldrand", "Abitur | Albert-Einstein-Gymnasium"])
        #expect(found.cv.education.map(\.check) == [.entryBoundsUnsure, .entryBoundsUnsure], "\(reading)")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    /// The safe way to fail: a comma after the degree may cut it, so what follows the comma must be, whole, the school,
    /// a date or a single place a list knows by name, or the study is checked, though a grade, honours, a state, a mode
    /// of work or a postal code read right.
    @Test("A study read right keeps a check where its degree's comma is followed by no school, date or place",
          arguments: [
              Study(heading: "Istruzione",
                    lines: ["2008 – 2013", "Diploma di Perito Elettrotecnico, voto 100/100",
                            "Istituto Tecnico Industriale Aldini Valeriani, Bologna"],
                    degree: "Diploma di Perito Elettrotecnico", school: "Istituto Tecnico Industriale Aldini Valeriani",
                    place: "Bologna", details: ["voto 100/100"]),
              Study(heading: "Ausbildung", lines: ["2005 – 2013", "Abitur, Note 1,3", "Goethe-Gymnasium, Leipzig"],
                    degree: "Abitur", school: "Goethe-Gymnasium", place: "Leipzig", details: ["Note 1,3"]),
              Study(heading: "Education",
                    lines: ["2014 – 2018", "BSc in Physics, First Class Honours", "Lakewood University, London"],
                    degree: "BSc in Physics", school: "Lakewood University", place: "London",
                    details: ["First Class Honours"]),
              Study(heading: "Education", lines: ["2016 – 2018", "Kingsway Sixth Form College, A-Levels, Ohio"],
                    degree: "A-Levels", school: "Kingsway Sixth Form College", place: "Ohio"),
              Study(heading: "Education", lines: ["2016 – 2018", "A-Levels, Remote", "Kingsway Sixth Form College"],
                    degree: "A-Levels", school: "Kingsway Sixth Form College", place: "Remote"),
              Study(heading: "Ausbildung", lines: ["2012 – 2015", "Abitur, 04109 Leipzig", "Goethe-Gymnasium"],
                    degree: "Abitur", school: "Goethe-Gymnasium", place: "04109 Leipzig"),
          ])
    fileprivate func studyReadRightWithAPartAfterItsDegree(_ shape: Study) throws {
        try expectRead(shape, isChecked: true)
    }

    /// A study as the person wrote it, and the degree it reads.
    fileprivate struct ReadDegree: CustomTestStringConvertible, Sendable {
        let heading: String
        let lines: [String]
        let degree: String
        var testDescription: String { lines.joined(separator: " / ") }
    }

    private static let optionAtALiceo =
        "Diploma di liceo scientifico, opzione scienze applicate presso il Liceo Scientifico Galileo Galilei"
    private static let subjectsAtALiceo =
        "Diploma di maturità in Matematica, Fisica e Chimica presso il Liceo Scientifico Galileo Galilei (2014 – 2018)"

    /// A title a comma cuts before subjects or a grade that a connector joins to the school's name: the school's part
    /// holds them before its name ("Physics and Chemistry at Lakewood University"), so it is not, whole, the school,
    /// and the study keeps its check, in each language (#763). Its parts stay as they are read.
    fileprivate static let titlesCutBeforeAJoinedSchool: [ReadDegree] = cutBeforeAJoinedSchool
        .map { ReadDegree(heading: $0.0, lines: $0.1, degree: $0.2) }

    private static let cutBeforeAJoinedSchool: [(String, [String], String)] = [
        ("Education", ["2014 – 2018", "BSc in Mathematics, Physics and Chemistry at Lakewood University"],
         "BSc in Mathematics"),
        ("Education", ["High School Diploma in Mathematics, Physics and Chemistry at Jefferson High School",
                       "2014 – 2018"], "High School Diploma in Mathematics"),
        ("Education", ["2014 – 2018  Diploma in Mathematics, Physics and Chemistry at Northgate School"],
         "Diploma in Mathematics"),
        ("Education", ["2014 – 2018", "BSc in Physics, Honours at Lakewood University"], "BSc in Physics"),
        ("Education", ["2014 – 2018", "BSc in Mathematics, Physics and Chemistry Lakewood University"],
         "BSc in Mathematics"),
        ("Ausbildung", ["2014 – 2018", "Abitur in Mathematik, Physik und Chemie an der Goethe-Schule"],
         "Abitur in Mathematik"),
        ("Ausbildung", ["Bachelor in Mathematik, Physik und Chemie an der Universität Leipzig, 2014 – 2018"],
         "Bachelor in Mathematik"),
        ("Ausbildung", ["2014 – 2018", "Bachelor in Informatik, mit Auszeichnung an der Universität Leipzig"],
         "Bachelor in Informatik"),
        ("Istruzione", ["2014 – 2018", optionAtALiceo], "Diploma di liceo scientifico"),
        ("Istruzione", [subjectsAtALiceo], "Diploma di maturità in Matematica"),
        ("Istruzione", ["2014 – 2018", "Laurea in Ingegneria, 110/110 presso il Politecnico di Milano"],
         "Laurea in Ingegneria"),
        ("Formation", ["2014 – 2018", "Baccalauréat en Mathématiques, Physique et Chimie au Lycée Victor Hugo"],
         "Baccalauréat en Mathématiques"),
        ("Formation", ["2014 – 2018", "Baccalauréat S, mention Bien au Lycée Victor Hugo"], "Baccalauréat S"),
        ("Formación", ["2014 – 2018", "Bachillerato en Matemáticas, Física y Química en el IES Miguel de Cervantes"],
         "Bachillerato en Matemáticas"),
        ("Formación", ["Grado en Matemáticas, Física y Química en la Universidad de Sevilla", "2014 – 2018"],
         "Grado en Matemáticas"),
        ("Formação", ["2014 – 2018", "Licenciatura em Matemática, Física e Química na Universidade de Coimbra"],
         "Licenciatura em Matemática"),
    ]

    @Test("A title a comma cuts before the school a connector joins stays flagged, in each language",
          arguments: titlesCutBeforeAJoinedSchool)
    fileprivate func titleCutBeforeAJoinedSchool(_ shape: ReadDegree) throws {
        let found = try importText(cv(shape.heading, shape.lines))
        let study = try #require(found.cv.education.first)
        #expect(found.cv.education.count == 1)
        #expect(study.degree?.value == shape.degree)
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.school?.value))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    /// What follows the title's comma is, whole, the school, in a shape that holds no subject cut off the title: its
    /// school word first, anything after it ("University of Texas at Austin", "Università degli Studi di Bologna"), or
    /// one or two words of a name before it and the words of its level ("Lakewood University", "Freie Universität
    /// Berlin", "Jefferson High School"). The study reads right and is not flagged.
    @Test("A study read right with only its school after the title's comma is not flagged",
          arguments: [
              Study(heading: "Education", lines: ["2014 – 2018", "BSc in Physics, Lakewood University, London"],
                    degree: "BSc in Physics", school: "Lakewood University", place: "London"),
              Study(heading: "Education", lines: ["2014 – 2018", "Bachelor of Science, University of Texas at Austin"],
                    degree: "Bachelor of Science", school: "University of Texas at Austin"),
              Study(heading: "Education",
                    lines: ["2014 – 2018", "Bachelor of Science, School of Engineering at Lakewood University"],
                    degree: "Bachelor of Science", school: "School of Engineering at Lakewood University"),
              Study(heading: "Education", lines: ["2014 – 2018", "BSc Computer Science, Stanford University"],
                    degree: "BSc Computer Science", school: "Stanford University"),
              Study(heading: "Education", lines: ["2014 – 2018", "MSc in Physics, Imperial College London"],
                    degree: "MSc in Physics", school: "Imperial College London"),
              Study(heading: "Ausbildung", lines: ["2014 – 2018", "Bachelor in Informatik, Freie Universität Berlin"],
                    degree: "Bachelor in Informatik", school: "Freie Universität Berlin"),
              Study(heading: "Education", lines: ["2014 – 2018", "MSc in Public Health, Johns Hopkins University"],
                    degree: "MSc in Public Health", school: "Johns Hopkins University"),
              Study(heading: "Education", lines: ["2014 – 2018", "High School Diploma, Jefferson High School"],
                    degree: "High School Diploma", school: "Jefferson High School"),
              Study(heading: "Istruzione",
                    lines: ["2014 – 2018", "Laurea in Economia, Università degli Studi di Bologna"],
                    degree: "Laurea in Economia", school: "Università degli Studi di Bologna"),
              Study(heading: "Istruzione",
                    lines: ["2010 – 2015", "Maturità scientifica, Liceo Scientifico Galileo Galilei, Roma"],
                    degree: "Maturità scientifica", school: "Liceo Scientifico Galileo Galilei", place: "Roma"),
              Study(heading: "Ausbildung", lines: ["2006 – 2012", "Mittlere Reife, Realschule am Park, Erfurt"],
                    degree: "Mittlere Reife", school: "Realschule am Park", place: "Erfurt"),
              Study(heading: "Formation", lines: ["2012 – 2015", "Licence en Droit, Université Lumière Lyon 2"],
                    degree: "Licence en Droit", school: "Université Lumière Lyon 2"),
              Study(heading: "Formation", lines: ["2012 – 2015", "Master, Sorbonne Université"],
                    degree: "Master", school: "Sorbonne Université"),
              Study(heading: "Formación", lines: ["2013 – 2015", "Bachillerato, IES Miguel de Cervantes, Madrid"],
                    degree: "Bachillerato", school: "IES Miguel de Cervantes", place: "Madrid"),
          ])
    fileprivate func schoolAfterTheTitlesComma(_ shape: Study) throws {
        try expectRead(shape, isChecked: false)
    }

    /// Only a part read as the school spares the study its check: a school's level after the degree's comma, beside
    /// the named school, is a detail shaped as a school's name ("High School"), and the study keeps its check.
    @Test("A school's level after the degree's comma, beside its named school, keeps the study's check", arguments: [
        Study(heading: "Education", lines: ["2010 – 2014", "Diploma, High School, Lincoln High School"],
              degree: "Diploma", school: "Lincoln High School", details: ["High School"]),
        Study(heading: "Education", lines: ["2010 – 2014", "Diploma, High School", "Lincoln High School, Wexby"],
              degree: "Diploma", school: "Lincoln High School", place: "Wexby", details: ["High School"]),
        Study(heading: "Istruzione", lines: ["2010 – 2014", "Diploma di maturità, Scuola Superiore, Liceo Galilei"],
              degree: "Diploma di maturità", school: "Liceo Galilei", details: ["Scuola Superiore"]),
    ])
    fileprivate func levelAfterTheDegreesComma(_ shape: Study) throws {
        try expectRead(shape, isChecked: true)
    }

    /// The same cut titles in capitals, in Title Case and in lower case: a CV often writes its lines so, and a capital
    /// is no sign of a name. A connector, a word or a mark that joins subjects, a word that introduces subjects or a
    /// grade, or a word in lower case, before the school's word keeps the check in any case (#763).
    fileprivate static let titlesCutBeforeAJoinedSchoolInAnyCase: [ReadDegree] = cutBeforeAJoinedSchoolInAnyCase
        .map { ReadDegree(heading: $0.0, lines: ["2014 – 2018", $0.1], degree: $0.2) }

    private static let cutBeforeAJoinedSchoolInAnyCase: [(String, String, String)] = [
        ("Education", "BSc in Mathematics, PHYSICS AND CHEMISTRY AT LAKEWOOD UNIVERSITY", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics And Chemistry At Lakewood University", "BSc in Mathematics"),
        ("Education", "bsc in mathematics, physics and chemistry at lakewood university", "bsc in mathematics"),
        ("Ausbildung", "Abitur, MATHEMATIK UND PHYSIK AM GOETHE-GYMNASIUM", "Abitur"),
        ("Ausbildung", "Abitur, Mathematik Und Physik Am Goethe-Gymnasium", "Abitur"),
        ("Ausbildung", "abitur, mathematik und physik am goethe-gymnasium", "abitur"),
        ("Istruzione", "Maturità scientifica, INDIRIZZO INFORMATICO PRESSO LICEO GALILEI", "Maturità scientifica"),
        ("Istruzione", "Maturità scientifica, Indirizzo Informatico Presso Liceo Galilei", "Maturità scientifica"),
        ("Istruzione", "maturità scientifica, indirizzo informatico presso liceo galilei", "maturità scientifica"),
        ("Formation", "Baccalauréat S, MENTION BIEN AU LYCÉE VICTOR HUGO", "Baccalauréat S"),
        ("Formation", "Baccalauréat S, Mention Bien Au Lycée Victor Hugo", "Baccalauréat S"),
        ("Formation", "baccalauréat s, mention bien au lycée victor hugo", "baccalauréat s"),
        ("Formación", "Bachillerato, CIENCIAS Y TECNOLOGÍA EN EL IES CERVANTES", "Bachillerato"),
        ("Formación", "Bachillerato, Ciencias Y Tecnología En El IES Cervantes", "Bachillerato"),
        ("Formación", "bachillerato, ciencias y tecnología en el ies cervantes", "bachillerato"),
        ("Education", "BSc in Physics, HONOURS AT LAKEWOOD UNIVERSITY", "BSc in Physics"),
        ("Education", "BSc in Mathematics, Grade A Lakewood University", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics & Chemistry Lakewood University", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, PHYSICS/CHEMISTRY LAKEWOOD UNIVERSITY", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics + Chemistry Lakewood University", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, PHYSICS,CHEMISTRY LAKEWOOD UNIVERSITY", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, GRADE 1 LAKEWOOD UNIVERSITY", "BSc in Mathematics"),
        ("Ausbildung", "Bachelor in Informatik, MIT AUSZEICHNUNG AN DER UNIVERSITÄT LEIPZIG", "Bachelor in Informatik"),
        ("Istruzione", "Laurea in Ingegneria, VOTO 110/110 PRESSO IL POLITECNICO DI MILANO", "Laurea in Ingegneria"),
        ("Formation", "Licence, Mathématiques Chez Université Lumière", "Licence"),
        ("Formación", "Grado, MATEMÁTICAS CON FÍSICA EN LA UNIVERSIDAD DE SEVILLA", "Grado"),
        ("Formação", "Licenciatura em Matemática, FÍSICA E QUÍMICA NA UNIVERSIDADE DE COIMBRA",
         "Licenciatura em Matemática"),
        ("Formación", "Bachillerato, Asignaturas Matemáticas Física IES Cervantes", "Bachillerato"),
        ("Education", "BSc in Mathematics, physics Lakewood University", "BSc in Mathematics"),
    ]

    @Test("A title a comma cuts before the school a connector joins stays flagged, whatever its case",
          arguments: titlesCutBeforeAJoinedSchoolInAnyCase)
    fileprivate func titleCutBeforeAJoinedSchoolInAnyCase(_ shape: ReadDegree) throws {
        let found = try importText(cv(shape.heading, shape.lines))
        let study = try #require(found.cv.education.first)
        #expect(found.cv.education.count == 1)
        #expect(study.degree?.value == shape.degree)
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.school?.value))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    /// A school's name in capitals or Title Case after the title's comma, with a connector or a mark only after its
    /// school word ("UNIVERSITY OF TEXAS AT AUSTIN", "School of Engineering & Applied Science"), or a single word of a
    /// name before it ("STANFORD UNIVERSITY"), is the school whole: the study reads right and gains no check.
    @Test("A study read right with only its school after the title's comma is not flagged, in capitals or Title Case",
          arguments: [
              Study(heading: "Education", lines: ["2014 – 2018", "BSC COMPUTER SCIENCE, UNIVERSITY OF TEXAS AT AUSTIN"],
                    degree: "BSC COMPUTER SCIENCE", school: "UNIVERSITY OF TEXAS AT AUSTIN"),
              Study(heading: "Education",
                    lines: ["2014 – 2018", "Bachelor Of Science, School Of Engineering At Lakewood University"],
                    degree: "Bachelor Of Science", school: "School Of Engineering At Lakewood University"),
              Study(heading: "Education", lines: ["2014 – 2018", "BSC COMPUTER SCIENCE, STANFORD UNIVERSITY"],
                    degree: "BSC COMPUTER SCIENCE", school: "STANFORD UNIVERSITY"),
              Study(heading: "Istruzione", lines: ["2014 – 2018", "LAUREA IN ECONOMIA, UNIVERSITÀ DI BOLOGNA"],
                    degree: "LAUREA IN ECONOMIA", school: "UNIVERSITÀ DI BOLOGNA"),
              Study(heading: "Istruzione",
                    lines: ["2014 – 2018", "Laurea In Economia, Università Degli Studi Di Bologna"],
                    degree: "Laurea In Economia", school: "Università Degli Studi Di Bologna"),
              Study(heading: "Ausbildung", lines: ["2006 – 2012", "MITTLERE REIFE, REALSCHULE AM PARK, ERFURT"],
                    degree: "MITTLERE REIFE", school: "REALSCHULE AM PARK", place: "ERFURT"),
              Study(heading: "Ausbildung", lines: ["2014 – 2018", "Master Of Science, Technische Universität München"],
                    degree: "Master Of Science", school: "Technische Universität München"),
              Study(heading: "Formation", lines: ["2012 – 2015", "LICENCE EN DROIT, UNIVERSITÉ LUMIÈRE LYON 2"],
                    degree: "LICENCE EN DROIT", school: "UNIVERSITÉ LUMIÈRE LYON 2"),
              Study(heading: "Formación", lines: ["2013 – 2015", "BACHILLERATO, IES MIGUEL DE CERVANTES, MADRID"],
                    degree: "BACHILLERATO", school: "IES MIGUEL DE CERVANTES", place: "MADRID"),
              Study(heading: "Formação", lines: ["2014 – 2018", "LICENCIATURA EM DIREITO, UNIVERSIDADE DE COIMBRA"],
                    degree: "LICENCIATURA EM DIREITO", school: "UNIVERSIDADE DE COIMBRA"),
              Study(heading: "Education",
                    lines: ["2014 – 2018", "MSC IN PHYSICS, SCHOOL OF ENGINEERING & APPLIED SCIENCE"],
                    degree: "MSC IN PHYSICS", school: "SCHOOL OF ENGINEERING & APPLIED SCIENCE"),
              Study(heading: "Ausbildung",
                    lines: ["2014 – 2018", "Master Of Science, Technische Universität München / TUM"],
                    degree: "Master Of Science", school: "Technische Universität München / TUM"),
          ])
    fileprivate func schoolAfterTheTitlesCommaInAnyCase(_ shape: Study) throws {
        try expectRead(shape, isChecked: false)
    }

    /// The safe way to fail: a school's name whose words before its school word are not one or two words of a name
    /// alone, each with a capital, five letters or more and known to no list, keeps the study's check though it reads
    /// right. A place ("London"), a field ("Business"), a short word ("Duke"), a mark, a digit or a word in lower case
    /// may as well be a subject or a connector a comma cut off the title (#763).
    @Test("A study read right whose school's name has before its school word more than a name's words keeps a check",
          arguments: [
              Study(heading: "Education", lines: ["2014 – 2018", "High School Diploma, St. Mary's High School, Boston"],
                    degree: "High School Diploma", school: "St. Mary's High School", place: "Boston"),
              Study(heading: "Education", lines: ["2014 – 2018", "Diploma, 21st Century Academy, Leeds"],
                    degree: "Diploma", school: "21st Century Academy", place: "Leeds"),
              Study(heading: "Education",
                    lines: ["2014 – 2018", "MBA, LONDON SCHOOL OF ECONOMICS AND POLITICAL SCIENCE"],
                    degree: "MBA", school: "LONDON SCHOOL OF ECONOMICS AND POLITICAL SCIENCE"),
              Study(heading: "Education", lines: ["2014 – 2018", "MBA, Harvard Business School"],
                    degree: "MBA", school: "Harvard Business School"),
              Study(heading: "Education", lines: ["2014 – 2018", "PhD in Chemistry, Duke University"],
                    degree: "PhD in Chemistry", school: "Duke University"),
              Study(heading: "Education", lines: ["2014 – 2018", "bsc in physics, lakewood university"],
                    degree: "bsc in physics", school: "lakewood university"),
          ])
    fileprivate func schoolWithMoreThanANameBeforeItsWord(_ shape: Study) throws {
        try expectRead(shape, isChecked: true)
    }

    /// A title a comma cuts before subjects that any word or mark joins to the school, a word no list holds as much as
    /// one it holds ("from", "von der", "da", "de la", "del", "zu", "@", "bei", "an der", "of", "through", "via"), in
    /// capitals, Title Case or lower case: the school's part is not, whole, a school's name, and the study keeps its
    /// check (#763). So are a third word before the school word, a place, a language or a word of a date there.
    fileprivate static let titlesCutBeforeASchoolJoinedByAnyWord: [ReadDegree] = cutBeforeASchoolJoinedByAnyWord
        .map { ReadDegree(heading: $0.0, lines: ["2014 – 2018", $0.1], degree: $0.2) }

    private static let cutBeforeASchoolJoinedByAnyWord: [(String, String, String)] = [
        ("Education", "BSc in Mathematics, PHYSICS FROM LAKEWOOD UNIVERSITY", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics From Lakewood University", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, physics from Lakewood University", "BSc in Mathematics"),
        ("Ausbildung", "Bachelor in Informatik, MATHEMATIK VON DER UNIVERSITÄT LEIPZIG", "Bachelor in Informatik"),
        ("Ausbildung", "Bachelor in Informatik, Mathematik Von Der Universität Leipzig", "Bachelor in Informatik"),
        ("Ausbildung", "Bachelor in Informatik, Mathematik von der Universität Leipzig", "Bachelor in Informatik"),
        ("Istruzione", "Laurea in Matematica, FISICA DA UNIVERSITÀ DI BOLOGNA", "Laurea in Matematica"),
        ("Istruzione", "Laurea in Matematica, Fisica Da Università Di Bologna", "Laurea in Matematica"),
        ("Istruzione", "Laurea in Matematica, fisica da Università di Bologna", "Laurea in Matematica"),
        ("Formation", "Licence en Mathématiques, PHYSIQUE DE LA FACULTÉ DES SCIENCES", "Licence en Mathématiques"),
        ("Formation", "Licence en Mathématiques, Physique De La Faculté Des Sciences", "Licence en Mathématiques"),
        ("Formación", "Grado en Matemáticas, FÍSICA DE LA UNIVERSIDAD DE SEVILLA", "Grado en Matemáticas"),
        ("Formación", "Grado en Matemáticas, física de la Universidad de Sevilla", "Grado en Matemáticas"),
        ("Formación", "Grado en Matemáticas, Física Del Instituto Cervantes", "Grado en Matemáticas"),
        ("Formación", "Grado en Matemáticas, física del Instituto Cervantes", "Grado en Matemáticas"),
        ("Ausbildung", "Bachelor in Informatik, MATHEMATIK ZU UNIVERSITÄT LEIPZIG", "Bachelor in Informatik"),
        ("Ausbildung", "Bachelor in Informatik, Mathematik Zu Universität Leipzig", "Bachelor in Informatik"),
        ("Ausbildung", "Abitur, physik zu Goethe-Gymnasium", "Abitur"),
        ("Education", "BSc in Mathematics, PHYSICS @ LAKEWOOD UNIVERSITY", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics @ Lakewood University", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, physics @ lakewood university", "BSc in Mathematics"),
        ("Ausbildung", "Abitur, PHYSIK BEI GOETHE-GYMNASIUM", "Abitur"),
        ("Ausbildung", "Abitur, Physik Bei Goethe-Gymnasium", "Abitur"),
        ("Ausbildung", "Bachelor in Informatik, MATHEMATIK AN DER UNIVERSITÄT LEIPZIG", "Bachelor in Informatik"),
        ("Ausbildung", "Bachelor in Informatik, Mathematik An Der Universität Leipzig", "Bachelor in Informatik"),
        ("Education", "BSc in Mathematics, PHYSICS OF LAKEWOOD UNIVERSITY", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics Of Lakewood University", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, physics of Lakewood University", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics through University of Lakewood", "BSc in Mathematics"),
        ("Education", "BSc in Mathematics, Physics Via University of Lakewood", "BSc in Mathematics"),
        ("Istruzione", "Laurea in Matematica, Fisica Presso Università di Bologna", "Laurea in Matematica"),
        ("Education", "BSc in Mathematics, Physics Chemistry Lakewood University", "BSc in Mathematics"),
        ("Ausbildung", "Abitur, Physik Leipzig Gymnasium", "Abitur"),
        ("Istruzione", "Laurea in Lingue, Inglese Università di Bologna", "Laurea in Lingue"),
        ("Formation", "Licence en Mathématiques, Physique Depuis Université Lumière", "Licence en Mathématiques"),
    ]

    @Test("A title a comma cuts before the school any word or mark joins stays flagged, whatever its case",
          arguments: titlesCutBeforeASchoolJoinedByAnyWord)
    fileprivate func titleCutBeforeASchoolJoinedByAnyWord(_ shape: ReadDegree) throws {
        let found = try importText(cv(shape.heading, shape.lines))
        let study = try #require(found.cv.education.first)
        #expect(found.cv.education.count == 1)
        #expect(study.degree?.value == shape.degree)
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.school?.value))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    // MARK: A subject that runs into the school's name

    /// A title a comma cuts before a subject that runs straight into the school's name, with no word or mark between,
    /// in each language, in Title Case, capitals and lower case: past a word of the name ("BSc in Mathematics, Physics
    /// Lakewood University") or before a school word of Italian, French, Spanish or Portuguese, which write a school's
    /// field after their word ("Fisica Università di Bologna"), the subject is no word of the school's name, so the
    /// school's part is not, whole, a school, and the study keeps its check (#773). The values stay as they are read:
    /// the title cut, the subject in the school.
    fileprivate static let titlesCutBeforeASubjectInTheSchool: [ReadDegree] = cutBeforeASubjectInTheSchool
        .map { ReadDegree(heading: $0.0, lines: ["2014 – 2018", $0.1], degree: $0.2) }

    private static let cutBeforeASubjectInTheSchool: [(String, String, String)] = [
        ("Education", "BSc in Mathematics, Physics Lakewood University", "BSc in Mathematics"),
        ("Education", "BSC IN MATHEMATICS, PHYSICS LAKEWOOD UNIVERSITY", "BSC IN MATHEMATICS"),
        ("Education", "BSc In Mathematics, Physics Lakewood University", "BSc In Mathematics"),
        ("Education", "bsc in mathematics, physics lakewood university", "bsc in mathematics"),
        ("Education", "MSc in Chemistry, Biology Kingsway College", "MSc in Chemistry"),
        ("Ausbildung", "Bachelor in Mathematik, Physik Freie Universität Berlin", "Bachelor in Mathematik"),
        ("Ausbildung", "BACHELOR IN MATHEMATIK, PHYSIK FREIE UNIVERSITÄT BERLIN", "BACHELOR IN MATHEMATIK"),
        ("Istruzione", "Laurea in Matematica, Fisica Università di Bologna", "Laurea in Matematica"),
        ("Istruzione", "LAUREA IN STORIA, FILOSOFIA POLITECNICO DI MILANO", "LAUREA IN STORIA"),
        ("Formation", "Licence en Mathématiques, Physique Université Lumière", "Licence en Mathématiques"),
        ("Formation", "Master En Histoire, Philosophie Sorbonne Université", "Master En Histoire"),
        ("Formación", "Grado en Matemáticas, Física Universidad de Sevilla", "Grado en Matemáticas"),
        ("Formación", "GRADO EN MATEMÁTICAS, QUÍMICA UNIVERSIDAD COMPLUTENSE", "GRADO EN MATEMÁTICAS"),
        ("Formação", "Licenciatura em Matemática, Física Universidade de Coimbra", "Licenciatura em Matemática"),
        ("Formação", "Mestrado Em História, Filosofia Universidade Católica", "Mestrado Em História"),
    ]

    @Test("A title a comma cuts before a subject that runs into the school's name stays flagged, whatever its case",
          arguments: titlesCutBeforeASubjectInTheSchool)
    fileprivate func titleCutBeforeASubjectInTheSchool(_ shape: ReadDegree) throws {
        let found = try importText(cv(shape.heading, shape.lines))
        let study = try #require(found.cv.education.first)
        #expect(found.cv.education.count == 1)
        #expect(study.degree?.value == shape.degree)
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.school?.value))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    /// A study read right whose title names its field ("BSc in Physics") and whose school's name has a word of a name
    /// before its school word ("Stanford University", "Freie Universität Berlin", "Sorbonne Université") or opens with
    /// it: the name is no subject, and the study gains no check, in any case.
    @Test("A study read right whose title names its field, then its named school after the comma, is not flagged",
          arguments: [
              Study(heading: "Education", lines: ["2014 – 2018", "BSc in Computer Science, Stanford University"],
                    degree: "BSc in Computer Science", school: "Stanford University"),
              Study(heading: "Education", lines: ["2014 – 2018", "BSC IN COMPUTER SCIENCE, STANFORD UNIVERSITY"],
                    degree: "BSC IN COMPUTER SCIENCE", school: "STANFORD UNIVERSITY"),
              Study(heading: "Education", lines: ["2014 – 2018", "BSc in Physics, Stanford University"],
                    degree: "BSc in Physics", school: "Stanford University"),
              Study(heading: "Ausbildung", lines: ["2014 – 2018", "Master in Physik, Freie Universität Berlin"],
                    degree: "Master in Physik", school: "Freie Universität Berlin"),
              Study(heading: "Istruzione", lines: ["2014 – 2018", "Laurea in Fisica, Politecnico di Milano"],
                    degree: "Laurea in Fisica", school: "Politecnico di Milano"),
              Study(heading: "Formation", lines: ["2014 – 2018", "Master en Physique, Sorbonne Université"],
                    degree: "Master en Physique", school: "Sorbonne Université"),
              Study(heading: "Formación", lines: ["2014 – 2018", "Grado en Física, Universidad Complutense"],
                    degree: "Grado en Física", school: "Universidad Complutense"),
              Study(heading: "Formação", lines: ["2014 – 2018", "Mestrado em Física, Universidade Católica"],
                    degree: "Mestrado em Física", school: "Universidade Católica"),
          ])
    fileprivate func fieldInTheTitleThenANamedSchool(_ shape: Study) throws {
        try expectRead(shape, isChecked: false)
    }

    /// A study read right whose school's name holds the field the school teaches: right before an English or German
    /// school word or its level, alone or after a word of the name ("Theatre Academy", "Kingsway Theatre Academy",
    /// "Music High School", "Musik Akademie Kassel"), also in a CV of another language, or after the school word
    /// ("Scuola di Musica di Fiesole"). The field is the school's own, and the study gains no check, in Title Case and
    /// capitals.
    fileprivate static let titlesBeforeASchoolNamedByItsField: [Study] = beforeASchoolNamedByItsField.map {
        Study(heading: $0.0, lines: ["2014 – 2018", "\($0.1), \($0.2)"], degree: $0.1, school: $0.2)
    }

    private static let beforeASchoolNamedByItsField: [(String, String, String)] = [
        ("Education", "Bachelor in Acting", "Theatre Academy"),
        ("Education", "Bachelor in Music", "Music School"),
        ("Education", "BACHELOR IN ACTING", "THEATRE ACADEMY"),
        ("Education", "Bachelor In Acting", "Kingsway Theatre Academy"),
        ("Education", "Bachelor in Music", "Lakewood Music Academy"),
        ("Education", "Diploma in Acting", "Theatre Academy Helsinki"),
        ("Education", "BSc in Pharmacy", "Pharmacy College"),
        ("Education", "Diploma in Music", "Music High School"),
        ("Education", "Diploma in Acting", "Lakewood Theatre High School"),
        ("Ausbildung", "Bachelor in Schauspiel", "Theater Akademie Stuttgart"),
        ("Ausbildung", "BACHELOR IN MUSIK", "MUSIK AKADEMIE KASSEL"),
        ("Ausbildung", "Bachelor in Schauspiel", "Folkwang Theater Akademie"),
        ("Ausbildung", "Master in Musik", "Hochschule für Musik Hanns Eisler"),
        ("Istruzione", "Diploma in Recitazione", "Theatre Academy Helsinki"),
        ("Istruzione", "DIPLOMA IN MUSICA", "MUSIC SCHOOL"),
        ("Istruzione", "Diploma in Musica", "Scuola di Musica di Fiesole"),
        ("Formation", "Licence en Musique", "Music Academy"),
        ("Formation", "Licence En Musique", "Music Academy"),
        ("Formation", "Master en Management", "École de Commerce de Lyon"),
        ("Formación", "Máster en Interpretación", "Drama School"),
        ("Formación", "GRADO EN MÚSICA", "MUSIC ACADEMY"),
        ("Formación", "Grado en Música", "Escuela Superior de Música de Cataluña"),
        ("Formação", "Mestrado em Música", "Music Conservatory"),
        ("Formação", "MESTRADO EM MÚSICA", "MUSIC CONSERVATORY"),
        ("Formação", "Licenciatura em Teatro", "Escola Superior de Teatro e Cinema"),
    ]

    @Test("A study read right whose school's name holds the field it teaches is not flagged, in each language",
          arguments: titlesBeforeASchoolNamedByItsField)
    fileprivate func schoolNamedByItsField(_ shape: Study) throws {
        try expectRead(shape, isChecked: false)
    }

    /// A school's field in lower case, or a word another list holds, has no shape of a word of a name: the study keeps
    /// the check it has today.
    @Test("A study whose school's field has no shape of a name's word keeps its check", arguments: [
        Study(heading: "Education", lines: ["2014 – 2018", "bachelor in acting, theatre academy"],
              degree: "bachelor in acting", school: "theatre academy"),
        Study(heading: "Ausbildung", lines: ["2014 – 2018", "bachelor in musik, musik akademie kassel"],
              degree: "bachelor in musik", school: "musik akademie kassel"),
        Study(heading: "Education", lines: ["2014 – 2018", "MSc in Finance, Finance Academy"],
              degree: "MSc in Finance", school: "Finance Academy"),
        Study(heading: "Education", lines: ["2014 – 2018", "BSc in Nursing, Nursing College"],
              degree: "BSc in Nursing", school: "Nursing College"),
    ])
    fileprivate func schoolFieldWithoutTheShapeOfAName(_ shape: Study) throws {
        try expectRead(shape, isChecked: true)
    }

    /// A school-leaving title before a school whose name has three words before its school word reads as before, and
    /// keeps the check it had: the title alone is read by its order, and three words may be subjects (#763).
    @Test("A school-leaving title before a school with three words before its school word keeps its reading and check")
    func schoolLeavingTitleBeforeALongSchoolName() throws {
        try expectRead(Study(heading: "Education", lines: ["2014 – 2018", "A-Levels, Kingsway Sixth Form College"],
                             degree: "A-Levels", school: "Kingsway Sixth Form College"), isChecked: true)
    }

    // MARK: Known issues of the class

    /// Studies with no dates are parted only at a gap, a body line or a fourth line: a line that names a school or a
    /// degree the study above already has joins it, so a second study is read inside the first.
    @Test("Studies without dates that each name a school and a degree are read as two studies", arguments: [
        ["Lakewood University", "Master of Science in Nursing", "Lakewood University",
         "Bachelor of Science in Nursing"],
        ["Bachelor of Arts", "University of Leipzig", "Master of Arts", "University of Bonn"],
        ["Diploma di maturità scientifica", "Liceo Scientifico Galileo Galilei, Roma", "Diploma di Perito Informatico",
         "ITIS Enrico Fermi, Bari"],
    ])
    func undatedStudies(lines: [String]) throws {
        let found = try importText(cv("Education", lines))
        let reading = found.cv.education.map { "\($0.degree?.value ?? "-") | \($0.school?.value ?? "-")" }
        #expect(found.cv.education.count == 2, "\(reading)")
        withKnownIssue("#299: a study without dates takes the school or the degree of the next one") {
            #expect(found.cv.education.allSatisfy { $0.degree != nil && $0.school != nil && $0.details.isEmpty },
                    "\(reading)")
        }
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    @Test("Two degrees above one school without dates are read as two studies")
    func twoDegreesAboveOneSchool() throws {
        let found = try importText(cv("Education", ["Bachelor of Arts", "Master of Arts", "University of Leipzig"]))
        let reading = found.cv.education.map { "\($0.degree?.value ?? "-") | \($0.school?.value ?? "-")" }
        withKnownIssue("#299: a second degree without dates is a detail of the study above") {
            #expect(found.cv.education.count == 2, "\(reading)")
        }
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    @Test("A school with no title, beside a town no list knows, keeps the town as its place")
    func schoolAndUnknownTown() throws {
        let found = try importText(cv("Education", ["2016 – 2018", "Kingsway Sixth Form College, Wexby"]))
        let study = try #require(found.cv.education.first)
        #expect(study.school?.value == "Kingsway Sixth Form College")
        withKnownIssue("#299: the town takes the empty degree by its order") {
            #expect(study.degree == nil && study.location?.value == "Wexby",
                    "\(String(describing: study.degree?.value))")
        }
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    @Test("A title a comma cuts before its subjects and its school stays flagged")
    func titleCutBeforeItsSubjectsAndSchool() throws {
        let found = try importText(cv("Education", ["2016 – 2018",
            "A-Levels in Mathematics, Physics and Chemistry at Kingsway Sixth Form College"]))
        let study = try #require(found.cv.education.first)
        #expect(study.degree?.value == "A-Levels in Mathematics")
        #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.school?.value))")
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    /// Right before an English or German university's word a cut subject reads as the school's own field, as in a
    /// real name ("Science University of Tokyo"), so the study keeps the values main reads and no check.
    @Test("A title a comma cuts before a subject right before an English or German university's word stays flagged",
          arguments: [
              ("Education", "BSc in Mathematics, Physics University of Lakewood", "BSc in Mathematics"),
              ("Ausbildung", "BACHELOR IN MATHEMATIK, PHYSIK UNIVERSITÄT LEIPZIG", "BACHELOR IN MATHEMATIK"),
          ])
    func titleCutBeforeASubjectBeforeAUniversity(heading: String, line: String, degree: String) throws {
        let found = try importText(cv(heading, ["2014 – 2018", line]))
        let study = try #require(found.cv.education.first)
        #expect(found.cv.education.count == 1)
        #expect(study.degree?.value == degree)
        withKnownIssue("#785: a subject right before a university's word reads as the school's field") {
            #expect(study.check == .roleOrEmployerByOrder, "\(String(describing: study.school?.value))")
        }
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }

    @Test("A school-leaving title whose subjects a comma lists keeps them in the degree")
    func subjectsAfterACommaInTheTitle() throws {
        let title = "A-Levels in Mathematics, Physics and Chemistry"
        let found = try importText(cv("Education", ["2016 – 2018", title, "Kingsway Sixth Form College, Wexby"]))
        let study = try #require(found.cv.education.first)
        #expect(study.school?.value == "Kingsway Sixth Form College")
        withKnownIssue("#299: a comma ends the title, and its last subjects read as the place") {
            #expect(study.degree?.value == title && study.location?.value == "Wexby",
                    "\(String(describing: study.degree?.value)) | \(String(describing: study.location?.value))")
        }
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }
}
