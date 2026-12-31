import XCTest

/// What the store screenshots show in each language besides the complete CV: the language and region the app starts
/// in, the list of CVs, and the CV pasted into the import. The CVs and the pasted texts are the made-up people of
/// `ScreenshotLanguage`; every employer, school and address is made up. The CVs carry the person's phone number, which
/// reaches nobody (see `ScreenshotLanguage`); the pasted texts give none.
extension ScreenshotLanguage {
    /// The language's code, as the screenshot tool names the attachments ("de-03", "es-ES-03")
    var code: String {
        switch self {
        case .english: "en"
        case .german: "de"
        case .italian: "it"
        case .spanish: "es"
        case .spanishOfSpain: "es-ES"
        case .french: "fr"
        case .portuguese: "pt"
        case .portugueseOfPortugal: "pt-PT"
        }
    }

    /// The language the app starts in, as a phone of the person's country names it: the app has one text for all of
    /// Latin America, and one for Brazil
    var phoneLanguage: String {
        switch self {
        case .spanish: "es-MX"
        case .portuguese: "pt-BR"
        case .english, .german, .italian, .spanishOfSpain, .french, .portugueseOfPortugal: code
        }
    }

    /// The region the app starts in, which writes its dates
    var region: String {
        switch self {
        case .english: "en_US"
        case .german: "de_DE"
        case .italian: "it_IT"
        case .spanish: "es_MX"
        case .spanishOfSpain: "es_ES"
        case .french: "fr_FR"
        case .portuguese: "pt_BR"
        case .portugueseOfPortugal: "pt_PT"
        }
    }

    /// The list of the first screen, most recently saved first: the complete CV, saved a day before `now`, then three
    /// copies of it adapted to other jobs, each with its own label and role, saved 2, 5 and 12 days before.
    func listCVs(now: Date) -> [SeedCV] {
        let complete = cv(saved: Self.days(1, before: now))
        let adapted = zip(adaptations, [2, 5, 12]).map { adaptation, days in
            Self.adapted(complete, title: adaptation.title, role: adaptation.role, saved: Self.days(days, before: now))
        }
        return [complete] + adapted
    }

    /// The label and the role of each adapted copy
    private var adaptations: [(title: String, role: String)] {
        switch self {
        case .english:
            [
                ("Operations Manager – Cedarline Logistics", "Operations Manager"),
                ("Program Manager – Bluefield Health", "Program Manager"),
                ("Project Lead – Hollis Renewables", "Project Lead"),
            ]
        case .german:
            [
                ("Stationsleitung – Klinik am Hafentor", "Stationsleitung"),
                ("Praxisanleitung – Pflegeschule Alsterblick", "Praxisanleiterin"),
                ("Pflegefachfrau – Rehaklinik Seewinkel", "Pflegefachfrau"),
            ]
        case .italian:
            [
                ("Direttrice – Farmacia del Borgo Alto", "Direttrice di farmacia"),
                ("Informatrice scientifica – Laboratori Vellani", "Informatrice scientifica del farmaco"),
                ("Farmacista ospedaliera – Ospedale di Valmora", "Farmacista ospedaliera"),
            ]
        case .spanish:
            [
                ("Directora de arte – Agencia Nopal Azul", "Directora de arte"),
                ("Diseño editorial – Ediciones Barranca", "Diseñadora editorial"),
                ("Identidad de marca – Casa Tequesquite", "Diseñadora de marca"),
            ]
        case .spanishOfSpain:
            [
                ("Jefa de partida – Hotel Brisa de Levante", "Jefa de partida"),
                ("Formadora – Aula Gastronómica Alcaparra", "Formadora de cocina"),
                ("Catering – Grupo Mesa Serena", "Responsable de catering"),
            ]
        case .french:
            [
                ("Lead front-end – Studio Loire Pixel", "Lead développeuse front-end"),
                ("Développeuse mobile – Navette Labs", "Développeuse mobile"),
                ("Consultante technique – Groupe Ardoise", "Consultante technique"),
            ]
        case .portuguese:
            [
                ("Gerente de projetos – Construtora Ipê Roxo", "Gerente de projetos"),
                ("Planejamento – Grupo Pinhão Verde", "Engenheira de planejamento"),
                ("Coordenadora de obras – Residencial Gralha", "Coordenadora de obras"),
            ]
        case .portugueseOfPortugal:
            [
                ("Chefe de manutenção – Papeleira Rio Manso", "Chefe de manutenção"),
                ("Automação – Grupo Lume Novo", "Técnico de automação"),
                ("Assistência técnica – Elevadores Monte Alvo", "Técnico de assistência"),
            ]
        }
    }

    /// A whole number of days before `date`, so that the list reads them as days whatever the hour
    private static func days(_ days: Int, before date: Date) -> Date {
        date.addingTimeInterval(-Double(days) * 24 * 60 * 60)
    }

    /// A copy of `cv` under another label and role, as a person adapts a CV to another job, saved at `saved`
    private static func adapted(_ cv: SeedCV, title: String, role: String, saved: Date) -> SeedCV {
        let person = cv.personal
        return SeedCV(
            title: title, saved: saved, language: cv.language,
            personal: .init(
                fullName: person.fullName, professionalTitle: role, email: person.email, phone: person.phone,
                location: person.location,
                website: person.website, summary: person.summary
            ),
            experiences: cv.experiences, education: cv.education, skills: cv.skills, languages: cv.languages,
            certifications: cv.certifications, profiles: cv.profiles, interests: cv.interests
        )
    }
}

// MARK: - The pasted CV

