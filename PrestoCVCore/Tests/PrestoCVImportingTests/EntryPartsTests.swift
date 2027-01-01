import Testing
@testable import PrestoCVImporting

/// `EntryParts` alone: where the lines of one entry are split, and what each part is by its words. Which part the entry
/// takes for its role, its employer and its place is in `EntryReadingTests`, `EntryReaderTests` and `PlaceCutTests`.
@Suite("Splitting the lines of an entry into its parts")
struct EntryPartsTests {

    /// The parts of an entry with these lines, as a test reads them: `part: text`, then what the entry is told of it.
    /// `?` is a place to check, `guessed` a split to check, `or a main part` a place that may be the employer or the
    /// school, and `by order` a part no word marks.
    private func expect(
        _ text: String, kind: EntryReader.Kind = .experience,
        by lists: EntryVocabulary.StudyWords = .withSchoolLeaverTitles, places: EntryParts.PlaceCut = .byTheLists,
        reads expected: [String], sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let found = try segments(text, kind: kind, by: lists, places: places).map { segment in
            "\(segment.part): \(segment.piece.text)" + (segment.isUnsure ? " ?" : "")
                + (segment.isGuessedSplit ? ", guessed" : "")
                + (segment.mayHoldAMainPart ? ", or a main part" : "") + (segment.isMarked ? "" : ", by order")
        }
        #expect(found == expected, sourceLocation: sourceLocation)
    }

    private func segments(
        _ text: String, kind: EntryReader.Kind = .experience,
        by lists: EntryVocabulary.StudyWords = .withSchoolLeaverTitles, places: EntryParts.PlaceCut = .byTheLists
    ) throws -> [EntryParts.Segment] {
        let (document, sections) = pasted("Experience\n" + text)
        let section = try #require(sections.first { $0.kind == .experience })
        let lines = section.blocks.map { EntryReader.line($0, cells: section.cells(of: $0, in: document)) }
        return EntryParts(kind: kind, by: lists).segments(of: lines, places: places)
    }

    private static let byEvidence = EntryParts.PlaceCut
        .byEvidence(namesPrimary: false, namesSecondary: false, codeFollows: false)

    // MARK: What a part is

    @Test("A job's words name its role, its employer, a place or an address, and any other part waits for the order",
          arguments: [
            ("Teacher", "primary: Teacher"), ("Harbor Hospital", "secondary: Harbor Hospital"),
            ("Bologna", "location: Bologna"), ("Alpha Beta", "unknown: Alpha Beta, by order"),
            ("12 Oak Street", "address: 12 Oak Street"),
          ])
    func partsOfAJob(text: String, part: String) throws {
        try expect(text, reads: [part])
    }

    @Test("A name with a role word is the role, and with a legal form too it is the employer",
          arguments: [
            ("Hospital Manager", "primary: Hospital Manager"),
            ("Hospital Manager Ltd", "secondary: Hospital Manager Ltd"),
          ])
    func roleWordInAName(text: String, part: String) throws {
        try expect(text, reads: [part])
    }

    @Test("A study with a school word and a degree word is the degree where a degree word opens it",
          arguments: [
            ("Diploma di scuola superiore", "primary: Diploma di scuola superiore"),
            ("High School Diploma", "primary: High School Diploma"),
            ("School of Computer Science", "secondary: School of Computer Science"),
            ("Example University", "secondary: Example University"), ("BSc Biology", "primary: BSc Biology"),
          ])
    func partsOfAStudy(text: String, part: String) throws {
        try expect(text, kind: .education, reads: [part])
    }

    @Test("A school-leaving title is a degree only by the lists that hold it")
    func schoolLeavingTitle() throws {
        try expect("GCSE", kind: .education, reads: ["primary: GCSE"])
        try expect("GCSE", kind: .education, by: .beforeSchoolLeaverTitles,
                   reads: ["unknown: GCSE, by order"])
    }

    @Test("A known place beside other words may be the employer")
    func placeInAName() throws {
        try expect("Roma Capitale", reads: ["location: Roma Capitale, or a main part"])
    }

