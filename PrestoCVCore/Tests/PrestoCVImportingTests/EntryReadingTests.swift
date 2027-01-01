import Testing
@testable import PrestoCVImporting

/// `EntryReading` alone: which part of an entry each piece of its lines becomes. How the lines are split is in
/// `EntryPartsTests`, and what the whole import makes of a short line in `ShortLinePlaceTests`.
@Suite("Reading the parts of an entry")
struct EntryReadingTests {

    /// The reading as a test reads it: `part: text`, `?` a place to check, and `by order` an entry whose main parts
    /// are to be checked.
    private func shown(_ reading: EntryReading) -> [String] {
        [reading.primary.map { "primary: \($0.piece.text)" }, reading.secondary.map { "secondary: \($0.piece.text)" }]
            .compactMap { $0 }
            + reading.locations.map { "place: \($0.piece.text)" + ($0.isUnsure ? " ?" : "") }
            + reading.extra.map { "extra: \($0.piece.text)" } + (reading.isReadByOrder ? ["by order"] : [])
    }

    private func expect(_ text: String, secondaryFirst: Bool = false, reads expected: [String],
                        sourceLocation: SourceLocation = #_sourceLocation) throws {
        let found = shown(try EntrySketch(text, sourceLocation: sourceLocation).reading(secondaryFirst: secondaryFirst))
        #expect(found == expected, sourceLocation: sourceLocation)
    }

    // MARK: The main parts

    @Test("The first part its words mark is the role, the employer, or the place; a second one is left over")
    func markedParts() throws {
        try expect("Harbor Hospital\nTeacher\nBologna", reads: [
            "primary: Teacher", "secondary: Harbor Hospital", "place: Bologna",
        ])
        try expect("Teacher\nHarbor Hospital\nHospital Manager\nAcme Ltd", reads: [
            "primary: Teacher", "secondary: Harbor Hospital", "extra: Hospital Manager", "extra: Acme Ltd",
        ])
    }