extension ScreenshotLanguage {
    /// A short CV as a person copies it from a document, in the language: the person, two jobs, a study and the
    /// skills. Its first line is the person's name.
    var pastedCV: String {
        switch self {
        case .english:
            """
            Emily Parker
            Project Manager · Denver, CO
            emily.parker@example.com

            Experience
            Project Manager, Ridgeline Freight, Denver, CO, 2019 – present
            Lead warehouse automation projects across three distribution centers.
            Project Coordinator, Hartwell Builders, Boulder, CO, 2015 – 2019
            Coordinated schedules, budgets and subcontractors for commercial buildings.

            Education
            B.S. in Business Administration, Larkspur State University, 2011 – 2015

            Skills
            Project planning, Stakeholder management, Budgeting, Risk management
            """
        case .german:
            """
            Lena Hoffmann
            Pflegefachfrau · Hamburg
            lena.hoffmann@example.com

            Berufserfahrung
            Pflegefachfrau Intensivstation, Klinikum Elbufer, Hamburg, seit 2018
            Pflege beatmeter und frisch operierter Patientinnen und Patienten.
            Pflegefachfrau Innere Medizin, Klinik am Kalkberg, Lüneburg, 2014 – 2018
            Pflege auf einer internistischen Station mit 32 Betten.

            Ausbildung
            Gesundheits- und Krankenpflegerin, Berufsfachschule für Pflege Lüneburg, 2011 – 2014

            Kenntnisse
            Intensivpflege, Praxisanleitung, Beatmungspflege, Wundmanagement
            """
        case .italian:
            """
            Giulia Conti
            Farmacista · Torino
            giulia.conti@example.com

            Esperienza
            Farmacista responsabile, Farmacia Aurora Nuova, Torino, dal 2019
            Gestione di ordini, magazzino e turni per un gruppo di 4 collaboratori.
            Farmacista, Parafarmacia Il Melograno, Moncalieri, 2016 – 2019
            Consulenza su farmaci da banco, dermocosmesi e integratori.

            Formazione
            Laurea magistrale in Farmacia, Università del Monviso, 2011 – 2016

            Competenze
            Consulenza al paziente, Gestione del magazzino, Farmacovigilanza, Dermocosmesi
            """
        case .spanish:
            """
            Lucía Martínez
            Diseñadora gráfica · Guadalajara, Jal.
            lucia.martinez@example.com

            Experiencia
            Diseñadora gráfica sénior, Estudio Alfarero, Guadalajara, desde 2020
            Identidad visual y piezas editoriales para clientes del sector cultural.
            Diseñadora gráfica, Imprenta Los Arcos, Guadalajara, 2017 – 2020
            Maquetación de catálogos y carteles, y preparación de archivos para imprenta.

            Formación
            Licenciatura en Diseño, Escuela de Arte y Diseño Puerta Nueva, 2013 – 2017

            Habilidades
            Identidad de marca, Diseño editorial, Maquetación, Tipografía
            """
        case .spanishOfSpain:
            """
            Marta Ruiz Ortega
            Jefa de cocina · Valencia
            marta.ruiz@example.com

            Experiencia
            Jefa de cocina, Restaurante Azahar Viejo, Valencia, desde 2021
            Cocina mediterránea de mercado para 70 comensales por servicio.
            Cocinera, Hotel Faro de Poniente, Alicante, 2016 – 2021
            Partida de carnes y pescados, y banquetes de hasta 200 invitados.

            Formación
            Técnica Superior en Dirección de Cocina, Escuela de Hostelería Puerto Claro, 2014 – 2016

            Competencias
            Cocina mediterránea, Gestión de equipos, Control de costes, Seguridad alimentaria
            """
        case .french:
            """
            Camille Laurent
            Développeuse web · Nantes
            camille.laurent@example.com

            Expérience
            Développeuse web full stack, Atelier Numérique de l'Erdre, Nantes, depuis 2021
            Applications de gestion pour des collectivités locales.
            Développeuse web, Agence Bocage Digital, Angers, 2018 – 2021
            Sites et applications web pour des PME de la région.

            Formation
            Master Informatique, Université du Val d'Erdre, 2016 – 2018

            Compétences
            Développement front-end, Tests automatisés, API REST, Bases de données SQL
            """
        case .portuguese:
            """
            Ana Ferreira
            Engenheira civil · Curitiba
            ana.ferreira@example.com

            Experiência
            Engenheira de obras, Construtora Vale Verde, Curitiba, desde 2019
            Gestão de obras residenciais de até 12 pavimentos.
            Engenheira civil júnior, Araucária Projetos, Curitiba, 2016 – 2019
            Orçamentos, cronogramas e acompanhamento de obras comerciais.

            Formação
            Engenharia Civil, Escola de Engenharia Serra do Mar, 2011 – 2016

            Competências
            Gestão de obras, Planejamento, Leitura de projetos, Orçamento
            """
        case .portugueseOfPortugal:
            """
            Tiago Moreira
            Técnico de manutenção · Aveiro
            tiago.moreira@example.com

            Experiência
            Técnico de manutenção industrial, Cerâmica Ria Clara, Aveiro, desde 2021
            Manutenção preventiva e corretiva de três linhas de produção.
            Eletromecânico, Metalomecânica Serra Parda, Águeda, 2017 – 2021
            Montagem, afinação e reparação de máquinas, e gestão das peças em armazém.

            Formação
            Curso Profissional de Manutenção Industrial, Escola Profissional Farol da Barra, 2014 – 2017

            Competências
            Manutenção preventiva, Diagnóstico de avarias, Eletricidade industrial, Leitura de projetos
            """
        }
    }
}
