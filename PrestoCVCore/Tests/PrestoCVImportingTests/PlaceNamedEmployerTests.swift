import Testing
@testable import PrestoCVImporting

/// An employer or a school whose name holds a place the lists know, "Roma Capitale" or "Sciences Po Paris", or is named
/// as an area is, "Provincia di Siena" (#296). Such a name reads as the place; where the entry names no employer (no
/// school), the place is checked, so the person sees the name that may belong elsewhere. The values stay as before: the
/// same text may be a place, "Frankfurt am Main" or "West Yorkshire", and no rule tells the two apart.
@Suite("An employer or a school whose name holds a place")
struct PlaceNamedEmployerTests {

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

    // MARK: The place may hold the employer or the school

    @Test("A place that holds a known place's name beside other words is checked where the entry names no employer",
          arguments: [
              ("Senior Planner", "Regione Veneto"),
              ("Infermiere", "ASL Napoli 1"),
              ("Kfz-Mechatroniker", "BMW Niederlassung Hamburg"),
              ("Project Manager", "Roma Capitale"),
              ("Chef de projet", "Paris Saint-Germain"),
              ("Project Manager", "Roma Capitale, Roma, Lazio"),
              ("Chef de projet", "Paris Saint-Germain, Paris, Île-de-France, France"),
          ])
    func placeThatMayHoldTheEmployer(role: String, line: String) throws {
        let result = try imported("\(role)\n\(line)")
        try #require(result.cv.experience.count == 1, "\(line)")
        let entry = result.cv.experience[0]
        #expect(entry.role?.value == role, "\(line)")
        #expect(entry.employer == nil, "\(line): the place keeps the name, as before")
        #expect(entry.location?.value == line, "\(line): the place is kept whole")
        #expect(entry.location?.check == .locationByPosition, "\(line): the place may hold the employer")
        #expect(result.reviewList.contains(ReviewItem(field: .experience(0), reason: .locationByPosition, text: line)),
                "\(line): the person sees it in the review list")
    }

    @Test("A place that opens with an area named by its form is checked where the entry names no employer", arguments: [
        "Provincia di Siena, Italia", "Regione Veneto, Italia", "Landkreis Göttingen, Deutschland",
    ])
    func areaThatMayNameAnAdministration(line: String) throws {
        let entry = try #require(try imported("Project Manager\n\(line)").cv.experience.first, "\(line)")
        #expect(entry.employer == nil, "\(line): the place keeps the name, as before")
        #expect(entry.location?.value == line, "\(line): the place is kept whole")
        #expect(entry.location?.check == .locationByPosition, "\(line): an administration is named so, as is the area")
    }

    @Test("The same place is checked on the role's line, after a dash and with the dates first", arguments: [
        "Senior Planner, Regione Veneto\n2018 – 2020",
        "Senior Planner — Regione Veneto\n2018 – 2020",
        "2018 – 2020\nSenior Planner, Regione Veneto",
    ])
    func placeOnTheRolesLine(lines: String) throws {
        let result = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText("""
        Anna Weber
        person@example.com

        Experience
        \(lines)
        """)
        let entry = try #require(result.cv.experience.first, "\(lines)")
        #expect(entry.role?.value == "Senior Planner", "\(lines)")
        #expect(entry.employer == nil, "\(lines)")
        #expect(entry.location?.value == "Regione Veneto", "\(lines)")
        #expect(entry.location?.check == .locationByPosition, "\(lines): the place may hold the employer")
    }

    @Test("A place that holds a known place's name is checked where the study names no school", arguments: [
        ("Bachelor of Arts", "Sciences Po Paris"),
        ("Laurea in Economia", "Bocconi Milano"),
        ("Grado en Derecho", "Complutense Madrid"),
    ])
    func placeThatMayHoldTheSchool(degree: String, line: String) throws {
        let result = try imported("\(degree)\n\(line)", heading: "Education", period: "2015 – 2019")
        let entry = try #require(result.cv.education.first, "\(line)")
        #expect(entry.degree?.value == degree, "\(line)")
        #expect(entry.school == nil, "\(line): the place keeps the name, as before")
        #expect(entry.location?.value == line, "\(line)")
        #expect(entry.location?.check == .locationByPosition, "\(line): the place may hold the school")
    }

    // MARK: Places the lists name, and places beside a named employer

    @Test("A place the lists name whole is not checked under a role with no employer", arguments: [
        "Berlin", "New York", "Veneto", "Berlin Germany", "10115 Berlin", "Akron, OH", "Remote",
    ])
    func placeTheListsNameWhole(line: String) throws {
        let entry = try #require(try imported("Project Manager\n\(line)").cv.experience.first, "\(line)")
        #expect(entry.employer == nil, "\(line)")
        #expect(entry.location?.value == line, "\(line)")
        #expect(entry.location?.check == nil, "\(line): every word is a place's, so it holds no employer")
    }

    @Test("A place that holds a known place's name is not checked where the entry names its role and employer",
          arguments: [
              "Store clerk\nLarkin Ltd\nFrankfurt am Main",
              "Store clerk\nLarkin Ltd, Roma Nord",
              "Store clerk at Larkin Ltd, Frankfurt am Main",
          ])
    func placeBesideItsEmployer(lines: String) throws {
        let entry = try #require(try imported(lines).cv.experience.first, "\(lines)")
        #expect(entry.employer?.value == "Larkin Ltd", "\(lines)")
        #expect(entry.location?.check == nil, "\(lines): the employer is named, so the place holds none")
    }

    @Test("An employer whose name holds a place and an organisation word stays the employer", arguments: [
        "Comune di Milano", "Berlin Partner GmbH", "Bank of America", "Stadt München",
    ])
    func organisationThatHoldsAPlace(line: String) throws {
        let entry = try #require(try imported("Project Manager\n\(line)").cv.experience.first, "\(line)")
        #expect(entry.employer?.value == line, "\(line)")
        #expect(entry.location == nil, "\(line)")
    }
}
