import Foundation
import Testing
@testable import PrestoCVImporting

/// A list of one short item per line right before the jobs or the summary (#777). After a head that holds the person's
/// name, a line in the shape of a name under a heading of skills, languages or certifications ("Project Management",
/// "Data Analysis") is an item of the list like the others, not the start of a second head. The rule it was taken by
/// stays where it belongs: LinkedIn's text gives its sidebar before the person's name, which still opens the profile's
/// head, and the head of a second person that brings its contacts or details opens a head as before. Every value is
/// invented.
@Suite("A list of short lines right before the jobs or the summary")
struct ListBeforeTheProfileTests {

    /// A list section in one language, with that language's headings of the jobs and of the summary, a job and a
    /// summary's sentence.
    struct Listing: Sendable, CustomTestStringConvertible {
        let heading: String
        let items: [String]
        let jobs: String
        let job: String
        let summary: String
        let sentence: String
        var testDescription: String { heading }

        func cased(capitals: Bool) -> Listing {
            guard capitals else { return self }
            return Listing(heading: heading.uppercased(), items: items.map { $0.uppercased() }, jobs: jobs.uppercased(),
                           job: job, summary: summary.uppercased(), sentence: sentence)
        }

        func with(heading: String, items: [String]) -> Listing {
            Listing(heading: heading, items: items, jobs: jobs, job: job, summary: summary, sentence: sentence)
        }
    }

    static let skills = [
        Listing(heading: "Skills",
                items: ["Project Management", "Data Analysis", "Team Leadership", "Budget Planning",
                        "Quality Control", "Customer Service", "Risk Assessment", "Staff Training"],
                jobs: "Experience", job: "Nurse, Northgate Hospital", summary: "Summary",
                sentence: "Nurse with ten years on busy wards."),
        Listing(heading: "Kenntnisse",
                items: ["Interne Kommunikation", "Strategische Planung", "Moderation von Workshops",
                        "Agile Methoden", "Projektleitung", "Digitale Dokumentation", "Datenanalyse",
                        "Qualitätssicherung"],
                jobs: "Berufserfahrung", job: "Pflegefachkraft, Klinikum Nord", summary: "Profil",
                sentence: "Pflegefachkraft mit zehn Jahren Erfahrung auf der Station."),
        Listing(heading: "Competenze",
                items: ["Controllo Qualità", "Servizio Clienti", "Gestione progetti", "Analisi dei dati",
                        "Problem Solving", "Lavoro di squadra", "Pianificazione Budget",
                        "Formazione del personale"],
                jobs: "Esperienza", job: "Infermiera, Ospedale Nord", summary: "Profilo",
                sentence: "Infermiera con dieci anni di esperienza in reparto."),
        Listing(heading: "Compétences",
                items: ["Service Client", "Contrôle Qualité", "Gestion de projet", "Analyse des données",
                        "Gestion Budgétaire", "Animation d'équipe", "Relation Client",
                        "Formation du personnel"],
                jobs: "Expérience", job: "Infirmière, Hôpital Nord", summary: "Profil",
                sentence: "Infirmière avec dix ans d'expérience en service de soins."),
        Listing(heading: "Habilidades", items: ["Control de Calidad", "Microsoft Office", "Gestión de proyectos",
                                                "Análisis de datos", "Liderazgo de equipos", "Atención al cliente",
                                                "Trabajo en Equipo", "Formación del personal"],
                jobs: "Experiencia", job: "Enfermera, Hospital Norte", summary: "Perfil",
                sentence: "Enfermera con diez años de experiencia en planta."),
        Listing(heading: "Competências", items: ["Controlo de Qualidade", "Gestão de Equipas", "Gestão de projetos",
                                                 "Análise de dados", "Microsoft Office", "Atendimento ao cliente",
                                                 "Trabalho em Equipa", "Formação de pessoal"],
                jobs: "Experiência", job: "Enfermeira, Hospital Norte", summary: "Resumo",
                sentence: "Enfermeira com dez anos de experiência em enfermaria."),
    ]

