import Testing
import PrestoCVDomain
@testable import PrestoCVImporting

/// The check a value of a list keeps where the head its kept lines would make takes it (#777), on values and fields set
/// by hand: the parts of a value it looks at, what taking a value means, the checks it leaves alone and the steps it
/// counts (R8). The whole import of such lists is tested in `ListBeforeTheProfileTests`.
@Suite("Kept head lines")
struct KeptHeadLinesTests {
    /// A list whose last lines a head could start with, one value a line.
    static let text = "Anna Weber\nSkills\nSwift Programming\nThomas Kiel\nSenior Nurse\nExperience\n"

    static func document(_ text: String = text) -> SourceDocument {
        DocumentBuilder.build(lines: PlainTextReader.lines(of: text).map { RawLine(text: $0) }, format: .pastedText).0
    }

    /// The span of the line of `text` that reads `line`.
    static func line(_ line: String, of text: String = text) throws -> SourceSpan {
        let document = document(text)
        return try #require(document.blocks.first { document.text(of: $0.span) == line }, "no line \(line)").span
    }

    static func checked(_ cv: ImportedCV, by fields: [KeptHeadLines.Field]) throws -> (cv: ImportedCV, steps: Int) {
        var findings = Findings(document: document())
        findings.cv = cv
        let before = findings.work.steps
        try KeptHeadLines.check(fields, in: &findings)
        return (findings.cv, findings.work.steps - before)
    }

    static func skills(_ spans: [SourceSpan], check: CheckReason? = nil) -> ImportedCV {
        var cv = ImportedCV()
        cv.skills = spans.map { Sourced(value: "a skill", spans: [$0], check: check) }
        return cv
    }

    // MARK: What taking a value means

