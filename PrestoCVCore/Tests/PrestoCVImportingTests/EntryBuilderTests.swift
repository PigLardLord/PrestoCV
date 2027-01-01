import Testing
@testable import PrestoCVImporting

/// `EntryBuilder` alone: what an entry keeps of the readings of its lines, and what stays visible as text not imported.
/// The readings are in `EntryReadingTests`, and each check in `EntryCheckTests`.
@Suite("Building an entry from its lines")
struct EntryBuilderTests {

    /// The entry as a test reads it, `part: text`, `?` a value to check, its own check last; then the text not
    /// imported.
    private func built(_ sketch: EntrySketch) -> [String] {
        var findings = Findings(document: sketch.document)
        EntryBuilder(section: sketch.section, kind: sketch.kind, order: EntryReading.Order(secondaryFirst: false))
            .append(sketch.draft, into: &findings)
        let jobs = findings.cv.experience.flatMap {
            [Self.shown("role", $0.role), Self.shown("employer", $0.employer), Self.shown("place", $0.location),
             $0.period.map { "period: \($0.value.traceText)" + ($0.check == nil ? "" : " ?") }]
                + $0.details.map { Self.shown("detail", $0) }
                + [$0.check.map { "check: \($0)" }, $0.heading.map { "under: \($0)" }]
        }
        let studies = findings.cv.education.flatMap {
            [Self.shown("degree", $0.degree), Self.shown("school", $0.school), Self.shown("place", $0.location),
             $0.period.map { "period: \($0.value.traceText)" + ($0.check == nil ? "" : " ?") }]
                + $0.details.map { Self.shown("detail", $0) }
                + [$0.check.map { "check: \($0)" }, $0.heading.map { "under: \($0)" }]
        }
        return (jobs + studies).compactMap { $0 } + findings.unplaced.map { "not imported: \($0.text)" }
    }

    private static func shown(_ name: String, _ value: Sourced<String>?) -> String? {
        value.map { "\(name): \($0.value)" + ($0.check == nil ? "" : " ?") }
    }

    private func expect(_ text: String, kind: EntryReader.Kind = .experience, builds expected: [String],
                        sourceLocation: SourceLocation = #_sourceLocation) throws {
        let found = built(try EntrySketch(text, kind: kind, sourceLocation: sourceLocation))
        #expect(found == expected, sourceLocation: sourceLocation)
    }

    // MARK: The values

    @Test("A job and a study hold their parts, their period and, after what is left of the parts, their description")
    func values() throws {
        try expect("Teacher\nAcme Ltd\nBologna\n2018 – 2021\nPlanner\n- Ran the workshops", builds: [
            "role: Teacher", "employer: Acme Ltd", "place: Bologna", "period: 2018 – 2021", "detail: Planner",
            "detail: Ran the workshops", "under: Experience",
        ])
        try expect("BSc Biology\nExample University\nBologna\n2018 – 2021\n- Wrote it", kind: .education, builds: [
            "degree: BSc Biology", "school: Example University", "place: Bologna", "period: 2018 – 2021",
            "detail: Wrote it", "under: Education",
        ])
    }

    @Test("A period with no end is kept and checked")
    func openPeriod() throws {
        try expect("Teacher\nAcme Ltd\n2018 –", builds: [
            "role: Teacher", "employer: Acme Ltd", "period: 2018 – ?", "under: Experience",
        ])
    }

    @Test("What a connector joins stays one detail with it, and other parts of a line are a detail each")
    func detailOfAConnector() throws {
        try expect("Teacher\nAcme Ltd\nPlanner at Harbor Hospital | Night shifts for all the wards", builds: [
            "role: Teacher", "employer: Acme Ltd", "detail: Planner at Harbor Hospital",
            "detail: Night shifts for all the wards", "under: Experience",
        ])
    }

    @Test("A region after the town is in the place, not in the details")
    func regionAfterTheTown() throws {
        try expect("Nurse at Harbor Clinic, Akron, Ohio", builds: [
            "role: Nurse", "employer: Harbor Clinic", "place: Akron, Ohio", "under: Experience",
        ])
    }

    // MARK: What stays visible

    @Test("An entry has one place, the first: any other stays visible")
    func secondPlace() throws {
        try expect("Teacher\nAcme Ltd\nBologna\nBerlin", builds: [
            "role: Teacher", "employer: Acme Ltd", "place: Bologna", "under: Experience", "not imported: Berlin",
        ])
        try expect("BSc Biology\nExample University\nBologna\nBerlin", kind: .education, builds: [
            "degree: BSc Biology", "school: Example University", "place: Bologna", "under: Education",
            "not imported: Berlin",
        ])
    }

    @Test("Lines with no main part and no period are no entry, and all their text stays visible",
          arguments: [EntryReader.Kind.experience, .education])
    func noEntry(kind: EntryReader.Kind) throws {
        try expect("Bologna\n- Ran the workshops", kind: kind, builds: [
            "not imported: Ran the workshops", "not imported: Bologna",
        ])
    }

    @Test("A period alone is an entry")
    func periodAlone() throws {
        try expect("2018 – 2021", builds: ["period: 2018 – 2021", "under: Experience"])
    }

    // MARK: The checks of the other readings

    @Test("A short line that reads as text is a detail, and the doubt its reading as the place raises stays")
    func doubtOfTheReadingByTheShape() throws {
        try expect("BSc Biology\nExample University\nBuilt the tools\nWon it, wrote it", kind: .education, builds: [
            "degree: BSc Biology", "school: Example University", "detail: Built the tools", "detail: Won it",
            "detail: wrote it", "check: roleOrEmployerByOrder", "under: Education",
        ])
    }

    @Test("An entry with a line that may be a heading takes a short line as its place by its shape alone")
    func placeBesideADoubtfulHeading() throws {
        var sketch = try EntrySketch("Teacher\nAcme Ltd\nBuilt the tools\n- Ran the workshops")
        #expect(built(sketch).contains("detail: Built the tools"))
        sketch.section.doubtfulHeadings = [try #require(sketch.draft.body.first).block.index]
        #expect(built(sketch) == [
            "role: Teacher", "employer: Acme Ltd", "place: Built the tools", "detail: Ran the workshops",
            "check: headingUnsure", "under: Experience",
        ])
    }

    @Test("A place keeps the check the cut by the lists gives it")
    func doubtOfTheCutByTheLists() throws {
        try expect("Store clerk\nLarkin Ltd\nAstoria, Queens, USA (NY)", builds: [
            "role: Store clerk", "employer: Larkin Ltd", "place: USA (NY) ?", "detail: Astoria", "detail: Queens",
            "under: Experience",
        ])
    }

    @Test("A study keeps the doubt of the cut by the lists, which reads the town and its region as one part")
    func studyInDoubtByTheLists() throws {
        try expect("BSc Mathematics, Akron, Ohio (OH)\nExample University", kind: .education, builds: [
            "degree: BSc Mathematics", "school: Example University", "place: Akron, Ohio (OH)",
            "check: roleOrEmployerByOrder", "under: Education",
        ])
    }

    @Test("A study keeps the doubt of the reading before the school-leaving titles; a job has no such reading")
    func doubtOfTheEarlierWords() throws {
        try expect("GCSE\nRiverside College", kind: .education, builds: [
            "degree: GCSE", "school: Riverside College", "check: roleOrEmployerByOrder", "under: Education",
        ])
    }
}