    @Test("The kind of a school is the school alone, the degree beside a named school, and a detail beside both")
    func levelOfASchool() throws {
        let school = "Lincoln High School"

        try expect("High School", kind: .education, reads: ["secondary: High School"])
        try expect("High School\n" + school, kind: .education,
                   reads: ["primary: High School", "secondary: " + school])
        try expect("High School\n\(school)\nBSc Biology", kind: .education,
                   reads: ["unknown: High School", "secondary: " + school, "primary: BSc Biology"])
    }

    // MARK: Separators, dates and commas

    @Test("Strong separators part a line, and its dates are no part")
    func separatorsAndDates() throws {
        try expect("Teacher | Harbor Hospital - Bologna | 2018 – 2020",
                   reads: ["primary: Teacher", "secondary: Harbor Hospital", "location: Bologna"])
    }

    @Test("Commas part a line, and each part knows it")
    func commas() throws {
        let line = try segments("Teacher, Harbor Hospital, Leeds")

        #expect(line.map(\.piece.text) == ["Teacher", "Harbor Hospital", "Leeds"])
        #expect(line.map(\.isCommaPart) == [true, true, true])
        #expect(try segments("Teacher").map(\.isCommaPart) == [false])
    }

    // MARK: Connectors

    @Test("A connector parts the role from the employer, and what follows the employer's comma is read alone")
    func connector() throws {
        let line = try segments("Planner at Acme, Bologna")

        try expect("Planner at Acme, Bologna",
                   reads: ["primary: Planner", "secondary: Acme", "location: Bologna"])
        #expect(line.map(\.followsConnectorOf) == [nil, line[0].piece.span, nil])
    }

    @Test("A connector inside a long line that names no role and no organisation parts nothing")
    func connectorInALongLine() throws {
        let line = "Alpha beta gamma delta epsilon at zeta"

        try expect(line, reads: ["unknown: \(line), by order"])
    }

    @Test("A study has no connector: the line stays whole")
    func connectorInAStudy() throws {
        try expect("BSc Biology at Acme", kind: .education, reads: ["primary: BSc Biology at Acme"])
    }

    @Test("A weak connector parts the role only from an organisation, a guess where no legal form tells it",
          arguments: [
            ("Developer for Acme Ltd", ["primary: Developer", "secondary: Acme Ltd"]),
            ("Developer for Systems and Services", ["primary: Developer", "secondary: Systems and Services, guessed"]),
            ("Teacher for Special Needs", ["primary: Teacher for Special Needs"]),
          ])
    func weakConnector(text: String, expected: [String]) throws {
        try expect(text, reads: expected)
    }

    @Test("A weak connector stays in the title where another line or part names the employer",
          arguments: [
            ("Leiter für Institut\nBeispiel GmbH", ["primary: Leiter für Institut", "secondary: Beispiel GmbH"]),
            ("Developer for Systems and Services, Acme Ltd",
             ["primary: Developer for Systems and Services", "secondary: Acme Ltd"]),
            ("Developer for Systems and Services\nBeispiel Nord Süd West",
             ["primary: Developer for Systems and Services", "unknown: Beispiel Nord Süd West, by order"]),
          ])
    func weakConnectorBesideAnEmployer(text: String, expected: [String]) throws {
        try expect(text, reads: expected)
    }

    @Test("A short unknown name beside a weak connector is the employer, unless the connector's own is a name")
    func shortNameBesideAWeakConnector() throws {
        try expect("Developer for Services and Systems\nAcme",
                   reads: ["primary: Developer for Services and Systems", "unknown: Acme, by order"])
        try expect("Developer for Acme Ltd\nKestrel",
                   reads: ["primary: Developer", "secondary: Acme Ltd", "unknown: Kestrel, by order"])
    }

    // MARK: Places

