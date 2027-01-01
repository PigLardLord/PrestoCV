import Testing
@testable import PrestoCVImporting

/// `EntryCheck` alone: why one reading of an entry is to be checked. What the import makes of the checks of several
/// readings is in `EntryBuilderTests` and `SchoolLeaverStudyTests`.
@Suite("Why an entry is to be checked")
struct EntryCheckTests {

    private func reason(_ sketch: EntrySketch, before: Bool = false) -> CheckReason? {
        EntryCheck(section: sketch.section, kind: sketch.kind, document: sketch.document)
            .reason(for: sketch.reading(), of: sketch.draft, isReadByOrderBefore: before)
    }

    private func expect(_ text: String, kind: EntryReader.Kind, gives expected: CheckReason?,
                        sourceLocation: SourceLocation = #_sourceLocation) throws {
        let found = reason(try EntrySketch(text, kind: kind, sourceLocation: sourceLocation))
        #expect(found == expected, sourceLocation: sourceLocation)
    }

    // MARK: Any entry

    @Test("An entry its words read whole has nothing to check")
    func nothingToCheck() throws {
        try expect("Teacher\nAcme Ltd", kind: .experience, gives: nil)
        try expect("BSc Biology\nExample University", kind: .education, gives: nil)
    }

    @Test("Main parts read by their order are checked, in this reading or in the one before the new study words")
    func byOrder() throws {
        try expect("Alpha Beta\nGamma Delta", kind: .experience, gives: .roleOrEmployerByOrder)
        #expect(reason(try EntrySketch("Teacher\nAcme Ltd"), before: true) == .roleOrEmployerByOrder)
    }

    @Test("The doubt that may explain the others comes first: no heading, the bounds, a line that may be a heading")
    func whichDoubtComesFirst() throws {
        var sketch = try EntrySketch("Alpha Beta\nGamma Delta")
        sketch.section.doubtfulHeadings = [try sketch.block("Alpha Beta")]
        #expect(reason(sketch) == .headingUnsure)
        sketch.draft.boundsUnsure = true
        #expect(reason(sketch) == .entryBoundsUnsure)
        sketch.section.isUnderTheSummary = true
        #expect(reason(sketch) == .experienceWithoutHeading)
    }

    @Test("A line that may be a heading counts in the entry's parts and in its description")
    func lineThatMayBeAHeading() throws {
        let text = "Teacher\nAcme Ltd\n- Ran the workshops"
        for line in ["Teacher", "- Ran the workshops"] {
            var sketch = try EntrySketch(text)
            #expect(sketch.draft.body.count == 1)
            sketch.section.doubtfulHeadings = [
                line == "Teacher" ? try sketch.block(line) : try #require(sketch.draft.body.first).block.index,
            ]
            #expect(reason(sketch) == .headingUnsure, "\(line)")
        }
    }

    @Test("An employer shared with the jobs before is in doubt with its line, only where the job takes it")
    func inheritedHeading() throws {
        func reasonWithAGroup(_ text: String, doubtful: Bool) throws -> CheckReason? {
            var sketch = try EntrySketch("Alpha Beta\n" + text)
            sketch.draft.head.removeFirst()
            sketch.draft.inheritedEmployer = try sketch.piece("Alpha Beta")
            sketch.draft.inheritsADoubtfulHeading = doubtful
            return reason(sketch)
        }
        #expect(try reasonWithAGroup("Teacher", doubtful: true) == .headingUnsure)
        #expect(try reasonWithAGroup("Teacher", doubtful: false) == nil)
        #expect(try reasonWithAGroup("Teacher\nAcme Ltd", doubtful: true) == nil)
    }

    // MARK: A study that holds more than its parts

    @Test("A study with a second school, or a second title a degree word opens, is checked; a job with two is not")
    func secondStudy() throws {
        let study = "BSc Biology\nExample University\n"
        try expect(study + "Riverside College", kind: .education, gives: .roleOrEmployerByOrder)
        try expect(study + "MSc Physics", kind: .education, gives: .roleOrEmployerByOrder)
        try expect(study + "- Wrote a thesis", kind: .education, gives: nil)
        try expect("Teacher\nAcme Ltd\nHospital Manager\nHarbor Hospital", kind: .experience, gives: nil)
    }

    @Test("A study with no school has no parts to exchange, whatever else it holds")
    func studyWithoutASchool() throws {
        try expect("BSc Biology\nMSc Physics", kind: .education, gives: nil)
    }

    @Test("A study whose place no word marks is checked beside a part its comma cut off")
    func unreadTextBesideThePlace() throws {
        let study = "BSc Biology\nExample University, Medford"
        try expect(study, kind: .education, gives: nil)
        try expect(study + ", Ruritania", kind: .education, gives: .roleOrEmployerByOrder)
        try expect(study + "\nRuritania", kind: .education, gives: nil)
        try expect("BSc Biology\nExample University, Bologna, Ruritania", kind: .education, gives: nil)
    }

    // MARK: A degree its comma may have cut

    @Test("A degree before a comma is checked unless the school, a date or one known place follows", arguments: [
        ("A-Levels in Mathematics, Physics and Chemistry\nExample University", true),
        ("A-Levels in Mathematics\nExample University", false),
        ("A-Levels in Mathematics, 2018 – 2021, Alpha Beta\nExample University", false),
        ("A-Levels in Mathematics\nAlpha Beta\nExample University", false),
        ("A-Levels in Mathematics, Bologna\nExample University", false),
        ("A-Levels in Mathematics, Leeds, United Kingdom\nExample University", true),
        ("A-Levels in Mathematics, Akron, Ohio\nExample University", true),
        ("A-Levels in Mathematics, Physics and Chemistry, Ohio\nExample University", true),
        ("Example University\nA-Levels in Mathematics", false),
    ])
    func cutDegree(text: String, isChecked: Bool) throws {
        try expect(text, kind: .education, gives: isChecked ? .roleOrEmployerByOrder : nil)
    }

    @Test("A school after the degree's comma spares the check only where no subject may stand before its school word",
          arguments: [
            ("Stanford University", false), ("Johns Hopkins University", false), ("Lincoln High School", false),
            ("Università di Bologna", false), ("University of Texas at Austin", false), ("Theatre Academy", false),
            ("Juilliard Drama School", false), ("Physics Lakewood University", true),
            ("Fisica Università di Bologna", true), ("Physics & Lakewood University", true),
            ("Alder Birch Cedar University", true), ("Stanford: University", true),
          ])
    func schoolAfterTheComma(school: String, isChecked: Bool) throws {
        let study = "A-Levels in Mathematics, " + school
        try expect(study, kind: .education, gives: isChecked ? .roleOrEmployerByOrder : nil)
    }
}