    @Test("A value that a field of the head takes in part keeps the field's check, as one the field takes whole")
    func aValueTakenInPart() throws {
        let line = try Self.line("Thomas Kiel")
        let kiel = SourceSpan(line.lowerBound + 7, line.upperBound)
        let result = try Self.checked(Self.skills([line, kiel]), by: [.init(spans: [kiel], check: .nameByPosition)])
        #expect(result.cv.skills.map(\.check) == [.nameByPosition, .nameByPosition],
                "the whole line holds the part the field takes; the part is the field")
    }

    @Test("A value that ends where a field of the head starts, or starts where it ends, is not taken: no check")
    func aValueBesideTheField() throws {
        let line = try Self.line("Thomas Kiel")
        let thomas = SourceSpan(line.lowerBound, line.lowerBound + 6)
        let kiel = SourceSpan(line.lowerBound + 6, line.upperBound)
        let before = try Self.checked(Self.skills([thomas]), by: [.init(spans: [kiel], check: .nameByPosition)])
        #expect(before.cv.skills.map(\.check) == [nil], "spans that only touch share no text")
        let after = try Self.checked(Self.skills([kiel]), by: [.init(spans: [thomas], check: .nameByPosition)])
        #expect(after.cv.skills.map(\.check) == [nil], "spans that only touch share no text")
    }

    @Test("A value over two lines and a field on its second line, or the other way round, keep the field's check")
    func valuesAndFieldsOverTwoLines() throws {
        let swift = try Self.line("Swift Programming")
        let thomas = try Self.line("Thomas Kiel")
        let both = SourceSpan(swift.lowerBound, thomas.upperBound)
        let valueOverTwo = try Self.checked(Self.skills([both]), by: [.init(spans: [thomas], check: .titleByPosition)])
        #expect(valueOverTwo.cv.skills.map(\.check) == [.titleByPosition])
        let fieldOverTwo = try Self.checked(Self.skills([thomas]), by: [.init(spans: [both], check: .titleByPosition)])
        #expect(fieldOverTwo.cv.skills.map(\.check) == [.titleByPosition])
    }

    // MARK: The parts of a value

    @Test("A language keeps the check on its name when the head would take only its level or the words of its level",
          arguments: ["level", "levelWords"])
    func languageTakenByItsLevel(part: String) throws {
        let swift = try Self.line("Swift Programming")
        let thomas = try Self.line("Thomas Kiel")
        var language = ImportedLanguage(name: Sourced(value: "Swift", spans: [swift]))
        if part == "level" {
            language.level = Sourced(value: .c2, spans: [thomas], reading: .languageLevel)
        } else {
            language.levelWords = Sourced(value: "Thomas Kiel", spans: [thomas])
        }
        var cv = ImportedCV()
        cv.languages = [language]
        let result = try Self.checked(cv, by: [.init(spans: [thomas], check: .locationByPosition)])
        #expect(result.cv.languages.map(\.name.check) == [.locationByPosition])
    }

    @Test("A certification keeps the check when the head would take only its issuer, year, link or description",
          arguments: ["issuer", "year", "link", "description"])
    func certificationTakenByAPart(part: String) throws {
        let swift = try Self.line("Swift Programming")
        let thomas = try Self.line("Thomas Kiel")
        var certification = ImportedCertification(name: Sourced(value: "Swift Programming", spans: [swift]))
        switch part {
        case "issuer": certification.issuer = Sourced(value: "Thomas Kiel", spans: [thomas])
        case "year": certification.year = Sourced(value: 2020, spans: [thomas], reading: .period)
        case "link": certification.link = Sourced(value: try #require(WebLink("https://example.com")), spans: [thomas])
        default: certification.description = Sourced(value: "Thomas Kiel", spans: [thomas])
        }
        var cv = ImportedCV()
        cv.certifications = [certification]
        let result = try Self.checked(cv, by: [.init(spans: [thomas], check: .locationByPosition)])
        #expect(result.cv.certifications.map(\.check) == [.locationByPosition])
    }

    // MARK: The checks it leaves alone

    @Test("A value of a list that already has a check keeps its own, whether the head would take it or not")
    func aCheckOfItsOwnStays() throws {
        let swift = try Self.line("Swift Programming")
        let thomas = try Self.line("Thomas Kiel")
        var cv = Self.skills([thomas, swift], check: .headingUnsure)
        cv.languages = [thomas, swift].map {
            ImportedLanguage(name: Sourced(value: "a language", spans: [$0], check: .headingUnsure))
        }
        cv.certifications = [thomas, swift].map {
            ImportedCertification(name: Sourced(value: "a course", spans: [$0]), check: .headingUnsure)
        }
        let result = try Self.checked(cv, by: [.init(spans: [thomas], check: .locationByPosition)])
        #expect(result.cv.skills.map(\.check) == [.headingUnsure, .headingUnsure])
        #expect(result.cv.languages.map(\.name.check) == [.headingUnsure, .headingUnsure])
        #expect(result.cv.certifications.map(\.check) == [.headingUnsure, .headingUnsure])
    }

    // MARK: The steps it counts

    @Test("Each line a field lies in counts a step, and each look at a line of a value one, and one for each field")
    func theLooksCount() throws {
        let swift = try Self.line("Swift Programming")
        let thomas = try Self.line("Thomas Kiel")
        let field = KeptHeadLines.Field(spans: [thomas], check: .nameByPosition)
        let result = try Self.checked(Self.skills([swift, thomas]), by: [field])
        // One line for the field; one look at the line of "Swift Programming", where no field lies, and one at the line
        // of "Thomas Kiel" and its field
        #expect(result.steps >= 1 + 1 + 2, "\(result.steps) steps")
    }

    // MARK: The head of the kept lines

    @Test("With no line kept by a list, nothing is split again and no step is counted")
    func noKeptLineNoSplit() throws {
        let text = "Anna Weber\nanna.weber@example.com\nSkills\nswift programming\ndata analysis\nExperience\n"
        var findings = Findings(document: Self.document(text))
        let sections = SectionSegmenter.sections(of: findings.document)
        let fields = try KeptHeadLines.fields(of: sections, findings: &findings)
        #expect(fields.isEmpty)
        #expect(findings.work.steps == 0, "\(findings.work.steps) steps")
    }

    @Test("A kept line has the document split again, and the split counts against the budget of the reading")
    func theSplitCounts() throws {
        let text = "Anna Weber\nanna.weber@example.com\nSkills\nSwift Programming\nThomas Kiel\nExperience\n"
        var findings = Findings(document: Self.document(text))
        let sections = SectionSegmenter.sections(of: findings.document)
        try #require(sections.contains { !$0.keptHeadLines.isEmpty }, "the list keeps \"Thomas Kiel\"")
        var split = AnalysisWork.standard
        _ = try SectionSegmenter.sections(of: findings.document, keepingListItems: false, work: &split)
        _ = try KeptHeadLines.fields(of: sections, findings: &findings)
        #expect(findings.work.steps >= split.steps, "\(findings.work.steps) steps, the split alone \(split.steps)")
    }

    @Test("Every contact the head of the kept lines holds is a field with the place's check, as its first line is")
    func theContactsAreFields() throws {
        let text = "Anna Weber\nanna.weber@example.com\n+49 170 1234567\nlinkedin.com/in/anna-weber\nSkills\n"
            + "Swift Programming\nThomas Kiel\nExperience\n"
        var findings = Findings(document: Self.document(text))
        let sections = SectionSegmenter.sections(of: findings.document)
        let fields = try KeptHeadLines.fields(of: sections, findings: &findings)
        for line in ["anna.weber@example.com", "+49 170 1234567", "linkedin.com/in/anna-weber", "Thomas Kiel"] {
            let span = try Self.line(line, of: text)
            let held = fields.contains { $0.check == .locationByPosition && $0.spans.allSatisfy(span.contains) }
            #expect(held, "\(line)")
        }
    }
}