    @Test("Parts that end with a country or a region are one place, from its town on",
          arguments: [
            ("Leeds, United Kingdom", ["location: Leeds, United Kingdom"]),
            ("Springfield, Illinois, United States", ["location: Springfield, Illinois, United States"]),
            ("Leeds, West Yorkshire, United Kingdom", ["location: Leeds, West Yorkshire, United Kingdom"]),
            ("Harbor Systems Ltd, Medford, Ohio", ["secondary: Harbor Systems Ltd", "location: Medford, Ohio"]),
            ("Kestrel, Bologna, Italy", ["unknown: Kestrel, by order", "location: Bologna, Italy"]),
          ])
    func place(text: String, expected: [String]) throws {
        try expect(text, reads: expected)
    }

    @Test("Before a country, a town no list knows takes the short names before it, to check")
    func unknownTownBeforeACountry() throws {
        try expect("Harbor Hospital, Kestrel, Zeta, Italy",
                   reads: ["secondary: Harbor Hospital", "location: Kestrel, Zeta, Italy ?"])
    }

    @Test("A region's code that does not name the town's region leaves the place to check",
          arguments: [
            ("Akron, OH", "location: Akron, OH"), ("London, OR", "location: London, OR ?"),
          ])
    func regionCode(text: String, part: String) throws {
        try expect(text, reads: [part])
    }

    @Test("A place in brackets is a part of its own, and brackets that hold none stay in the name",
          arguments: [
            ("Harbor Hospital (Madrid)", ["secondary: Harbor Hospital", "location: Madrid"]),
            ("Harbor Hospital (Kestrel)", ["secondary: Harbor Hospital", "location: Kestrel"]),
            ("Harbor Hospital (London, OR)", ["secondary: Harbor Hospital", "location: London, OR ?"]),
            ("Harbor Hospital (part-time)", ["secondary: Harbor Hospital (part-time)"]),
            ("Teacher (Kestrel)", ["primary: Teacher (Kestrel)"]),
          ])
    func placeInBrackets(text: String, expected: [String]) throws {
        try expect(text, reads: expected)
    }

    @Test("By evidence, a town before its code is the place where the entry names its role and its employer",
          arguments: [
            ("Teacher\nHarbor Hospital, Kestrel (BO)",
             ["primary: Teacher", "secondary: Harbor Hospital", "location: Kestrel", "location: BO"]),
            ("Harbor Hospital, Kestrel (BO)",
             ["secondary: Harbor Hospital", "unknown: Kestrel, by order", "location: BO"]),
            ("Teacher at Acme Ltd, Kestrel (BO)",
             ["primary: Teacher", "secondary: Acme Ltd", "location: Kestrel", "location: BO"]),
          ])
    func townBeforeItsCode(text: String, expected: [String]) throws {
        try expect(text, places: Self.byEvidence, reads: expected)
    }

    @Test("By the lists alone, a town before its code stays a part no word marks")
    func townBeforeItsCodeByTheLists() throws {
        try expect("Teacher\nHarbor Hospital, Kestrel (BO)",
                   reads: ["primary: Teacher", "secondary: Harbor Hospital", "unknown: Kestrel, by order",
                           "location: BO"])
    }

    @Test("By evidence, a place that opens with a name no list knows may be the employer")
    func placeThatMayHoldTheEmployer() throws {
        let line = "Larkin Hardware, Ohio, USA"

        try expect(line, places: Self.byEvidence, reads: ["location: \(line), or a main part"])
        try expect(line, reads: ["location: \(line)"])
        try expect("Bologna, Italy", places: Self.byEvidence, reads: ["location: Bologna, Italy"])
    }

    @Test("Parts are one place only where the place starts with the first of them",
          arguments: [("Akron, Ohio, USA", true), ("Harbor Hospital, Akron, Ohio", false), ("Akron, Kestrel", false)])
    func onePlace(text: String, expected: Bool) throws {
        let (document, _) = pasted(text)
        let block = try #require(document.blocks.first)
        let parts = Piece(cell: 0, of: block, in: document).split(by: [", "])

        #expect(EntryParts(kind: .experience, by: .withSchoolLeaverTitles).areOnePlace(parts) == expected)
    }
}
