import Testing
@testable import PrestoCVImporting

/// Text copied from a one-column PDF keeps the PDF's line breaks (#788). A wrapped line that starts with a capital goes
/// on with the line above only when that line ends with a word that cannot end an item ("and", "für", "e", "y", "et",
/// "com", ...). Where nothing tells, the split stays and the values a wrap may have cut are to be checked. A list with
/// one item on each line, a line without a marker among marked items, and a PDF opened in the app, read as before.
/// Every value here is invented (the corpus README).
@Suite("Lines wrapped by a PDF in pasted text")
struct WrappedPasteTests {

    private func imported(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    private func blocks(_ lines: [String], format: SourceFormat) -> [String] {
        let (document, _) = DocumentBuilder.build(lines: lines.map { RawLine(text: $0) }, format: format)
        return document.blocks.map { document.text(of: $0.span) }
    }

    // MARK: Joined

    @Test("The issue's example: the skill wrapped after 'and' is one; the two lines of the course are to be checked")
    func issueExample() throws {
        let found = try imported("""
        Skills
        * Experience with multimeters and
        Diagnostic Equipment
        * Brake repair

        Certifications
        Advanced Wound Care for Community
        Nurses
        """)
        #expect(found.cv.skills.map(\.value) == ["Experience with multimeters and Diagnostic Equipment", "Brake repair"])
        #expect(found.cv.certifications.map(\.name.value) == ["Advanced Wound Care for Community", "Nurses"])
        #expect(found.cv.certifications.map(\.check) == [.descriptionOrEntryUnsure, .descriptionOrEntryUnsure],
                "nothing tells one course from two: each is in the review list")
        #expect(found.reviewList.map(\.field) == [.certification(0), .certification(1)])
    }

    @Test(
        "A skill wrapped after a joining word is one, in the six languages and three casings",
        arguments: [
            ("Skills", "Experience with multimeters and", "Diagnostic Equipment", "Brake repair"),
            ("Kenntnisse", "Wartung von Hydraulikanlagen für", "Baumaschinen", "Schweißen"),
            ("Competenze", "Impianti elettrici e", "Quadri di Comando", "Saldatura"),
            ("Habilidades", "Atención al cliente y", "Reclamaciones", "Cocina"),
            ("Compétences", "Accueil des clients et", "Réservations", "Cuisine"),
            ("Competências", "Atendimento ao cliente com", "Excelência", "Culinária"),
            ("SKILLS", "CUSTOMER SERVICE AND", "CONFLICT RESOLUTION", "BRAKE REPAIR"),
            ("Skills", "Customer Service With", "Conflict Resolution", "Brake Repair"),
            ("Skills", "Occupational Health &", "Safety", "First aid"),
            ("Skills", "Knowledge Of", "Hydraulic Systems", "Welding"),
        ]
    )
    func joiningWord(heading: String, first: String, second: String, next: String) throws {
        let found = try imported("\(heading)\n\(first)\n\(second)\n\(next)")
        #expect(found.cv.skills.map(\.value) == ["\(first) \(second)", next])
        #expect(found.unplaced.isEmpty)
    }

    @Test("A job line wrapped after a joining word inside the employer's name reads the employer and the place")
    func jobHeadAfterJoiningWord() throws {
        let found = try imported("""
        Experience
        Engineer, Northgate Power and
        Gas Ltd, Leeds, 2019 – 2023
        - Ran the plant.
        """)
        let job = try #require(found.cv.experience.first)
        #expect(job.role?.value == "Engineer")
        #expect(job.employer?.value == "Northgate Power and Gas Ltd")
        #expect(job.location?.value == "Leeds")
        #expect(job.details.map(\.value) == ["Ran the plant."])
    }

    @Test("An interest wrapped after a joining word is one")
    func interest() throws {
        let found = try imported("Interests\nHiking With\nFriends\nChess")
        #expect(found.cv.interests.map(\.value) == ["Hiking With Friends", "Chess"])
    }

    @Test("A marked item wrapped after a joining word is one, and the next marked item stays apart")
    func markedItem() throws {
        let found = try imported("Interests\n- Hill walking in the\nLake District\n- Chess")
        #expect(found.cv.interests.map(\.value) == ["Hill walking in the Lake District", "Chess"])
    }

    // MARK: Checked

    @Test("A job line wrapped inside the employer's name, in a text with the PDF's wraps, is in the review list")
    func jobHeadWrap() throws {
        let found = try imported("""
        Profile
        Registered nurse with ten years on acute medical wards and in
        community care, leading night shifts and training new staff.
        Experience
        Senior Staff Nurse, Acute Medical Unit, Northgate Community
        Hospital, Leeds
        2019 – 2023
        - Led the night shift of twelve nurses.
        """)
        let job = try #require(found.cv.experience.first)
        #expect(job.check == .locationByPosition, "the employer and the place may be cut by the wrap")
        #expect(found.reviewList.map(\.field) == [.experience(0)])
    }