    /// Languages and certifications in the shape of a name, in the six languages, after the skills' headings.
    static let otherLists: [Listing] = zip(skills, [
        ("Languages", ["Mandarin Chinese", "Brazilian Portuguese", "British Sign Language"]),
        ("Sprachen", ["Brasilianisches Portugiesisch", "Deutsche Gebärdensprache", "Mandarin Chinesisch"]),
        ("Lingue", ["Lingua dei Segni Italiana", "Portoghese Brasiliano", "Cinese Mandarino"]),
        ("Langues", ["Langue des Signes Française", "Portugais Brésilien", "Chinois Mandarin"]),
        ("Idiomas", ["Lengua de Signos Española", "Portugués Brasileño", "Chino Mandarín"]),
        ("Idiomas", ["Língua Gestual Portuguesa", "Espanhol Latino", "Chinês Mandarim"]),
    ]).map { $0.with(heading: $1.0, items: $1.1) } + zip(skills, [
        ("Certifications", ["Advanced Life Support", "Wound Care Specialist", "Certified Scrum Master"]),
        ("Zertifikate", ["Erweiterte Lebensrettung", "Hygienebeauftragte Pflegekraft", "Praxisanleitung Pflege"]),
        ("Certificazioni", ["Supporto Vitale Avanzato", "Primo Soccorso", "Controllo Infezioni"]),
        ("Certifications", ["Réanimation Avancée", "Gestes et Soins d'Urgence", "Hygiène Hospitalière"]),
        ("Certificaciones", ["Soporte Vital Avanzado", "Primeros Auxilios", "Control de Infecciones"]),
        ("Certificações", ["Suporte Avançado de Vida", "Primeiros Socorros", "Controlo de Infeções"]),
    ]).map { $0.with(heading: $1.0, items: $1.1) }

    /// The heading the list comes right before: the jobs, or a summary and then the jobs.
    enum Next: String, CaseIterable, Sendable { case jobs, summary }

    private static let head = "Anna Weber\nanna.weber@example.com\n"

    /// A CV with the person's head, the list and, after it, the jobs or a summary; with a bullet before each item when
    /// `bulleted`, a year on the line under each item when `dated`, or the list after the jobs when `afterTheJobs`.
    private static func text(
        _ list: Listing, count: Int, next: Next, dated: Bool, bulleted: Bool = false, afterTheJobs: Bool = false
    ) -> String {
        let items = list.items.prefix(count).enumerated().map { index, item in
            (bulleted ? "• " : "") + (dated ? "\(item)\n\(2012 + index)" : item)
        }
        let listing = ([list.heading] + items).joined(separator: "\n") + "\n"
        let jobs = "\(list.jobs)\n\(list.job)\n2019 – 2021\n"
        if afterTheJobs { return head + jobs + listing }
        return head + listing + (next == .summary ? "\(list.summary)\n\(list.sentence)\n" : "") + jobs
    }

    private func imported(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    // MARK: Pasted text

    @Test("A skill per line right before the jobs or the summary is a skill, not the start of a second head",
          arguments: skills, [false, true])
    func skillsBeforeTheProfile(list: Listing, capitals: Bool) throws {
        let list = list.cased(capitals: capitals)
        for count in 2...8 {
            for next in Next.allCases {
                for (dated, bulleted) in [(false, false), (true, false), (false, true), (true, true)] {
                    let result = try imported(
                        Self.text(list, count: count, next: next, dated: dated, bulleted: bulleted)
                    )
                    let shape = "\(count) skills before the \(next)\(dated ? ", a year under each" : "")"
                        + (bulleted ? ", bulleted" : "")
                    #expect(result.cv.skills.map(\.value) == Array(list.items.prefix(count)), "\(shape)")
                    #expect(
                        result.unplaced.map(\.text) == (dated ? (0..<count).map { "\(2012 + $0)" } : []), "\(shape)"
                    )
                    #expect(result.cv.person.name?.value == "Anna Weber", "\(shape)")
                    #expect(result.cv.person.name?.check == nil, "\(shape)")
                    #expect(result.cv.experience.count == 1, "\(shape)")
                    #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
                }
            }
        }
    }

