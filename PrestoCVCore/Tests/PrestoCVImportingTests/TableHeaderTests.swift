import Testing
@testable import PrestoCVImporting

/// A table whose first row names the columns, as chat assistants write experience and education (ADR 0027): the
/// columns are read by the header's words, and the header row and the separator row are markup, never data.
@Suite("Reading a table by its header row")
struct TableHeaderTests {

    private func importText(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    private func noLoss(_ result: ImportResult) {
        #expect(Coverage.lost(result).isEmpty, "lost \(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("An English table: the header and the separator are markup, the columns are read by their names")
    func english() throws {
        let result = try importText("""
        Experience
        | Period | Employer | Role | Tasks |
        |---|---|---|---|
        | 2020 – 2022 | Northgate Academy | Teaching Assistant | Supported pupils |
        | 2018 – 2020 | Riverside School | Tutor | Ran workshops |
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Teaching Assistant", "Tutor"])
        #expect(jobs.map { $0.employer?.value } == ["Northgate Academy", "Riverside School"])
        #expect(jobs.map { $0.location?.value } == [nil, nil])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported pupils"], ["Ran workshops"]])
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018])
        #expect(jobs.allSatisfy { $0.check == nil })
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("A German table")
    func german() throws {
        let result = try importText("""
        Berufserfahrung
        | Zeitraum | Unternehmen | Rolle | Aufgaben |
        |---|---|---|---|
        | 2021 – 2023 | Beispiel Werke | Mechatroniker | Wartung von Anlagen |
        | 2018 – 2021 | Muster Technik | Monteur | Montage von Schaltschränken |
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Mechatroniker", "Monteur"])
        #expect(jobs.map { $0.employer?.value } == ["Beispiel Werke", "Muster Technik"])
        #expect(jobs.map { $0.details.map(\.value) } == [["Wartung von Anlagen"], ["Montage von Schaltschränken"]])
        #expect(jobs.map { $0.period?.value.start.year } == [2021, 2018])
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("The same table with its columns in another order", arguments: [
        """
        Experience
        | Role | Period | Employer | Tasks |
        |---|---|---|---|
        | Teaching Assistant | 2020 – 2022 | Northgate Academy | Supported pupils |
        | Tutor | 2018 – 2020 | Riverside School | Ran workshops |
        """,
        """
        Experience
        | Tasks | Employer | Role | Period |
        |---|---|---|---|
        | Supported pupils | Northgate Academy | Teaching Assistant | 2020 – 2022 |
        | Ran workshops | Riverside School | Tutor | 2018 – 2020 |
        """,
    ])
    func otherOrder(_ text: String) throws {
        let result = try importText(text)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Teaching Assistant", "Tutor"])
        #expect(jobs.map { $0.employer?.value } == ["Northgate Academy", "Riverside School"])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported pupils"], ["Ran workshops"]])
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018])
        noLoss(result)
    }

    @Test("An education table: school, degree and period")
    func education() throws {
        let result = try importText("""
        Education
        | School | Degree | Period |
        |---|---|---|
        | Example University | BSc Biology | 2014 – 2017 |
        | Sample College | Diploma in Nursing | 2011 – 2014 |
        """)
        let studies = result.cv.education
        #expect(studies.map { $0.school?.value } == ["Example University", "Sample College"])
        #expect(studies.map { $0.degree?.value } == ["BSc Biology", "Diploma in Nursing"])
        #expect(studies.map { $0.period?.value.start.year } == [2014, 2011])
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("A table whose header has no known word keeps today's reading, flags its entries and loses nothing")
    func unknownHeader() throws {
        let result = try importText("""
        Experience
        | Alpha | Beta | Gamma |
        |---|---|---|
        | Teaching Assistant | Northgate Academy | 2020 – 2022 |
        | Tutor | Riverside School | 2018 – 2020 |
        """)
        #expect(!result.cv.experience.isEmpty)
        #expect(result.cv.experience.allSatisfy { $0.check != nil })
        noLoss(result)
    }

    // MARK: Each table on its own

    @Test("Two tables with different column orders in one section are each read by their own header")
    func twoTables() throws {
        let result = try importText("""
        Experience
        | Role | Employer | Period |
        |---|---|---|
        | Teaching Assistant | Northgate Academy | 2020 – 2022 |
        | Tutor | Riverside School | 2018 – 2020 |

        | Employer | Role | Period |
        |---|---|---|
        | Harbor Systems | Planner | 2015 – 2017 |
        | Kestrel Cloud | Analyst | 2012 – 2015 |
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Teaching Assistant", "Tutor", "Planner", "Analyst"])
        #expect(jobs.map { $0.employer?.value } == ["Northgate Academy", "Riverside School", "Harbor Systems", "Kestrel Cloud"])
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018, 2015, 2012])
        #expect(jobs.allSatisfy { $0.check == nil })
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("Two tables with no blank line between them: the second header is markup, not an entry")
    func adjacentTables() throws {
        let result = try importText("""
        Experience
        | Role | Employer | Period |
        |---|---|---|
        | Teaching Assistant | Northgate Academy | 2020 – 2022 |
        | Employer | Role | Period |
        |---|---|---|
        | Harbor Systems | Planner | 2015 – 2017 |
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Teaching Assistant", "Planner"])
        #expect(jobs.map { $0.employer?.value } == ["Northgate Academy", "Harbor Systems"])
        noLoss(result)
    }

    @Test("A row with fewer cells than the header is read by its dates, opens its own job and is flagged")
    func shortRow() throws {
        let result = try importText("""
        Experience
        | Period | Employer | Role | Tasks |
        |---|---|---|---|
        | 2020 – 2022 | Northgate Academy | Teaching Assistant | Supported pupils |
        | Tutor | Riverside School | 2018 – 2020 |
        | 2015 – 2017 | Harbor Systems | Planner | Drew up plans |
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 3)
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018, 2015])
        #expect(jobs.map { $0.role?.value } == ["Teaching Assistant", "Tutor", "Planner"])
        #expect(jobs.map { $0.employer?.value } == ["Northgate Academy", "Riverside School", "Harbor Systems"])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported pupils"], [], ["Drew up plans"]])
        #expect(jobs.map { $0.check == nil } == [true, false, true])
        noLoss(result)
    }

    @Test("A row with more cells than the header keeps every cell and is flagged")
    func longRow() throws {
        let result = try importText("""
        Experience
        | Period | Employer | Role |
        |---|---|---|
        | 2020 – 2022 | Northgate Academy | Teaching Assistant |
        | 2018 – 2020 | Riverside School | Tutor | Part time |
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 2)
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018])
        #expect(jobs.first?.check == nil)
        #expect(jobs.last?.check != nil)
        let last = jobs.last
        let kept = (last?.details.map(\.value) ?? []) + result.unplaced.map(\.text) + [last?.role?.value, last?.employer?.value, last?.location?.value].compactMap { $0 }
        #expect(kept.contains { $0.contains("Part time") })
        noLoss(result)
    }

    @Test("Plain dated entries before and after a table keep their own boundaries")
    func plainEntriesAround() throws {
        let result = try importText("""
        Experience
        Analyst at Kestrel Cloud, 2012 – 2015
        - Built reports

        | Period | Employer | Role |
        |---|---|---|
        | 2020 – 2022 | Northgate Academy | Teaching Assistant |

        Planner at Harbor Systems, 2015 – 2017
        - Drew up plans
        Tutor at Riverside School, 2018 – 2020
        - Ran workshops
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Analyst", "Teaching Assistant", "Planner", "Tutor"])
        #expect(jobs.map { $0.employer?.value } == ["Kestrel Cloud", "Northgate Academy", "Harbor Systems", "Riverside School"])
        #expect(jobs.map { $0.period?.value.start.year } == [2012, 2020, 2015, 2018])
        #expect(jobs.map { $0.details.map(\.value) } == [["Built reports"], [], ["Drew up plans"], ["Ran workshops"]])
        #expect(jobs.allSatisfy { $0.check == nil })
        noLoss(result)
    }

    @Test("A plain dated entry right under a table, with no blank line, is not a row of it")
    func plainEntryUnderTable() throws {
        let result = try importText("""
        Experience
        | Period | Employer | Role |
        |---|---|---|
        | 2020 – 2022 | Northgate Academy | Teaching Assistant |
        Planner at Harbor Systems, 2015 – 2017
        - Drew up plans
        Tutor at Riverside School, 2018 – 2020
        - Ran workshops
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Teaching Assistant", "Planner", "Tutor"])
        #expect(jobs.map { $0.details.map(\.value) } == [[], ["Drew up plans"], ["Ran workshops"]])
        noLoss(result)
    }

    @Test("A section with no table reads its entries by their dates")
    func noTable() throws {
        let result = try importText("""
        Experience
        Planner at Harbor Systems, 2015 – 2017
        - Drew up plans
        Tutor at Riverside School, 2018 – 2020
        - Ran workshops
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == ["Planner", "Tutor"])
        #expect(jobs.map { $0.details.map(\.value) } == [["Drew up plans"], ["Ran workshops"]])
        #expect(jobs.allSatisfy { $0.check == nil })
        noLoss(result)
    }

    @Test("A table whose header has no known word flags only its own rows, not the entries around it")
    func unknownHeaderAmongPlainEntries() throws {
        let result = try importText("""
        Experience
        Analyst at Kestrel Cloud, 2012 – 2015
        - Built reports

        | Alpha | Beta | Gamma |
        |---|---|---|
        | Teaching Assistant | Northgate Academy | 2020 – 2022 |
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 2)
        #expect(jobs.first?.check == nil)
        #expect(jobs.last?.check != nil)
        noLoss(result)
    }

    // MARK: Gaps and continuations

    @Test("Blank lines between the data rows of one table keep the header's columns", arguments: [
        ("Experience", "| Employer | Role | Period |", "Chief Wizard", "Quillon Brae", "Growth Hacker", "Fennick Mere"),
        ("Berufserfahrung", "| Unternehmen | Rolle | Zeitraum |", "Hofnarr", "Quillon Brae", "Wolkenflüsterer", "Fennick Mere"),
        ("Esperienza", "| Datore di lavoro | Ruolo | Periodo |", "Stregone", "Quillon Brae", "Domatore di nuvole", "Fennick Mere"),
    ])
    func blankLinesBetweenRows(_ heading: String, _ header: String, _ roleA: String, _ employerA: String,
                               _ roleB: String, _ employerB: String) throws {
        let result = try importText("""
        \(heading)
        \(header)
        |---|---|---|
        | \(employerA) | \(roleA) | 2020 – 2022 |

        | \(employerB) | \(roleB) | 2018 – 2020 |

        | Ostrel Vane | Zorn | 2016 – 2018 |

        Planner at Harbor Systems, 2015 – 2017
        - Drew up plans

        | Role | Employer | Period |
        |---|---|---|
        | Dock Hand | Mirelle Bay | 2012 – 2015 |
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == [roleA, roleB, "Zorn", "Planner", "Dock Hand"])
        #expect(jobs.map { $0.employer?.value } == [employerA, employerB, "Ostrel Vane", "Harbor Systems", "Mirelle Bay"])
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018, 2016, 2015, 2012])
        #expect(jobs.map { $0.details.map(\.value) } == [[], [], [], ["Drew up plans"], []])
        #expect(jobs.allSatisfy { $0.check == nil })
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("A row of another size after a blank line stays in the table: it is flagged and the rows after it keep the header",
          arguments: [
              "| Tutor | Riverside School | 2018 – 2020 |",
              "| Tutor | Riverside School | 2018 – 2020 | Ran workshops | Part time |",
          ])
    func oddRowAfterAGap(_ odd: String) throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |

        \(odd)
        | Harbor Systems | Planner | 2015 – 2017 | Drew up plans |

        | Quillon Brae | Chief Wizard | 2012 – 2015 | Brewed potions |
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 4)
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018, 2015, 2012])
        // A short row the header cannot place leaves the rows after it flagged; a long one does not
        let isShort = odd == "| Tutor | Riverside School | 2018 – 2020 |"
        #expect(jobs.map { $0.check == nil } == [true, false, !isShort, !isShort])
        let after = Array(jobs.suffix(2))
        #expect(after.map { $0.employer?.value } == ["Harbor Systems", "Quillon Brae"])
        #expect(after.map { $0.role?.value } == ["Planner", "Chief Wizard"])
        #expect(after.map { $0.location?.value } == [nil, nil])
        #expect(after.map { $0.details.map(\.value) } == [["Drew up plans"], ["Brewed potions"]])
        #expect(jobs.first?.employer?.value == "Northgate Academy")
        #expect(jobs.first?.role?.value == "Teaching Assistant")
        noLoss(result)
    }

    @Test("A row one cell short or long whose period cell sits where the missing or extra cell explains it stays in the table",
          arguments: [
              "| Tutor | 2018 – 2020 | Ran workshops |",
              "| Tutor | Riverside School | Extra | 2018 – 2020 | Ran workshops |",
          ])
    func shiftedPeriodAfterAGap(_ odd: String) throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |

        \(odd)
        | Harbor Systems | Planner | 2015 – 2017 | Drew up plans |
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 3)
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018, 2015])
        // A short row the header cannot place leaves the rows after it flagged; a long one does not
        #expect(jobs.map { $0.check == nil } == [true, false, odd == "| Tutor | Riverside School | Extra | 2018 – 2020 | Ran workshops |"])
        let last = try #require(jobs.last)
        #expect(last.employer?.value == "Harbor Systems")
        #expect(last.role?.value == "Planner")
        #expect(last.details.map(\.value) == ["Drew up plans"])
        noLoss(result)
    }

    @Test("A short bar line after a blank line is no row of the table: the next four-cell row is not read by its header")
    func headingAfterAGapEndsTheTable() throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |

        | Selected work | 2018 – 2020 |
        | 2015 – 2017 | Harbor Systems | Planner | Drew up plans |
        """)
        let jobs = result.cv.experience
        #expect(jobs.first?.employer?.value == "Northgate Academy")
        #expect(jobs.first?.role?.value == "Teaching Assistant")
        #expect(jobs.last?.period?.value.start.year == 2015)
        #expect(jobs.last?.employer?.value != "2015 – 2017")
        noLoss(result)
    }

    @Test("A three-cell heading after a blank line ends the table: the four-cell row after it, in another order, is not read by the header")
    func headingOfThreeCellsAfterAGap() throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |

        | Selected work | Period | Summary |
        | 2015 – 2017 | Harbor Systems | Planner | Drew up plans |
        """)
        let jobs = result.cv.experience
        let job = jobs.first { $0.period?.value.start.year == 2015 }
        #expect(job != nil)
        #expect(job?.employer?.value != "2015 – 2017")
        #expect(job?.role?.value != "Harbor Systems")
        #expect(job?.employer?.value == "Harbor Systems")
        #expect(job?.role?.value == "Planner")
        #expect(jobs.first?.employer?.value == "Northgate Academy")
        noLoss(result)
    }

    @Test("A dated three-cell heading after a blank line is not kept as a short row: the four-cell row after it is not read by the old header",
          arguments: [
              "| Harbor Systems | Planner | 2015 – 2017 | Drew up plans |",
              "| Harbor Systems | 2015 – 2017 | Planner | Drew up plans |",
              "| 2015 – 2017 | Harbor Systems | Planner | Drew up plans |",
          ])
    func datedHeadingOfThreeCellsAfterAGap(_ next: String) throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |

        | Selected work | 2018 – 2020 | Summary |
        \(next)
        """)
        let jobs = result.cv.experience
        let job = try #require(jobs.first { $0.period?.value.start.year == 2015 })
        #expect(job.employer?.value == "Harbor Systems")
        #expect(job.role?.value == "Planner")
        #expect(job.check != nil)
        #expect(jobs.first?.employer?.value == "Northgate Academy")
        noLoss(result)
    }

    @Test("A heading with a word no list names, after a blank line, leaves the row after it flagged, whatever its column order",
          arguments: [
              "| Selected work | 2018 – 2020 | Responsibilities |",
              "| Freelance | 2018 – 2020 | Clients |",
          ])
    func unlistedHeadingAfterAGap(_ heading: String) throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |

        \(heading)
        | Planner | Harbor Systems | 2015 – 2017 | Drew up plans |
        """)
        let jobs = result.cv.experience
        let job = try #require(jobs.first { $0.period?.value.start.year == 2015 })
        #expect(job.check != nil)
        #expect(jobs.first?.employer?.value == "Northgate Academy")
        #expect(jobs.first?.check == nil)
        noLoss(result)
    }

    @Test("After a short row the header cannot place, the full rows keep the header's mapping and are flagged until the next header")
    func rowsAfterAShortRowAreFlagged() throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |

        | Tutor | 2018 – 2020 | Ran workshops |
        | Harbor Systems | Planner | 2015 – 2017 | Drew up plans |
        | Quillon Brae | Chief Wizard | 2012 – 2014 | Brewed potions |
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 4)
        #expect(jobs.map { $0.check == nil } == [true, false, false, false])
        let after = Array(jobs.suffix(2))
        #expect(after.map { $0.employer?.value } == ["Harbor Systems", "Quillon Brae"])
        #expect(after.map { $0.role?.value } == ["Planner", "Chief Wizard"])
        noLoss(result)
    }

    @Test("A row whose date is not in the header's period column is not read by the header, and the rows after it still are")
    func dateInTheWrongColumn() throws {
        let result = try importText("""
        Experience
        | Employer | Role | Period | Tasks |
        |---|---|---|---|
        | Northgate Academy | Teaching Assistant | 2020 – 2022 | Supported pupils |
        | 2015 – 2017 | Harbor Systems | Planner | Drew up plans |
        | Riverside School | Tutor | 2018 – 2020 | Ran workshops |
        """)
        let jobs = result.cv.experience
        let odd = jobs.first { $0.period?.value.start.year == 2015 }
        #expect(odd?.employer?.value != "2015 – 2017")
        #expect(odd?.role?.value != "Harbor Systems")
        #expect(odd?.employer?.value == "Harbor Systems")
        #expect(odd?.role?.value == "Planner")
        let last = jobs.first { $0.period?.value.start.year == 2018 }
        #expect(last?.employer?.value == "Riverside School")
        #expect(last?.role?.value == "Tutor")
        #expect(last?.details.map(\.value) == ["Ran workshops"])
        noLoss(result)
    }

    @Test("Bullets and an undated line under a table row stay that job's details", arguments: [
        ("Experience", "| Period | Employer | Role | Tasks |", "Teaching Assistant", "Northgate Academy",
         "Helped with reading", "Covered two classes"),
        ("Berufserfahrung", "| Zeitraum | Unternehmen | Rolle | Aufgaben |", "Mechatroniker", "Beispiel Werke",
         "Wartung der Pumpen", "Schichtleitung am Wochenende"),
        ("Esperienza", "| Periodo | Datore di lavoro | Ruolo | Mansioni |", "Tecnico", "Esempio Impianti",
         "Controllo delle pompe", "Turni nel fine settimana"),
    ])
    func continuation(_ heading: String, _ header: String, _ role: String, _ employer: String,
                      _ bullet: String, _ line: String) throws {
        let result = try importText("""
        \(heading)
        \(header)
        |---|---|---|---|
        | 2020 – 2022 | \(employer) | \(role) | Supported pupils |
        - \(bullet)
        - Ran a club
        \(line)
        | 2018 – 2020 | Riverside School | Tutor | Ran workshops |
        - Kept the registers
        Planner at Harbor Systems, 2015 – 2017
        - Drew up plans
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 3)
        #expect(jobs.map { $0.role?.value } == [role, "Tutor", "Planner"])
        #expect(jobs.map { $0.employer?.value } == [employer, "Riverside School", "Harbor Systems"])
        #expect(jobs.map { $0.details.map(\.value) } == [
            ["Supported pupils", bullet, "Ran a club", line],
            ["Ran workshops", "Kept the registers"],
            ["Drew up plans"],
        ])
        #expect(jobs.allSatisfy { $0.check == nil })
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("A single-cell row inside a table continues the job above and the table goes on")
    func singleCellRow() throws {
        let result = try importText("""
        Experience
        | Period | Employer | Role |
        |---|---|---|
        | 2020 – 2022 | Northgate Academy | Teaching Assistant |
        | Supported more pupils |
        | 2018 – 2020 | Riverside School | Tutor |
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 2)
        #expect(jobs.map { $0.role?.value } == ["Teaching Assistant", "Tutor"])
        #expect(jobs.map { $0.employer?.value } == ["Northgate Academy", "Riverside School"])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported more pupils"], []])
        #expect(jobs.allSatisfy { $0.check == nil })
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("A row the header does not explain keeps the bullets under it, flagged with it")
    func bulletUnderUnexplainedRow() throws {
        let result = try importText("""
        Experience
        | Alpha | Beta | Gamma |
        |---|---|---|
        | Teaching Assistant | Northgate Academy | 2020 – 2022 |
        - Supported pupils
        """)
        let jobs = result.cv.experience
        #expect(jobs.count == 1)
        #expect(jobs.first?.details.map(\.value) == ["Supported pupils"])
        #expect(jobs.first?.check != nil)
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    // MARK: Lines that only look like the table's

    @Test("After a gap, a line of tab-separated columns, with no bars, is an ordinary entry, in its own field order", arguments: [
        ("Experience", "| Employer | Role | Period |", "Northgate Academy", "Teaching Assistant",
         "Tutor\tRiverside School\t2018 – 2020", "Tutor", "Riverside School"),
        ("Berufserfahrung", "| Unternehmen | Rolle | Zeitraum |", "Beispiel Werke", "Mechatroniker",
         "Monteur\tMuster Technik\t2018 – 2020", "Monteur", "Muster Technik"),
        ("Esperienza", "| Datore di lavoro | Ruolo | Periodo |", "Esempio Impianti", "Tecnico",
         "Cuoco\tTrattoria Sole\t2018 – 2020", "Cuoco", "Trattoria Sole"),
    ])
    func ordinaryEntryAfterAGap(_ heading: String, _ header: String, _ employer: String, _ role: String,
                                _ plain: String, _ plainRole: String, _ plainEmployer: String) throws {
        let result = try importText("""
        \(heading)
        \(header)
        |---|---|---|
        | \(employer) | \(role) | 2020 – 2022 |

        \(plain)
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == [role, plainRole])
        #expect(jobs.map { $0.employer?.value } == [employer, plainEmployer])
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2018])
        noLoss(result)
    }

    @Test("A heading with no date right under a table row belongs to the dated entry after it", arguments: [
        ("Experience", "| Period | Employer | Role |", "Northgate Academy", "Teaching Assistant",
         "Harbor Systems", "Planner, 2015 – 2017", "Planner"),
        ("Berufserfahrung", "| Zeitraum | Unternehmen | Rolle |", "Beispiel Werke", "Mechatroniker",
         "Hafen Systeme GmbH", "Planer, 2015 – 2017", "Planer"),
        ("Esperienza", "| Periodo | Datore di lavoro | Ruolo |", "Esempio Impianti", "Tecnico",
         "Porto Sistemi SRL", "Pianificatore, 2015 – 2017", "Pianificatore"),
    ])
    func headingBeforeADatedEntry(_ heading: String, _ header: String, _ employer: String, _ role: String,
                                  _ nextEmployer: String, _ nextLine: String, _ nextRole: String) throws {
        let result = try importText("""
        \(heading)
        \(header)
        |---|---|---|
        | 2020 – 2022 | \(employer) | \(role) |
        \(nextEmployer)
        \(nextLine)
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == [role, nextRole])
        #expect(jobs.map { $0.employer?.value } == [employer, nextEmployer])
        #expect(jobs.map { $0.period?.value.start.year } == [2020, 2015])
        #expect(jobs.map { $0.details.map(\.value) } == [[], []])
        noLoss(result)
    }

    @Test("An employer, a role and a period on three lines under a table row head the next entry, whole", arguments: [
        ("Experience", "| Period | Employer | Role |", "Northgate Academy", "Teaching Assistant",
         "Harbor Systems Ltd", "Planner", "2015 – 2017"),
        ("Berufserfahrung", "| Zeitraum | Unternehmen | Rolle |", "Beispiel Werke", "Mechatroniker",
         "Hafen Systeme GmbH", "Planer", "2015 – 2017"),
        ("Esperienza", "| Periodo | Datore di lavoro | Ruolo |", "Esempio Impianti", "Tecnico",
         "Porto Sistemi SRL", "Pianificatore", "2015 – 2017"),
    ])
    func threeLineHeadingBeforeADatedEntry(_ heading: String, _ header: String, _ employer: String, _ role: String,
                                           _ nextEmployer: String, _ nextRole: String, _ period: String) throws {
        let result = try importText("""
        \(heading)
        \(header)
        |---|---|---|
        | 2020 – 2022 | \(employer) | \(role) |
        \(nextEmployer)
        \(nextRole)
        \(period)
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == [role, nextRole])
        #expect(jobs.map { $0.employer?.value } == [employer, nextEmployer])
        #expect(jobs.map { $0.details.map(\.value) } == [[], []])
        noLoss(result)
    }

    @Test("An undated line under a table row stays its detail when a blank line parts it from the dated entry")
    func detailBeforeAGap() throws {
        let result = try importText("""
        Experience
        | Period | Employer | Role |
        |---|---|---|
        | 2020 – 2022 | Northgate Academy | Teaching Assistant |
        Covered two classes

        Harbor Systems Ltd
        Planner
        2015 – 2017
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.employer?.value } == ["Northgate Academy", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.details.map(\.value) } == [["Covered two classes"], []])
        noLoss(result)
    }

    private func teacherThen(_ tail: String) throws -> [ImportedExperience] {
        try importText("""
        Experience
        | Role | Employer | Period |
        |---|---|---|
        | Teacher | City School | 2018 – 2020 |
        \(tail)
        """).cv.experience
    }

    private func years(_ start: Int, _ end: Int) -> ImportedPeriod {
        ImportedPeriod(start: YearMonth(year: start, month: nil), end: .date(YearMonth(year: end, month: nil)))
    }

    @Test("A two-line heading right above a date alone goes with the dated entry, not the table row")
    func headingOfTwoLinesBeforeADate() throws {
        let jobs = try teacherThen("Harbor Systems GmbH\nPlanner\n2015 – 2017")
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems GmbH"])
        #expect(jobs.map { $0.role?.value } == ["Teacher", "Planner"])
        #expect(jobs.map { $0.period?.value } == [years(2018, 2020), years(2015, 2017)])
        #expect(jobs.map { $0.details.map(\.value) } == [[], []])
    }

    @Test("Only the lines just before the date are its heading; the earlier ones stay the table row's details")
    func detailsThenHeading() throws {
        let jobs = try teacherThen("Supported pupils\nCovered two classes\nHarbor Systems Ltd\nPlanner, 2015 – 2017")
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.role?.value } == ["Teacher", "Planner"])
        #expect(jobs.map { $0.period?.value } == [years(2018, 2020), years(2015, 2017)])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported pupils", "Covered two classes"], []])
    }

    @Test("A blank line parts the table row's detail from the heading of the dated entry")
    func detailThenGapThenHeading() throws {
        let jobs = try teacherThen("Supported pupils\n\nHarbor Systems Ltd\nPlanner, 2015 – 2017")
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.role?.value } == ["Teacher", "Planner"])
        #expect(jobs.map { $0.period?.value } == [years(2018, 2020), years(2015, 2017)])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported pupils"], []])
    }

    @Test("A period cell that reads as a software range is the row's period: the column names it, and the name stays visible")
    func softwareRangeInThePeriodColumn() throws {
        let result = try importText("""
        Berufserfahrung
        | Zeitraum | Unternehmen | Rolle |
        |---|---|---|
        | Unity 9.10 – 9.12 | Muster Technik | Monteur |
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.period?.value.start } == [YearMonth(year: 2010, month: 9)])
        #expect(jobs.map { $0.period?.value.end } == [.date(YearMonth(year: 2012, month: 9))])
        #expect(jobs.map { $0.role?.value } == ["Monteur"])
        #expect(jobs.map { $0.employer?.value } == ["Muster Technik"])
        #expect(jobs.flatMap(\.details).isEmpty)
        #expect(result.unplaced.map(\.text) == ["Unity"])
        noLoss(result)
    }

    // MARK: The next job's heading, read from the whole entry

    @Test("A detail under a table row stays the row's when the next job's role is written under its dates", arguments: [
        ("Experience", "| Period | Employer | Role |", "| 2020 – 2022 | Northgate Academy | Teaching Assistant |",
         "Teaching Assistant", "Northgate Academy", "Supported pupils", "Harbor Systems Ltd", "Planner"),
        ("Experience", "| Role | Employer | Period |", "| Teaching Assistant | Northgate Academy | 2020 – 2022 |",
         "Teaching Assistant", "Northgate Academy", "Supported pupils", "Harbor Systems Ltd", "Planner"),
        ("Berufserfahrung", "| Zeitraum | Unternehmen | Rolle |", "| 2020 – 2022 | Beispiel Werke | Mechatroniker |",
         "Mechatroniker", "Beispiel Werke", "Betreuung der Maschinen", "Hafen Systeme GmbH", "Planer"),
        ("Berufserfahrung", "| Rolle | Unternehmen | Zeitraum |", "| Mechatroniker | Beispiel Werke | 2020 – 2022 |",
         "Mechatroniker", "Beispiel Werke", "Betreuung der Maschinen", "Hafen Systeme GmbH", "Planer"),
        ("Esperienza", "| Periodo | Datore di lavoro | Ruolo |", "| 2020 – 2022 | Esempio Impianti | Tecnico |",
         "Tecnico", "Esempio Impianti", "Seguito la manutenzione", "Porto Sistemi SRL", "Pianificatore"),
        ("Esperienza", "| Ruolo | Datore di lavoro | Periodo |", "| Tecnico | Esempio Impianti | 2020 – 2022 |",
         "Tecnico", "Esempio Impianti", "Seguito la manutenzione", "Porto Sistemi SRL", "Pianificatore"),
    ])
    func roleUnderTheNextJobsDates(_ heading: String, _ header: String, _ row: String, _ role: String,
                                   _ employer: String, _ detail: String, _ nextEmployer: String,
                                   _ nextRole: String) throws {
        let result = try importText("""
        \(heading)
        \(header)
        |---|---|---|
        \(row)
        \(detail)
        \(nextEmployer)
        2015 – 2017
        \(nextRole)
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == [role, nextRole])
        #expect(jobs.map { $0.employer?.value } == [employer, nextEmployer])
        #expect(jobs.map { $0.period?.value } == [years(2020, 2022), years(2015, 2017)])
        #expect(jobs.map { $0.location?.value } == [nil, nil])
        #expect(jobs.map { $0.details.map(\.value) } == [[detail], []])
        #expect(result.unplaced.isEmpty)
        noLoss(result)
    }

    @Test("A detail under a table row stays the row's when the next job's own lines name its role and its employer",
          arguments: [
              "Planner\n2015 – 2017\nHarbor Systems Ltd",
              "2015 – 2017\nHarbor Systems Ltd\nPlanner",
              "2015 – 2017\nPlanner\nHarbor Systems Ltd",
              "Planner, 2015 – 2017\nHarbor Systems Ltd",
              "2015 – 2017 Planner\nHarbor Systems Ltd",
          ])
    func nextJobWholeWithoutTheDetail(_ nextJob: String) throws {
        let jobs = try teacherThen("Supported pupils\n" + nextJob)
        #expect(jobs.map { $0.role?.value } == ["Teacher", "Planner"])
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.period?.value } == [years(2018, 2020), years(2015, 2017)])
        #expect(jobs.map { $0.location?.value } == [nil, nil])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported pupils"], []])
    }

    @Test("A detail under a study's row stays the row's when the next study's degree is written under its dates")
    func degreeUnderTheNextStudysDates() throws {
        let result = try importText("""
        Education
        | Period | School | Degree |
        |---|---|---|
        | 2012 – 2015 | City University | BSc Physics |
        Thesis on optics
        Riverside College
        2010 – 2012
        A-Levels
        """)
        let studies = result.cv.education
        #expect(studies.map { $0.degree?.value } == ["BSc Physics", "A-Levels"])
        #expect(studies.map { $0.school?.value } == ["City University", "Riverside College"])
        #expect(studies.map { $0.location?.value } == [nil, nil])
        #expect(studies.map { $0.details.map(\.value) } == [["Thesis on optics"], []])
        noLoss(result)
    }

    @Test("A detail under a table row stays the row's before a run of jobs whose roles are written under their dates")
    func runOfJobsWithTheRoleBelow() throws {
        let jobs = try teacherThen("""
        Supported pupils
        Harbor Systems Ltd
        2015 – 2017
        Planner
        Acme Builders Ltd
        2012 – 2015
        Cook
        """)
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd", "Acme Builders Ltd"])
        #expect(jobs.map { $0.period?.value } == [years(2018, 2020), years(2015, 2017), years(2012, 2015)])
        #expect(jobs.first?.details.map(\.value) == ["Supported pupils"])
    }

    @Test("Lines that may head the next job stay with it when the lines under its dates name none of its parts",
          arguments: [
              ("Harbor Systems Ltd\nPlanner\n2015 – 2017\nDrew up plans", "Planner"),
              ("Harbor Systems Ltd\nPlanner\n2015 – 2017\nSite Safety", "Planner"),
              ("Harbor Systems Ltd\nPlanner\n2015 – 2017\n- Drew up plans", "Planner"),
              ("Harbor Systems Ltd\nPlanner, 2015 – 2017\nDrew up plans", "Planner"),
              ("Harbor Systems Ltd\n2015 – 2017 Planner\nLondon", "Planner"),
          ])
    func headingKeptWhenTheLinesBelowNameNoPart(_ nextJob: String, _ nextRole: String) throws {
        let jobs = try teacherThen(nextJob)
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.role?.value } == ["Teacher", nextRole])
        #expect(jobs.first?.details.isEmpty == true)
    }

    @Test("A line under a table row that may name a part of a heading stays with the next job, as it always was",
          arguments: [
              ("Customer Care", "Customer Care", CheckReason?.some(.roleOrEmployerByOrder)),
              ("London", "Planner", .roleOrEmployerByOrder),
              ("Supported the head teacher", "Supported the head teacher", nil),
          ])
    func headingLikeLineStaysWithTheNextJob(_ line: String, _ nextRole: String, _ check: CheckReason?) throws {
        let result = try importText("""
        Experience
        | Role | Employer | Period |
        |---|---|---|
        | Teacher | City School | 2018 – 2020 |
        \(line)
        Harbor Systems Ltd
        2015 – 2017
        Planner
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.role?.value } == ["Teacher", nextRole])
        #expect(jobs.first?.details.isEmpty == true)
        #expect(jobs.last?.check == check)
        noLoss(result)
    }

    @Test("A detail under a table row goes with the next job, flagged, when nothing under its dates names its role")
    func detailKeptWhenTheNextJobHasNoRoleBelow() throws {
        let result = try importText("""
        Experience
        | Role | Employer | Period |
        |---|---|---|
        | Teacher | City School | 2018 – 2020 |
        Supported pupils
        Harbor Systems Ltd
        2015 – 2017
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.role?.value } == ["Teacher", "Supported pupils"])
        #expect(jobs.last?.check == .roleOrEmployerByOrder)
        noLoss(result)
    }

    @Test("A detail under a table row stays the row's when the next job's dates also hold its place", arguments: [
        "2015 – 2017 London", "2015 – 2017, London",
    ])
    func detailKeptWhenTheDatesHoldThePlace(_ dates: String) throws {
        let jobs = try teacherThen("Supported pupils\nHarbor Systems Ltd\n" + dates)
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.map { $0.role?.value } == ["Teacher", nil])
        #expect(jobs.map { $0.location?.value } == [nil, "London"])
        #expect(jobs.map { $0.details.map(\.value) } == [["Supported pupils"], []])
    }

    @Test("A role no list knows, written over its employer and its dates, stays the next job's whatever follows them",
          arguments: [
              "", "organicé los turnos semanales", "organicé los turnos semanales\nSeguridad Laboral",
              "- Seguridad Laboral", "Madrid", "Grupo Norte SL\nCocinero\n2012 – 2015",
              "Cocinero, 2012 – 2015\nGrupo Norte SL", "\nSeguridad Laboral",
          ])
    func unlistedRoleStaysWithTheNextJob(_ tail: String) throws {
        let result = try importText("""
        Experiencia
        | Puesto | Empleador | Fechas |
        |---|---|---|
        | Cocinera | Restaurante Sol | 2018 – 2020 |
        Encargada de turno
        Hotel Mar Azul
        2015 – 2017
        \(tail)
        """)
        let jobs = result.cv.experience
        #expect(jobs.prefix(2).map { $0.role?.value } == ["Cocinera", "Encargada de turno"])
        #expect(jobs.prefix(2).map { $0.employer?.value } == ["Restaurante Sol", "Hotel Mar Azul"])
        #expect(jobs.first?.details.isEmpty == true)
        #expect(jobs.dropFirst().first?.check == .roleOrEmployerByOrder)
        noLoss(result)
    }

    @Test("A line under a row the header does not explain is read by its dates, not as that row's place")
    func lineUnderAnUnexplainedRow() throws {
        let result = try importText("""
        Experience
        | Alpha | Beta | Gamma |
        |---|---|---|
        | Teacher | City School | 2018 – 2020 |
        Supported pupils
        Harbor Systems Ltd
        2015 – 2017
        Planner
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.employer?.value } == ["City School", "Harbor Systems Ltd"])
        #expect(jobs.first?.location == nil)
        #expect(jobs.map { $0.check != nil } == [true, true])
        noLoss(result)
    }

    @Test("A job that the lines above its dates leave unsure stays flagged when a detail goes back to the table row")
    func checksOfTheEarlierReadingKept() throws {
        let jobs = try teacherThen("""
        Supported pupils
        Planner
        2015 – 2017
        Harbor Systems Ltd
        Cook
        2012 – 2015
        Acme Builders Ltd
        """)
        #expect(jobs.map { $0.period?.value } == [years(2018, 2020), years(2015, 2017), years(2012, 2015)])
        #expect(jobs.first?.details.map(\.value) == ["Supported pupils"])
        #expect(jobs.map(\.check) == [nil, .entryBoundsUnsure, .entryBoundsUnsure])
    }

    @Test("A section whose detail goes back to its row is read both ways, and both readings count against the budget")
    func bothReadingsAreCounted() throws {
        func steps(_ line: String) throws -> Int {
            let result = try importText("""
            Experience
            | Role | Employer | Period |
            |---|---|---|
            | Teacher | City School | 2018 – 2020 |
            \(line)
            Harbor Systems Ltd
            2015 – 2017
            Planner
            """)
            let leftOut = result.leftOut.filter { $0.span == nil }
            return try CVReader.readSections(result.document, leftOut: leftOut, work: .standard).findings.work.steps
        }
        // "Customer Care" stays the next job's, as it always was: its section is read once
        #expect(try steps("Supported pupils") > steps("Customer Care"))
    }

    // MARK: Header words in each language

    @Test("The header words of each language", arguments: [
        ("Esperienza", "| Periodo | Datore di lavoro | Ruolo |", "Tecnico", "Esempio Impianti"),
        ("Experiencia", "| Fechas | Empleador | Puesto |", "Técnico", "Ejemplo Industrias"),
        ("Expérience", "| Dates | Employeur | Poste |", "Technicien", "Exemple Industrie"),
        ("Experiência", "| Datas | Empregador | Cargo |", "Técnico", "Exemplo Indústria"),
        ("Berufserfahrung", "| Zeitraum | Arbeitgeber | Rolle |", "Monteur", "Muster Technik"),
        ("Experience", "| Dates | Employer | Role |", "Technician", "Sample Works"),
    ])
    func languages(_ heading: String, _ header: String, _ role: String, _ employer: String) throws {
        let result = try importText("""
        \(heading)
        \(header)
        |---|---|---|
        | 2020 – 2022 | \(employer) | \(role) |
        """)
        let jobs = result.cv.experience
        #expect(jobs.map { $0.role?.value } == [role])
        #expect(jobs.map { $0.employer?.value } == [employer])
        #expect(jobs.map { $0.period?.value.start.year } == [2020])
        #expect(jobs.allSatisfy { $0.check == nil })
        noLoss(result)
    }

    @Test("Jobs in a table whose columns have unknown names are read by their order, to check")
    func unknownColumnsOfJobs() throws {
        let result = try importText("""
        Work Experience
        | Zorb | Blick | Frum |
        |---|---|---|
        | 2015 – 2018 | Technician | Harbor Systems |
        | 2012 – 2015 | Welder | Northgate Works |
        """)
        #expect(result.cv.experience.map { $0.role?.value } == ["Technician", "Welder"])
        #expect(result.cv.experience.map(\.check) == [.roleOrEmployerByOrder, .roleOrEmployerByOrder])
        noLoss(result)
    }

    @Test("Studies in a table whose columns have unknown names are read by their order, to check")
    func unknownColumnsOfStudies() throws {
        let result = try importText("""
        Education
        | Zorb | Blick | Frum |
        |---|---|---|
        | 2015 – 2018 | Diploma in Mechanics | Riverside College |
        | 2012 – 2015 | Certificate in Welding | Northgate Academy |
        """)
        #expect(result.cv.education.map { $0.degree?.value } == ["Diploma in Mechanics", "Certificate in Welding"])
        #expect(result.cv.education.map { $0.school?.value } == ["Riverside College", "Northgate Academy"])
        #expect(result.cv.education.map(\.check) == [.roleOrEmployerByOrder, .roleOrEmployerByOrder])
        noLoss(result)
    }
}