    @Test("Two parts no word marks are the role and the employer in the section's order, and that is checked")
    func partsByTheOrder() throws {
        let sketch = try EntrySketch("Alpha Beta\nGamma Delta")
        #expect(shown(sketch.reading()) == ["primary: Alpha Beta", "secondary: Gamma Delta", "by order"])
        #expect(shown(sketch.reading(secondaryFirst: true))
            == ["primary: Gamma Delta", "secondary: Alpha Beta", "by order"])
    }

    @Test("A part no word marks fills the one the words leave empty, whatever the order", arguments: [false, true])
    func theEmptyPart(secondaryFirst: Bool) throws {
        try expect("Alpha Beta\nTeacher", secondaryFirst: secondaryFirst, reads: [
            "primary: Teacher", "secondary: Alpha Beta", "by order",
        ])
    }

    @Test("An entry with one main part alone is not read by its order: there is nothing to exchange")
    func oneMainPart() throws {
        try expect("Alpha Beta", reads: ["primary: Alpha Beta"])
    }

    @Test("An employer a weak connector guessed is checked as a part read by its order")
    func guessedEmployer() throws {
        try expect("Developer for Systems and Services", reads: [
            "primary: Developer", "secondary: Systems and Services", "by order",
        ])
        try expect("Developer for Acme Ltd", reads: ["primary: Developer", "secondary: Acme Ltd"])
    }

    @Test("A job that names no employer takes the one its group shares; one that names its own, or a study, does not")
    func inheritedEmployer() throws {
        func shownWithAGroup(_ text: String, kind: EntryReader.Kind = .experience) throws -> [String] {
            var sketch = try EntrySketch("Alpha Beta\n" + text, kind: kind)
            sketch.draft.head.removeFirst()
            sketch.draft.inheritedEmployer = try sketch.piece("Alpha Beta")
            return shown(sketch.reading())
        }
        #expect(try shownWithAGroup("Teacher") == ["primary: Teacher", "secondary: Alpha Beta"])
        #expect(try shownWithAGroup("Teacher\nAcme Ltd") == ["primary: Teacher", "secondary: Acme Ltd"])
        #expect(try shownWithAGroup("BSc Biology", kind: .education) == ["primary: BSc Biology"])
    }

    // MARK: A place that may be a main part

    @Test("A place that opens with words no list knows is checked only where a main part is missing")
    func placeThatMayBeAMainPart() throws {
        try expect("Teacher\nLarkin Hardware, Ohio, USA", reads: [
            "primary: Teacher", "place: Larkin Hardware, Ohio, USA ?",
        ])
        try expect("Acme Ltd\nLarkin Hardware, Ohio, USA", reads: [
            "secondary: Acme Ltd", "place: Larkin Hardware, Ohio, USA ?",
        ])
        try expect("Teacher\nAcme Ltd\nMedford, Ohio, USA", reads: [
            "primary: Teacher", "secondary: Acme Ltd", "place: Medford, Ohio, USA",
        ])
    }

    // MARK: A short part as the place

    /// The place and the details of a job with its role, its employer and its dates, under which the line stands.
    private func under(_ line: String, by rule: EntryReading.ShortPlace) throws -> [String] {
        let found = shown(try EntrySketch("Teacher\nAcme Ltd\n2018 – 2021\n" + line).reading(shortPlace: rule))
        #expect(found.prefix(2) == ["primary: Teacher", "secondary: Acme Ltd"])
        return Array(found.dropFirst(2))
    }

    @Test("By its shape, the first short capitalised part after the main ones is the place, unchecked", arguments: [
        ("Built the tools", ["place: Built the tools"]), ("Medford\nPromoted", ["place: Medford", "extra: Promoted"]),
        ("night shifts", ["extra: night shifts"]), ("Medford One Two Three", ["place: Medford One Two Three"]),
        ("Medford One Two Three Four", ["extra: Medford One Two Three Four"]),
        ("Bologna\nMedford", ["place: Bologna", "extra: Medford"]),
    ])
    func placeByItsShape(line: String, parts: [String]) throws {
        #expect(try under(line, by: .byItsShape) == parts)
    }

    @Test("By its line, a part on a line of its own is the place only in the shape of a place's name, checked",
          arguments: [
            "Medford", "Northam upon Esk", "Stein am Bach", "Castel nell'Arno", "Borgo d\u{2019}Oro",
            "Pont-les-Bains",
          ])
    func placeByItsName(line: String) throws {
        #expect(try under(line, by: .byItsLine) == ["place: \(line) ?"])
    }

    @Test("By its line, a part on a line of its own that reads as text is a detail", arguments: [
        "Built the tools", "Magna cum laude", "Covid-19 Response", "Gestion d'équipe", "Full o'Hara",
    ])
    func textOnItsOwnLine(line: String) throws {
        #expect(try under(line, by: .byItsLine) == ["extra: \(line)"])
    }

    @Test("By its line, a part beside the dates, the role or the employer is the place, unchecked", arguments: [
        "Teacher\nAcme Ltd\nBuilt tools | 2018 – 2021", "Teacher | Built tools\nAcme Ltd\n2018 – 2021",
        "Teacher\nAcme Ltd | Built tools\n2018 – 2021", "Teacher\nAcme Ltd | Built tools",
    ])
    func placeInTheHead(text: String) throws {
        try expect(text, reads: ["primary: Teacher", "secondary: Acme Ltd", "place: Built tools"])
    }

    // MARK: The order of a section

    @Test("The order is the one most entries mark with words; the role first when they are even, or mark none",
          arguments: [
            ([], false), (["Acme Ltd\nTeacher"], true), (["Teacher\nAcme Ltd"], false),
            (["Acme Ltd\nTeacher", "Teacher\nAcme Ltd"], false),
            (["Acme Ltd\nTeacher", "Teacher\nAcme Ltd", "Harbor Hospital\nHospital Manager"], true),
            (["Alpha Beta\nTeacher", "Acme Ltd"], false), (["Acme Ltd\nTeacher", "Alpha Beta\nAcme Ltd"], true),
            (["Acme Ltd\nTeacher", "Teacher\nAlpha Beta"], true),
          ] as [([String], Bool)])
    func orderOfASection(entries: [String], secondaryFirst: Bool) throws {
        let drafts = try entries.map { try EntrySketch($0).draft }
        let order = EntryReading.Order(of: drafts, by: EntryParts(kind: .experience, by: .withSchoolLeaverTitles))
        #expect(order.secondaryFirst == secondaryFirst)
    }
}