    @Test("A school line wrapped inside the school's name, in a text with the PDF's wraps, is in the review list")
    func schoolHeadWrap() throws {
        let found = try imported("""
        Profile
        Registered nurse with ten years on acute medical wards and in
        community care, leading night shifts and training new staff.
        Education
        BSc Adult Nursing | Northgate College of Health and Social
        Care | Leeds | 2014 – 2017
        """)
        let study = try #require(found.cv.education.first)
        #expect(study.check == .locationByPosition, "the school and the place may be cut by the wrap")
        #expect(found.reviewList.map(\.field) == [.education(0)])
    }

    @Test("A job whose head lines lie on both sides of its period, all as long as the column, is in the review list")
    func jobHeadAroundThePeriod() throws {
        let found = try imported("""
        Berufserfahrung
        Kfz-Mechatroniker |
        Kfz-Reparaturwerkstatt Meyer
        OHG | Berlin, Deutschland
        02/2014 - 09/2019
        Durchführung von kompletten
        Motorreparaturen bzw.
        Austausch des Motors.
        Schulung neuer Mitarbeiter in
        Sicherheit und Dokumentation.

        Kenntnisse
        Erfahrung mit Multimetern und
        Analysegeräten
        """)
        let job = try #require(found.cv.experience.first)
        #expect(job.check == .locationByPosition, "the wraps run from the employer's line through the period to a head line")
    }

    // MARK: As before

    @Test("A role alone on its line, as long as the column, is not a cut head: the job gets no check")
    func roleAloneOnItsLine() throws {
        let found = try imported("""
        Profile
        Registered nurse with ten years on acute medical wards and in
        community care, leading night shifts and training new staff.
        Experience
        Senior Clinical Nurse Specialist in Tissue Viability Services
        Northgate Community Hospital, Leeds
        2019 – 2023
        - Led the night shift of twelve nurses.
        """)
        #expect(found.cv.experience.map(\.check) == [nil])
        #expect(found.reviewList.isEmpty)
    }