    @Test("Languages or certifications right before the jobs or the summary read as the same list after the jobs",
          arguments: otherLists, [false, true])
    func otherListsBeforeTheProfile(list: Listing, capitals: Bool) throws {
        let list = list.cased(capitals: capitals)
        for next in Next.allCases {
            let before = try imported(Self.text(list, count: 3, next: next, dated: false))
            let after = try imported(Self.text(list, count: 3, next: next, dated: false, afterTheJobs: true))
            let shape = "\(list.items[0]) before the \(next)"
            #expect(before.cv.languages.map(\.name.value) == after.cv.languages.map(\.name.value), "\(shape)")
            #expect(
                before.cv.languages.map { $0.level?.value } == after.cv.languages.map { $0.level?.value }, "\(shape)"
            )
            #expect(before.cv.certifications.map(\.name.value) == after.cv.certifications.map(\.name.value), "\(shape)")
            #expect(!before.cv.languages.isEmpty || !before.cv.certifications.isEmpty, "\(shape)")
            #expect(before.unplaced.map(\.text) == after.unplaced.map(\.text), "\(shape)")
            #expect(before.cv.person.name?.check == nil, "\(shape)")
            #expect(Coverage.lost(before).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(before)))")
        }
    }

    @Test("The sections of a skills list right before the jobs: the head, the skills, the jobs")
    func sectionsOfTheList() {
        let text = Self.text(Self.skills[0], count: 3, next: .jobs, dated: false)
        let (document, _) = DocumentBuilder.build(
            lines: PlainTextReader.lines(of: text).map { RawLine(text: $0) }, format: .pastedText
        )
        let sections = SectionSegmenter.sections(of: document)
        #expect(sections.map(\.kind) == [.header, .skills, .experience])
        #expect(sections.count == 3
            && sections[1].blocks.map { document.text(of: $0.span) } == Array(Self.skills[0].items.prefix(3)))
    }

    @Test("After a head that gives the name in any form, the skills right before the jobs are skills", arguments: [
        "ANNA WEBER\nanna.weber@example.com\n", "Anna Weber\nSenior Nurse\n",
        "Name: Anna Weber\nE-Mail: anna.weber@example.com\n",
        "Personal details\nName: Anna Weber\nPhone: +44 20 7946 0000\n",
    ])
    func headInAnyForm(head: String) throws {
        let skills = ["Project Management", "Data Analysis", "Team Leadership"]
        let result = try imported(
            head + "Skills\n" + skills.joined(separator: "\n")
                + "\nExperience\nNurse, Northgate Hospital\n2019 – 2021\n"
        )
        #expect(result.cv.skills.map(\.value) == skills, "\(head)")
        #expect(result.cv.person.name?.value.uppercased() == "ANNA WEBER", "\(head)")
        #expect(result.unplaced.isEmpty, "\(head)")
        #expect(Coverage.lost(result).isEmpty, "\(head): \(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: Guards: the rule for LinkedIn's sidebar, a second person, a list after the jobs

    @Test("A skill per line after the jobs is a skill", arguments: skills, [false, true])
    func skillsAfterTheJobs(list: Listing, capitals: Bool) throws {
        let list = list.cased(capitals: capitals)
        for count in [2, 5, 8] {
            let result = try imported(Self.text(list, count: count, next: .jobs, dated: false, afterTheJobs: true))
            #expect(result.cv.skills.map(\.value) == Array(list.items.prefix(count)), "\(count) skills")
            #expect(result.unplaced.isEmpty, "\(count) skills")
        }
    }

    /// LinkedIn's text in one language: the sidebar's headings, the profile's title and place, its summary's heading.
    struct LinkedIn: Sendable, CustomTestStringConvertible {
        let contact: String
        let skills: String
        let languages: String
        let summary: String
        let experience: String
        let title: String
        let place: String
        var testDescription: String { contact }
    }

    static let linkedIn = [
        LinkedIn(contact: "Contact", skills: "Top Skills", languages: "Languages", summary: "Summary",
                 experience: "Experience", title: "Nurse at Acme Clinic", place: "Greater London"),
        LinkedIn(contact: "Kontakt", skills: "Top-Kenntnisse", languages: "Sprachen", summary: "Zusammenfassung",
                 experience: "Berufserfahrung", title: "Pflegefachkraft bei Klinikum Nord",
                 place: "Berlin, Deutschland"),
        LinkedIn(contact: "Contatti", skills: "Competenze principali", languages: "Lingue", summary: "Riepilogo",
                 experience: "Esperienza", title: "Infermiera presso Ospedale Nord",
                 place: "Torino, Piemonte, Italia"),
        LinkedIn(contact: "Coordonnées", skills: "Principales compétences", languages: "Langues", summary: "Résumé",
                 experience: "Expérience", title: "Infirmière chez Hôpital Nord",
                 place: "Lyon, Auvergne-Rhône-Alpes, France"),
        LinkedIn(contact: "Contactar", skills: "Aptitudes principales", languages: "Idiomas", summary: "Extracto",
                 experience: "Experiencia", title: "Enfermera en Hospital Norte",
                 place: "Madrid, Comunidad de Madrid, España"),
        LinkedIn(contact: "Contactar", skills: "Principais competências", languages: "Idiomas", summary: "Resumo",
                 experience: "Experiência", title: "Enfermeira na Clínica Norte", place: "Coimbra, Portugal"),
    ]

    @Test("LinkedIn's text gives its sidebar first: the person's name after it still opens the profile's head",
          arguments: linkedIn, [false, true])
    func linkedInSidebarBeforeTheName(profile: LinkedIn, endsWithLanguages: Bool) throws {
        for name in ["Thomas Kiel", "Rebecca Cook", "Ana Silva"] {
            let list = endsWithLanguages
                ? "\(profile.skills)\nTriage\n\(profile.languages)\nEnglish (Native or Bilingual)\n"
                : "\(profile.languages)\nEnglish (Native or Bilingual)\n\(profile.skills)\nTriage\n"
            let result = try imported("""
            \(profile.contact)
            person@example.com
            www.linkedin.com/in/person-example (LinkedIn)
            \(list)\(name)
            \(profile.title)
            \(profile.place)
            \(profile.summary)
            Nurse with ten years in emergency care.
            \(profile.experience)
            Acme Clinic
            Nurse
            2019 - 2021
            """)
            let shape = "\(name), the sidebar ending with the \(endsWithLanguages ? "languages" : "skills")"
            #expect(result.cv.person.name?.value == name, "\(shape)")
            #expect(result.cv.person.title?.value == profile.title, "\(shape)")
            #expect(result.cv.person.location?.value == profile.place, "\(shape)")
            #expect(result.cv.skills.map(\.value) == ["Triage"], "\(shape)")
        }
    }

    @Test("A side column of contacts given by their labels, then a list, then the name: the name still opens the head")
    func labelledContactsBeforeTheName() throws {
        let result = try imported("""
        Contact
        Email: person@example.com
        Phone: +44 20 7946 0000
        Top Skills
        Triage
        Patient Safety
        Thomas Kiel
        Nurse at Acme Clinic
        Greater London
        Summary
        Nurse with ten years in emergency care.
        """)
        #expect(result.cv.person.name?.value == "Thomas Kiel")
        #expect(result.cv.person.title?.value == "Nurse at Acme Clinic")
        #expect(result.cv.person.location?.value == "Greater London")
    }

    @Test(
        "A second person's head after a list, with a contact or a detail, opens a head: none of its lines is an item",
        arguments: [
            "Thomas Kiel\nthomas.kiel@example.com\n", "Thomas Kiel\nSenior Nurse\nthomas.kiel@example.com\n",
            "Thomas Kiel\n+44 20 7946 0000\n", "Thomas Kiel\nwww.thomas-kiel.example.org\n",
            "Thomas Kiel\nEmail: thomas.kiel@example.com\n", "Thomas Kiel\nDate of birth: 1 May 1990\n",
            "Thomas Kiel\nSenior Nurse\nAddress: 1 High Street, London\n",
        ]
    )
    func secondPersonsHead(second: String) throws {
        for next in ["Summary\nNurse with ten years in emergency care.\nExperience\n", "Experience\n"] {
            let result = try imported(
                Self.head + "Skills\nSwift\nKotlin\n" + second + next + "Acme Clinic\nNurse\n2019 - 2021\n"
            )
            let shape = "\(second) \(next)"
            #expect(result.cv.skills.map(\.value) == ["Swift", "Kotlin"], "\(shape)")
            #expect(result.cv.person.name?.value == "Anna Weber", "\(shape)")
            #expect(result.cv.person.email?.value.value == "anna.weber@example.com", "\(shape)")
            #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
        }
    }

    // MARK: What a head made of the list's lines would take keeps a check

    /// The headings of the skills, the jobs and the summary in one language, and a title in it.
    struct Headings: Sendable, CustomTestStringConvertible {
        let skills: String
        let jobs: String
        let summary: String
        let title: String
        var testDescription: String { skills }
    }

    static let headings = [
        Headings(skills: "Skills", jobs: "Experience", summary: "Summary", title: "Senior Nurse"),
        Headings(skills: "Kenntnisse", jobs: "Berufserfahrung", summary: "Profil", title: "Pflegefachkraft"),
        Headings(skills: "Competenze", jobs: "Esperienza", summary: "Profilo", title: "Infermiere"),
        Headings(skills: "Compétences", jobs: "Expérience", summary: "Profil", title: "Infirmier"),
        Headings(skills: "Habilidades", jobs: "Experiencia", summary: "Perfil", title: "Enfermero"),
        Headings(skills: "Competências", jobs: "Experiência", summary: "Resumo", title: "Enfermeiro"),
    ]

    /// The head, the list's heading and lines, then the jobs or a summary and the jobs; all but the head in capitals
    /// when `capitals`.
    private static func text(
        head: String, list: [String], jobs: String, summary: String, next: Next, capitals: Bool
    ) -> String {
        let cased: (String) -> String = { capitals ? $0.uppercased() : $0 }
        let profile = next == .summary ? "\(cased(summary))\nNurse with ten years on busy wards.\n" : ""
        return head + list.map(cased).joined(separator: "\n") + "\n" + profile + cased(jobs)
            + "\nAcme Clinic\nNurse\n2019 - 2021\n"
    }

    @Test("A second head with no contact after a list stays its items; its name, read as a place, keeps a check",
          arguments: headings, [false, true])
    func secondHeadWithoutAContact(headings: Headings, capitals: Bool) throws {
        let items = ["Swift", "Kotlin", "Thomas Kiel", headings.title].map { capitals ? $0.uppercased() : $0 }
        for next in Next.allCases {
            let result = try imported(Self.text(
                head: Self.head, list: [headings.skills, "Swift", "Kotlin", "Thomas Kiel", headings.title],
                jobs: headings.jobs, summary: headings.summary, next: next, capitals: capitals
            ))
            let shape = "\(headings.skills) before the \(next)"
            #expect(result.cv.skills.map(\.value) == items, "\(shape)")
            // That head reads "Kiel" as a town: the skill keeps the place's check. Its title, which the head would
            // leave as text not imported, gains a value and no check
            #expect(result.cv.skills.map(\.check) == [nil, nil, .locationByPosition, nil], "\(shape)")
            #expect(result.cv.person.name?.value == "Anna Weber", "\(shape)")
            #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
        }
    }

    /// A list after a head, and the check each item keeps: the check of the field that a head made of the list's
    /// lines would take it for, none for an item that head would leave as text not imported.
    struct TakenItems: Sendable, CustomTestStringConvertible {
        let head: String
        let headings: Headings
        let items: [String]
        let checks: [CheckReason?]
        var testDescription: String { "\(items.joined(separator: ", ")) after \(head.split(separator: "\n"))" }
    }

    static let takenItems = [
        // A known town in an item, after a head with its contact: the item would be the place
        TakenItems(head: "Anna Weber\nanna.weber@example.com\n", headings: headings[0],
                   items: ["Financial Reporting", "UK GAAP", "Payroll"], checks: [nil, .locationByPosition, nil]),
        // After a name alone, the head would take the items for a second name and its title
        TakenItems(head: "Anna Weber\n", headings: headings[0], items: ["Financial Reporting", "UK GAAP", "Payroll"],
                   checks: [nil, .nameByPosition, .titleByPosition]),
        TakenItems(head: "Lena Hartmann\n", headings: headings[1],
                   items: ["Agiles Projektmanagement", "Interne Kommunikation", "Moderation von Workshops",
                           "Strategische Planung", "Datenanalyse"],
                   checks: [nil, nil, nil, .nameByPosition, .titleByPosition]),
    ]

    @Test("A skill a head of the list's lines would take for the name, title or place keeps that check, no other",
          arguments: takenItems, [false, true])
    func skillsTheHeadWouldTake(list: TakenItems, capitals: Bool) throws {
        for next in Next.allCases {
            let result = try imported(Self.text(
                head: list.head, list: [list.headings.skills] + list.items, jobs: list.headings.jobs,
                summary: list.headings.summary, next: next, capitals: capitals
            ))
            let shape = "\(list.items.count) skills before the \(next)"
            #expect(result.cv.skills.map(\.value) == list.items.map { capitals ? $0.uppercased() : $0 }, "\(shape)")
            #expect(result.cv.skills.map(\.check) == list.checks, "\(shape)")
            #expect(result.cv.person.name?.value == list.head.split(separator: "\n").first.map(String.init), "\(shape)")
        }
    }

    @Test("A certification or a language a head of the list's lines would take for the place keeps the check")
    func certificationAndLanguageTheHeadWouldTake() throws {
        let certifications = try imported(Self.head
            + "Certifications\nAdvanced Life Support\nRed Cross Berlin\nExperience\nAcme Clinic\nNurse\n2019 - 2021\n")
        #expect(certifications.cv.certifications.map(\.name.value) == ["Advanced Life Support", "Red Cross Berlin"])
        #expect(certifications.cv.certifications.map(\.check) == [nil, .locationByPosition])
        #expect(certifications.reviewList.contains(
            ReviewItem(field: .certification(1), reason: .locationByPosition, text: "Red Cross Berlin")
        ))
        let languages = try imported(Self.head
            + "Languages\nEnglish C2\nMexico Spanish\nExperience\nAcme Clinic\nNurse\n2019 - 2021\n")
        #expect(languages.cv.languages.map(\.name.value) == ["English", "Spanish"])
        #expect(languages.cv.languages.map(\.name.check) == [nil, .locationByPosition])
    }

    @Test("A sentence of a list that a head made of the list's lines would take for its summary keeps a check")
    func sentenceTheHeadWouldTakeForItsSummary() throws {
        let sentence = "A two-day course on agile teams, their roles and the ceremonies that run the sprints"
        let result = try imported(Self.head + "Certifications\nCertified Scrum Master\nThomas Kiel\n\(sentence)\n"
            + "Experience\nAcme Clinic\nNurse\n2019 - 2021\n")
        let holding = result.cv.certifications.filter { certification in
            [certification.name.value, certification.issuer?.value, certification.description?.value]
                .contains { $0.map { sentence.contains($0) || $0.contains("two-day course") } ?? false }
                && certification.name.value != "Thomas Kiel"
        }
        // Cut at its comma, the sentence's second part is an issuer no list names: that check comes first (#790)
        #expect(!holding.isEmpty && holding.allSatisfy { [.locationByPosition, .issuerUnsure].contains($0.check) },
                "\(result.cv.certifications)")
        #expect(result.cv.certifications.first?.check == nil)
    }

    // MARK: The work of a look at the head

    @Test("Each look at the head for a line of a list before the jobs counts a few steps for each block of the head")
    func eachLookCounts() throws {
        func steps(_ item: String, lists: Int) throws -> Int {
            let head = "Anna Weber\n" + (1...100).map { "Line \($0) of the head" }.joined(separator: "\n") + "\n"
            let list = "Skills\n\(item)\nExperience\nNurse, Northgate Hospital\n2019 – 2021\n"
            let text = head + String(repeating: list, count: lists)
            let (document, _) = DocumentBuilder.build(
                lines: PlainTextReader.lines(of: text).map { RawLine(text: $0) }, format: .pastedText
            )
            var work = AnalysisWork.standard
            _ = try SectionSegmenter.sections(of: document, work: &work)
            return work.steps
        }
        // A line in the shape of a name is looked at, one in lower case is not: two more looks at a head of 101 blocks
        let looked = try steps("Project Management", lists: 3) - steps("Project Management", lists: 1)
        let notLooked = try steps("project management", lists: 3) - steps("project management", lists: 1)
        #expect(looked - notLooked >= 2 * HeaderReader.HeadReadings.stepsToLook * 101)
    }

    @Test("A list that kept a line where a head could start has the document split once more, and that counts")
    func theHeadOfTheKeptLinesCounts() throws {
        func document(_ items: String) -> SourceDocument {
            let text = Self.head + "Skills\n\(items)\nExperience\nNurse, Northgate Hospital\n2019 – 2021\n"
            return DocumentBuilder.build(
                lines: PlainTextReader.lines(of: text).map { RawLine(text: $0) }, format: .pastedText
            ).0
        }
        func steps(_ items: String) throws -> Int {
            try CVReader.readSections(document(items), leftOut: [], work: .standard).findings.work.steps
        }
        var split = AnalysisWork.standard
        _ = try SectionSegmenter.sections(
            of: document("Project Management\nData Analysis"), keepingListItems: false, work: &split
        )
        // The same lines in lower case are not in the shape of a name: no list keeps them, and nothing is split again
        let extra = try steps("Project Management\nData Analysis") - steps("project management\ndata analysis")
        #expect(extra >= split.steps, "\(extra) steps more, a split takes \(split.steps)")
    }

    // MARK: A PDF

    private static let across =
        "Led a team of eight on the night shift, trained the new staff of the ward and wrote the reports"

    private func importedPDF(
        _ list: Listing, count: Int, next: Next, dated: Bool, lineAcross: Bool
    ) async throws -> ImportResult {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
        sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
        var y = 86.0
        if lineAcross {
            sketch.put(Self.across, x: 46, y: 74, size: 10)
            y = 98
        }
        sketch.put(list.heading, x: 70, y: y, size: 12, bold: true)
        y += 20
        for (index, item) in list.items.prefix(count).enumerated() {
            sketch.put(item, x: 70, y: y, size: 10)
            if dated {
                y += 14
                sketch.put("\(2012 + index)", x: 70, y: y, size: 10)
            }
            y += 16
        }
        if next == .summary {
            sketch.put(list.summary, x: 70, y: y + 14, size: 12, bold: true)
            sketch.put(list.sentence, x: 70, y: y + 34, size: 10)
            y += 40
        }
        sketch.put(list.jobs, x: 70, y: y + 14, size: 12, bold: true)
        sketch.put(list.job, x: 70, y: y + 34, size: 10)
        sketch.put("2019 – 2021", x: 70, y: y + 48, size: 10)
        return try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
    }

    @Test("In a PDF, a skill per line right before the jobs or the summary is a skill",
          arguments: skills, [false, true])
    func skillsBeforeTheProfileInAPDF(list: Listing, capitals: Bool) async throws {
        let list = list.cased(capitals: capitals)
        for count in [2, 3, 5, 8] {
            for next in Next.allCases {
                for (dated, lineAcross) in [(false, false), (false, true), (true, true)] {
                    let result = try await importedPDF(
                        list, count: count, next: next, dated: dated, lineAcross: lineAcross
                    )
                    let shape = "\(count) skills before the \(next)\(dated ? ", a year under each" : "")"
                        + (lineAcross ? ", a line across" : "")
                    #expect(result.cv.skills.map(\.value) == Array(list.items.prefix(count)), "\(shape)")
                    // The sentence across the page, in the head, stays visible when a summary is there to hold it
                    let unplaced = result.unplaced.map(\.text).filter { $0 != Self.across }
                    #expect(unplaced == (dated ? (0..<count).map { "\(2012 + $0)" } : []), "\(shape)")
                    #expect(result.cv.person.name?.value == "Anna Weber", "\(shape)")
                    #expect(Coverage.lost(result).isEmpty, "\(shape): \(Coverage.describe(Coverage.lost(result)))")
                }
            }
        }
    }

    @Test("In a PDF whose side column holds the head and the skills, the skills stay skills beside the jobs' column")
    func headAndSkillsInASideColumn() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 40, y: 40, size: 18, bold: true)
        sketch.put("anna.weber@example.com", x: 40, y: 64, size: 9)
        sketch.put("Skills", x: 40, y: 90, size: 12, bold: true)
        for (index, skill) in ["Project Management", "Data Analysis", "Team Leadership"].enumerated() {
            sketch.put(skill, x: 40, y: 110 + 14 * Double(index), size: 9)
        }
        sketch.put("Summary", x: 220, y: 40, size: 14, bold: true)
        sketch.put("Nurse with ten years in emergency care and busy wards across the city.", x: 220, y: 62, size: 10)
        sketch.put("Experience", x: 220, y: 88, size: 14, bold: true)
        sketch.put("Northgate Hospital", x: 220, y: 108, size: 11, bold: true)
        sketch.put("Nurse", x: 220, y: 124, size: 10)
        sketch.put("2019 - 2021", x: 220, y: 138, size: 10)
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
        #expect(result.cv.skills.map(\.value) == ["Project Management", "Data Analysis", "Team Leadership"])
        #expect(result.cv.person.name?.value == "Anna Weber")
        #expect(result.unplaced.isEmpty)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }
}
