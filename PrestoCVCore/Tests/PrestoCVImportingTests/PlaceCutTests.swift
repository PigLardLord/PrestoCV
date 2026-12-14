import Testing
@testable import PrestoCVImporting

/// A place whose parts the place lists do not all know (#320). The lists alone never make a part of it the employer: a
/// place that may hold the employer or the school is checked, a town before the code of its province is the place where
/// the entry names its other parts, and a place keeps the bracket it opens.
@Suite("Cutting a place whose parts the lists do not all know")
struct PlaceCutTests {

    private func imported(_ lines: String, heading: String = "Experience",
                          period: String = "2019 – 2021") throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText("""
        Anna Weber
        person@example.com

        \(heading)
        \(lines)
        \(period)
        """)
    }

    // MARK: A place that may hold the employer or the school

    @Test("A place that opens with a part no list knows is checked where the entry names no employer",
          arguments: [
              ("Store clerk", "Larkin Hardware, Ohio, USA"),
              ("Verkäuferin", "Haus Lindner, Remote"),
              ("Analyst", "Medford, Ohio"),
              ("Analyst", "Leeds, West Yorkshire, United Kingdom"),
          ])
    func placeThatMayHoldTheEmployer(role: String, line: String) throws {
        let result = try imported("\(role)\n\(line)")
        try #require(result.cv.experience.count == 1, "\(line)")
        let entry = result.cv.experience[0]
        #expect(entry.role?.value == role, "\(line)")
        #expect(entry.employer == nil, "\(line): no part of the place becomes the employer")
        #expect(entry.location?.value == line, "\(line): the place is kept whole")
        #expect(entry.location?.check == .locationByPosition, "\(line): the place may hold the employer")
        #expect(result.reviewList.contains(ReviewItem(field: .experience(0), reason: .locationByPosition, text: line)),
                "\(line): the person sees it in the review list")
    }

    @Test("A place that opens with a part no list knows is checked where the study names no school")
    func placeThatMayHoldTheSchool() throws {
        let result = try imported("Bachelor of Science\nMedford, NY", heading: "Education", period: "2015 – 2019")
        try #require(result.cv.education.count == 1)
        let entry = result.cv.education[0]
        #expect(entry.degree?.value == "Bachelor of Science")
        #expect(entry.school == nil)
        #expect(entry.location?.value == "Medford, NY")
        #expect(entry.location?.check == .locationByPosition, "Medford may be the school, so the place is checked")
    }

    @Test("A place that opens with a part no list knows is checked where the entry names its employer but no role",
          arguments: ["Stockist, Ohio, USA", "Medford, Ohio"])
    func placeThatMayHoldTheRole(line: String) throws {
        let result = try imported("Larkin Ltd\n\(line)")
        let entry = try #require(result.cv.experience.first, "\(line)")
        #expect(entry.role == nil, "\(line): no part of the place becomes the role")
        #expect(entry.employer?.value == "Larkin Ltd", "\(line)")
        #expect(entry.location?.value == line, "\(line): the place is kept whole")
        #expect(entry.location?.check == .locationByPosition, "\(line): the place may hold the role")
    }

    @Test("A place that opens with a part no list knows is checked where the study names its school but no degree")
    func placeThatMayHoldTheDegree() throws {
        let result = try imported("Kent State University\nMedford, NY", heading: "Education", period: "2015 – 2019")
        let entry = try #require(result.cv.education.first)
        #expect(entry.degree == nil)
        #expect(entry.school?.value == "Kent State University")
        #expect(entry.location?.value == "Medford, NY")
        #expect(entry.location?.check == .locationByPosition, "Medford may be the degree, so the place is checked")
    }

    @Test("A place that opens with a city the lists know is not checked under an employer with no role")
    func knownPlaceUnderAnEmployer() throws {
        let entry = try #require(try imported("Larkin Ltd\nAkron, Ohio").cv.experience.first)
        #expect(entry.role == nil)
        #expect(entry.location?.value == "Akron, Ohio")
        #expect(entry.location?.check == nil, "the lists know Akron, which is no role")
    }

    @Test("A place cut at the town before a code keeps the check the cut by the lists gives its line", arguments: [
        "Store clerk\nLarkin Ltd\nAstoria, Queens, USA (NY)",
        "Store clerk\nLarkin Ltd, Astoria, Medford, USA (NY)",
    ])
    func placeKeepsTheCheckOfTheLists(lines: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first)
        try #require(entry.role?.value == "Store clerk" && entry.employer?.value == "Larkin Ltd", "\(lines)")
        #expect(entry.location?.check == .locationByPosition,
                "\(lines): the lists read the parts before USA as an unsure place, and that doubt stays")
    }

    @Test("A place that opens with a city, a region, a country or an area the lists know is not checked", arguments: [
        "Akron, Ohio", "Ohio, USA", "Provincia di Siena, Italia",
    ])
    func placeTheListsName(line: String) throws {
        let entry = try #require(try imported("Analyst\n\(line)").cv.experience.first)
        #expect(entry.employer == nil, "\(line)")
        #expect(entry.location?.value == line, "\(line)")
        #expect(entry.location?.check == nil, "\(line): the lists know its first part, which is no employer")
    }

    @Test("A place that opens with a part no list knows is not checked where the entry names its role and employer",
          arguments: [
              "Store clerk\nLarkin Ltd\nMedford, Ohio",
              "Store clerk\nLarkin Ltd\nLeeds, West Yorkshire, United Kingdom",
              "Store clerk at Larkin Ltd\nMedford, Ohio",
          ])
    func placeBesideItsEmployer(lines: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first)
        #expect(entry.employer?.value == "Larkin Ltd", "\(lines)")
        #expect(entry.location?.value == lines.split(separator: "\n").last.map(String.init), "\(lines)")
        #expect(entry.location?.check == nil, "\(lines): the employer is named, so the place holds none")
    }

    // MARK: A town before the code of its province or state

    @Test("A town before the code of its province or state is the place where the entry names its role and employer",
          arguments: [
              ("Store clerk\nCEFLA Società Cooperativa, Imola (BO)", "CEFLA Società Cooperativa", "Imola (BO)"),
              ("Store clerk\nLarkin Ltd\nMedford (NY)", "Larkin Ltd", "Medford (NY)"),
              ("Store clerk at Larkin Ltd, Medford (NY)", "Larkin Ltd", "Medford (NY)"),
              ("Store clerk, Larkin Ltd, Medford (NY)", "Larkin Ltd", "Medford (NY)"),
          ])
    func townBeforeACode(lines: String, employer: String, place: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first)
        #expect(entry.role?.value == "Store clerk", "\(lines)")
        #expect(entry.employer?.value == employer, "\(lines)")
        #expect(entry.location?.value == place, "\(lines): the town is part of the place")
        #expect(entry.location?.check == nil, "\(lines)")
        #expect(entry.details.isEmpty, "\(lines): the town is no detail")
    }

    @Test("A town before the code of its province is the place of a study that names its school")
    func studyTownBeforeACode() throws {
        let result = try imported("Bachelor of Science\nKent State University, Montevarchi (AR)", heading: "Education",
                                  period: "2015 – 2019")
        let entry = try #require(result.cv.education.first)
        #expect(entry.school?.value == "Kent State University")
        #expect(entry.location?.value == "Montevarchi (AR)")
        #expect(entry.details.isEmpty)
    }

    @Test("Where the entry leaves its role or employer to the part before a code, that part stays out of the place",
          arguments: [
              ("Store clerk\nLarkin Hardware (NY)", "Store clerk", "Larkin Hardware"),
              ("Larkin Ltd\nNight Porter (NY)", "Night Porter", "Larkin Ltd"),
              ("Larkin Ltd\nConcierge (NY)", "Concierge", "Larkin Ltd"),
          ])
    func partBeforeACodeThatMayBeAMainPart(lines: String, role: String, employer: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first)
        #expect(entry.role?.value == role, "\(lines)")
        #expect(entry.employer?.value == employer, "\(lines)")
        #expect(entry.location?.value == "NY", "\(lines): the part may be the role or the employer, not the town")
    }

    @Test("A part before brackets that hold no code, or that is no town, stays in the details", arguments: [
        ("Store clerk\nLarkin Ltd, Contract (Remote)", "Contract"),
        ("Store clerk\nLarkin Ltd, Contract (EMEA)", "Contract"),
        ("Store clerk\nLarkin Ltd, Contract (Hr)", "Contract"),
        ("Store clerk\nLarkin Ltd, Shift Supervisor (NY)", "Shift Supervisor"),
        ("Store clerk at Larkin Ltd, Shift Supervisor (NY)", "Shift Supervisor"),
        ("Store clerk at Larkin Ltd, Night Shift\nBerlin", "Night Shift"),
    ])
    func partBeforeBracketsThatIsNoTown(lines: String, part: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first)
        #expect(entry.employer?.value == "Larkin Ltd", "\(lines)")
        #expect(entry.details.map(\.value) == [part], "\(lines): the part stays visible in the details")
        #expect(entry.location?.value.contains(part) == false, "\(lines): the part is no part of the place")
    }

    // MARK: A place that opens a bracket

    @Test("A place keeps the bracket it opens", arguments: [
        ("Senior iOS Engineer — Kestrel Cloud, Hamburg (fully remote)", "Hamburg (fully remote)"),
        ("Store clerk\nLarkin Ltd, Berlin (Remote)", "Berlin (Remote)"),
        ("Verkäuferin\nHaus Lindner, Berlin (Hybrid)", "Berlin (Hybrid)"),
    ])
    func placeKeepsItsBracket(lines: String, place: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first)
        #expect(entry.location?.value == place, "\(lines)")
    }

    @Test("A place takes no bracket it does not open, and no text after a bracket its line leaves open", arguments: [
        ("Store clerk (Larkin Ltd, Berlin)", "Berlin"),
        ("Store clerk\nLarkin Ltd, Berlin (Remote, part-time", "Berlin (Remote"),
    ])
    func placeTakesNoOtherBracket(lines: String, ending: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first)
        #expect(entry.location?.value.hasSuffix(ending) == true, "\(lines): \(entry.location?.value ?? "no place")")
    }
}