    @Test(
        "A line without a marker between marked items is an item or a label of its own, even where the text shows the PDF's width",
        arguments: [
            ("Skills\n- Welding\nAutoCAD\n- Excel", ["Welding", "AutoCAD", "Excel"]),
            ("Interessen\n- Schach\nFachlich\n- Wandern in den Alpen", ["Schach", "Fachlich", "Wandern in den Alpen"]),
            (
                """
                Profil
                Mechaniker mit dem Blick für die
                saubere Arbeit und ruhige Führung in
                der Werkstatt.

                Kenntnisse
                - Komplette Motorrevisionen
                Microsoft Excel
                - Diagnose und Reparatur
                """,
                ["Komplette Motorrevisionen", "Microsoft Excel", "Diagnose und Reparatur"]
            ),
        ]
    )
    func lineWithoutMarker(text: String, items: [String]) throws {
        let found = try imported(text)
        #expect(found.cv.skills.map(\.value) + found.cv.interests.map(\.value) == items,
                "a complete item, as long as the column or not, looks like a wrap: only a joining word tells")
    }

    @Test("Among marked items, a sentence, and any line after an item with a period, is no wrap")
    func linesBetweenMarkedItems() throws {
        let found = try imported("""
        Skills
        - Welding
        Certified by the Welding Institute.
        - AutoCAD
        Software:
        - SolidWorks

        Education
        * 2021 – Nursing course – Leeds College, Leeds
        Distinction
        * 2012 – Diploma – Leeds High School, Leeds
        """)
        #expect(found.cv.skills.first?.value == "Welding")
        #expect(found.cv.skills.contains { $0.value == "AutoCAD" }, "a label is no wrap of the item above")
        #expect(found.cv.education.map { $0.details.map(\.value) } == [["Distinction"], []])
    }

    @Test("The same job in a text with no wrapped line gets no check: nothing shows the PDF's column")
    func jobHeadWithoutWraps() throws {
        let found = try imported("""
        Experience
        Senior Staff Nurse, Acute Medical Unit, Northgate Community
        Hospital, Leeds
        2019 – 2023
        - Led the night shift of twelve nurses.
        """)
        #expect(found.cv.experience.map(\.check) == [nil])
        #expect(found.reviewList.isEmpty)
    }

    @Test("A list with one item on each line stays split, also where an item ends in a word that joins in another use")
    func oneItemPerLine() throws {
        let found = try imported("""
        Skills
        Tool and die
        Vitamin E
        arduino uno
        Bildung für alle
        Terrain analysis with DEM
        Photoshop

        Interests
        - Tool and die
        - Arduino Uno
        - Vitamin E
        - Photoshop
        """)
        #expect(found.cv.skills.map(\.value) == [
            "Tool and die", "Vitamin E", "arduino uno", "Bildung für alle", "Terrain analysis with DEM", "Photoshop",
        ])
        #expect(found.cv.interests.map(\.value) == ["Tool and die", "Arduino Uno", "Vitamin E", "Photoshop"])
        #expect(found.reviewList.isEmpty)
    }

    @Test("A name that ends in a word that joins in lower case stays apart from the title under it")
    func nameAboveTheTitle() throws {
        let found = try imported("Priya Das\nData Analyst\npriya.das@example.com\n\nSkills\nSQL")
        #expect(found.cv.person.name?.value == "Priya Das")
        #expect(found.cv.person.title?.value == "Data Analyst")
    }

    @Test("Capitals are no evidence: a code in capitals and a marked line after a job's head read as before")
    func codesAndJobLines() throws {
        let found = try imported("""
        Experience
        RESEARCH ASSISTANT, EXAMPLE LAB, MIT
        CAMBRIDGE, MA
        2019 – 2023
        - Ran the trials
        Mechanic, Example Garage, Leeds
        2015 – 2019
        - Serviced cars
        Senior Mechanic
        - Led the workshop
        """)
        #expect(found.cv.experience.map { $0.role?.value } == ["RESEARCH ASSISTANT", "Mechanic"])
        #expect(found.cv.experience.first?.location?.value == "CAMBRIDGE, MA", "MIT does not join the place under it")
        #expect(found.cv.experience.last?.details.first?.value == "Serviced cars",
                "a line between marked lines after a job's head is not a wrap")
    }

    @Test(
        "In a text with the PDF's wraps, a line short of the column or longer, cut at a separator, before a heading, or a head before a detail is not marked",
        arguments: [
            "Certifications\nBasic Life Support\nManual Handling\nInfection Control",
            "Certifications\nCertificate in Advanced Wound Care and Tissue Viability for Community Nurses\nManual Handling",
            "Certifications\nCertificate in Advanced Wound Care for Community Nursing Staff\n– Example College\nManual Handling",
            "Certifications\nCertificate in Advanced Wound Care, Tissue Viability Unit,\nExample College\nManual Handling",
            "Certifications\nCertificate in Advanced Wound Care for Community Nursing Staff\nLanguages\nEnglish",
            """
            Experience
            2019 – 2023
            Senior Staff Nurse, Acute Medical Unit, Northgate Hospital, Leeds
            Led the night shift of twelve nurses on the acute medical ward
            """,
        ]
    )
    func notMarked(body: String) throws {
        let found = try imported("""
        Profile
        Registered nurse with ten years on acute medical wards and in
        community care, leading night shifts and training new staff.

        """ + body)
        #expect(found.reviewList.isEmpty)
    }

    @Test("A heading after a line that ends with a joining word stays a heading")
    func headingAfterJoiningWord() throws {
        let found = try imported("Interests\nHiking with friends and\nLanguages\nEnglish")
        #expect(found.cv.interests.map(\.value) == ["Hiking with friends and"])
        #expect(found.cv.languages.map(\.name.value) == ["English"])
    }

    @Test("A line in lower case after a joining word goes on only by the rules for lower case: a short line stays a line")
    func lowerCaseAfterJoiningWord() {
        let lines = ["Experiencia", "Implementé estrategias de", "aprendizaje centradas en el", "estudiante."]
        #expect(blocks(lines, format: .pastedText) == lines,
                "the entries' reader reads a description of short lines line by line, as before")
    }

    @Test("A sentence's end after a line that is no list item stays a line of its own")
    func sentenceEndAfterJoiningWord() {
        let lines = ["Berufserfahrung", "Koordination der Lagerhaltung und", "Bestellung von Teilen."]
        #expect(blocks(lines, format: .pastedText) == lines,
                "a description without markers keeps its lines, which the entries' reader reads one by one")
    }

    @Test("A line that opens with a date is a line of its own, after a joining word too")
    func dateLine() {
        let lines = ["Experience", "Support work with children and", "2019 – 2021 Example Charity, Leeds"]
        #expect(blocks(lines, format: .pastedText) == lines)
    }

    @Test("A PDF opened in the app joins its lines by their geometry only, not by a joining word")
    func openedPDF() {
        let lines = ["Skills", "Experience with multimeters and", "Diagnostic Equipment", "Brake repair"]
        #expect(blocks(lines, format: .pdf) == lines)
        #expect(blocks(lines, format: .pastedText) == [
            "Skills", "Experience with multimeters and Diagnostic Equipment", "Brake repair",
        ])
    }
}
