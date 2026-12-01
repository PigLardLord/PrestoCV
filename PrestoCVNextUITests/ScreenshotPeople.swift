import XCTest

/// The languages of the store screenshots, each with the made-up person whose complete CV they show: the people of the
/// first app's screenshots, with every section the new editor shows filled. The people, employers, schools and issuers
/// are made up; every address and link is at example.com. Each phone number can reach nobody: the American one is in
/// the 555-0100 to 555-0199 range kept for fiction, the German one among the numbers the Bundesnetzagentur keeps for
/// films and plays, the French one among the numbers ARCEP keeps for audiovisual works; Italy, Mexico and Brazil keep
/// no such range, so those numbers are all zeros.
enum ScreenshotLanguage: CaseIterable {
    case english, german, italian, spanish, french, portuguese

    /// The complete CV of the language's person, made and last saved at `saved`.
    func cv(saved: Date) -> SeedCV {
        switch self {
        case .english: Self.emilyParker(saved: saved)
        case .german: Self.lenaHoffmann(saved: saved)
        case .italian: Self.giuliaConti(saved: saved)
        case .spanish: Self.luciaMartinez(saved: saved)
        case .french: Self.camilleLaurent(saved: saved)
        case .portuguese: Self.anaFerreira(saved: saved)
        }
    }
}

// MARK: - English

extension ScreenshotLanguage {
    private static func emilyParker(saved: Date) -> SeedCV {
        SeedCV(
            title: "Project Manager – Ridgeline Freight", saved: saved, language: "en",
            personal: .init(
                fullName: "Emily Parker", professionalTitle: "Project Manager", email: "emily.parker@example.com",
                phone: "(303) 555-0142", location: "Denver, CO", website: "https://example.com/emily-parker",
                summary: "Project manager with eight years of experience in logistics and construction. "
                    + "I plan projects end to end, keep teams and suppliers on one schedule, "
                    + "and deliver on time and on budget."
            ),
            experiences: [
                .init(
                    role: "Project Manager", company: "Ridgeline Freight", location: "Denver, CO", period: .since(2019),
                    description: "Lead warehouse automation projects across three distribution centers.\n"
                        + "• Manage a team of 6 coordinators and analysts\n"
                        + "• Launched a new sorting line two weeks ahead of schedule\n"
                        + "• Cut picking errors by 30% with a barcode scanning process"
                ),
                .init(
                    role: "Project Coordinator", company: "Hartwell Builders", location: "Boulder, CO",
                    period: .from(2015, to: 2019),
                    description: "Coordinated schedules, budgets and subcontractors for commercial buildings.\n"
                        + "• Kept 12 projects within budget\n"
                        + "• Introduced a shared planning board for site teams"
                ),
            ],
            education: [
                .init(
                    degree: "B.S. in Business Administration", school: "Larkspur State University",
                    period: .from(2011, to: 2015), description: "Major in operations management."
                ),
            ],
            skills: [
                .init(name: "Project planning", level: 5), .init(name: "Stakeholder management", level: 5),
                .init(name: "Budgeting", level: 4), .init(name: "Risk management", level: 4),
                .init(name: "Agile methods", level: 4), .init(name: "Process improvement", level: 4),
            ],
            languages: [.init(language: "English", proficiency: .native), .init(language: "Spanish", proficiency: .b1)],
            certifications: [
                .init(
                    name: "Certified Project Lead", issuer: "Larkspur Project Institute",
                    description: "Planning, risk and cost control for projects across several sites.",
                    issued: .init(year: 2018), link: "https://example.com/certificates/emily-parker"
                ),
            ],
            profiles: [.init(platform: "Portfolio", link: "https://example.com/portfolio/emily-parker")],
            interests: ["Hiking", "Photography", "Community volunteering"]
        )
    }
}

// MARK: - German

extension ScreenshotLanguage {
    private static func lenaHoffmann(saved: Date) -> SeedCV {
        SeedCV(
            title: "Intensivpflege – Klinikum Elbufer", saved: saved, language: "de",
            personal: .init(
                fullName: "Lena Hoffmann", professionalTitle: "Pflegefachfrau", email: "lena.hoffmann@example.com",
                phone: "040 66969 142", location: "Hamburg", website: "https://example.com/lena-hoffmann",
                summary: "Pflegefachfrau mit zehn Jahren Berufserfahrung in der Inneren Medizin "
                    + "und der Intensivpflege. Ich arbeite ruhig und sorgfältig, auch wenn es auf der Station "
                    + "hektisch wird, und leite neue Kolleginnen und Kollegen gern an."
            ),
            experiences: [
                .init(
                    role: "Pflegefachfrau, Intensivstation", company: "Klinikum Elbufer", location: "Hamburg",
                    period: .since(2018),
                    description: "Pflege beatmeter und frisch operierter Patientinnen und Patienten.\n"
                        + "• Praxisanleiterin für 5 Auszubildende\n"
                        + "• Neue Checkliste für die Schichtübergabe eingeführt\n"
                        + "• Mitglied im Hygieneteam der Station"
                ),
                .init(
                    role: "Pflegefachfrau, Innere Medizin", company: "Klinik am Kalkberg", location: "Lüneburg",
                    period: .from(2014, to: 2018),
                    description: "Pflege auf einer internistischen Station mit 32 Betten.\n"
                        + "• Verantwortlich für Wundmanagement und Pflegedokumentation"
                ),
            ],
            education: [
                .init(
                    degree: "Ausbildung zur Gesundheits- und Krankenpflegerin",
                    school: "Berufsfachschule für Pflege Lüneburg", period: .from(2011, to: 2014),
                    description: "Examen mit der Note sehr gut."
                ),
            ],
            skills: [
                .init(name: "Intensivpflege", level: 5), .init(name: "Praxisanleitung", level: 5),
                .init(name: "Beatmungspflege", level: 4), .init(name: "Wundmanagement", level: 4),
                .init(name: "Pflegedokumentation", level: 4), .init(name: "Notfallmanagement", level: 4),
            ],
            languages: [
                .init(language: "Deutsch", proficiency: .native), .init(language: "Englisch", proficiency: .b2),
            ],
            certifications: [
                .init(
                    name: "Weiterbildung Intensivpflege", issuer: "Akademie am Elbufer",
                    description: "Zweijährige berufsbegleitende Weiterbildung mit Praxiseinsätzen.",
                    issued: .init(year: 2020), link: "https://example.com/zertifikate/lena-hoffmann"
                ),
            ],
            profiles: [.init(platform: "Berufsprofil", link: "https://example.com/profil/lena-hoffmann")],
            interests: ["Rudern", "Kochen", "Radfahren"]
        )
    }
}

// MARK: - Italian

extension ScreenshotLanguage {
    private static func giuliaConti(saved: Date) -> SeedCV {
        SeedCV(
            title: "Farmacista – Farmacia Aurora Nuova", saved: saved, language: "it",
            personal: .init(
                fullName: "Giulia Conti", professionalTitle: "Farmacista", email: "giulia.conti@example.com",
                phone: "000 000 0000", location: "Torino", website: "https://example.com/giulia-conti",
                summary: "Farmacista con nove anni di esperienza in farmacia. Consiglio i pazienti con chiarezza, "
                    + "seguo ordini e magazzino e coordino un piccolo gruppo di lavoro."
            ),
            experiences: [
                .init(
                    role: "Farmacista responsabile", company: "Farmacia Aurora Nuova", location: "Torino",
                    period: .since(2019),
                    description: "Gestione di ordini, magazzino e turni per un gruppo di 4 collaboratori.\n"
                        + "• Avvio della prenotazione di esami e della misurazione della pressione\n"
                        + "• Tutor di 3 tirocinanti\n"
                        + "• Farmaci scaduti in magazzino ridotti del 20%"
                ),
                .init(
                    role: "Farmacista", company: "Parafarmacia Il Melograno", location: "Moncalieri",
                    period: .from(2016, to: 2019),
                    description: "Consulenza su farmaci da banco, dermocosmesi e integratori."
                ),
            ],
            education: [
                .init(
                    degree: "Laurea magistrale in Farmacia", school: "Università del Monviso",
                    period: .from(2011, to: 2016),
                    description: "Tesi sulla farmacovigilanza nella farmacia di comunità."
                ),
            ],
            skills: [
                .init(name: "Consulenza al paziente", level: 5), .init(name: "Gestione del magazzino", level: 4),
                .init(name: "Farmacovigilanza", level: 4), .init(name: "Dermocosmesi", level: 4),
                .init(name: "Coordinamento del personale", level: 4), .init(name: "Preparazioni galeniche", level: 3),
            ],
            languages: [
                .init(language: "Italiano", proficiency: .native), .init(language: "Inglese", proficiency: .b2),
                .init(language: "Francese", proficiency: .a2),
            ],
            certifications: [
                .init(
                    name: "Corso di perfezionamento in farmacia clinica", issuer: "Università del Monviso",
                    description: "Corso annuale su terapie, interazioni tra farmaci e aderenza.",
                    issued: .init(year: 2018), link: "https://example.com/certificati/giulia-conti"
                ),
            ],
            profiles: [.init(platform: "Profilo professionale", link: "https://example.com/profilo/giulia-conti")],
            interests: ["Montagna", "Fotografia", "Cucina"]
        )
    }
}

// MARK: - Spanish

extension ScreenshotLanguage {
    private static func luciaMartinez(saved: Date) -> SeedCV {
        SeedCV(
            title: "Diseño gráfico – Estudio Alfarero", saved: saved, language: "es",
            personal: .init(
                fullName: "Lucía Martínez", professionalTitle: "Diseñadora gráfica",
                email: "lucia.martinez@example.com", phone: "00 0000 0000", location: "Guadalajara",
                website: "https://example.com/lucia-martinez",
                summary: "Diseñadora gráfica con siete años de experiencia en identidad de marca y diseño editorial. "
                    + "Convierto ideas complejas en piezas claras y cuido cada detalle, "
                    + "del primer boceto a la imprenta."
            ),
            experiences: [
                .init(
                    role: "Diseñadora gráfica sénior", company: "Estudio Alfarero", location: "Guadalajara",
                    period: .since(2020),
                    description: "Identidad visual y piezas editoriales para clientes del sector cultural.\n"
                        + "• Coordino a 2 diseñadores júnior\n"
                        + "• Nueva imagen para un festival con 40.000 visitantes\n"
                        + "• Plantillas que redujeron a la mitad el tiempo de maquetación"
                ),
                .init(
                    role: "Diseñadora gráfica", company: "Imprenta Los Arcos", location: "Guadalajara",
                    period: .from(2017, to: 2020),
                    description: "Maquetación de catálogos y carteles, y preparación de archivos para imprenta."
                ),
            ],
            education: [
                .init(
                    degree: "Grado en Diseño", school: "Escuela de Arte y Diseño Puerta Nueva",
                    period: .from(2013, to: 2017), description: "Especialidad en diseño gráfico."
                ),
            ],
            skills: [
                .init(name: "Identidad de marca", level: 5), .init(name: "Diseño editorial", level: 5),
                .init(name: "Maquetación", level: 5), .init(name: "Tipografía", level: 4),
                .init(name: "Ilustración", level: 4), .init(name: "Preimpresión", level: 4),
            ],
            languages: [
                .init(language: "Español", proficiency: .native), .init(language: "Inglés", proficiency: .c1),
                .init(language: "Francés", proficiency: .a2),
            ],
            certifications: [
                .init(
                    name: "Curso de tipografía avanzada", issuer: "Escuela de Arte y Diseño Puerta Nueva",
                    description: "Diseño y ajuste de familias tipográficas para edición.",
                    issued: .init(year: 2019), link: "https://example.com/certificados/lucia-martinez"
                ),
            ],
            profiles: [.init(platform: "Portafolio", link: "https://example.com/portafolio/lucia-martinez")],
            interests: ["Cerámica", "Cine", "Senderismo"]
        )
    }
}

// MARK: - French

extension ScreenshotLanguage {
    private static func camilleLaurent(saved: Date) -> SeedCV {
        SeedCV(
            title: "Développeuse web – Atelier Numérique", saved: saved, language: "fr",
            personal: .init(
                fullName: "Camille Laurent", professionalTitle: "Développeuse web",
                email: "camille.laurent@example.com", phone: "02 61 91 12 34", location: "Nantes",
                website: "https://example.com/camille-laurent",
                summary: "Développeuse web avec six ans d'expérience sur des applications métier. "
                    + "J'aime écrire un code clair et testé, et travailler au plus près des personnes "
                    + "qui utilisent mes outils."
            ),
            experiences: [
                .init(
                    role: "Développeuse web full stack", company: "Atelier Numérique de l'Erdre", location: "Nantes",
                    period: .since(2021),
                    description: "Applications de gestion pour des collectivités locales.\n"
                        + "• Accompagnement de 2 développeurs juniors\n"
                        + "• Mise en place des tests automatisés sur 4 projets\n"
                        + "• Audit et mise en conformité de l'accessibilité"
                ),
                .init(
                    role: "Développeuse web", company: "Agence Bocage Digital", location: "Angers",
                    period: .from(2018, to: 2021),
                    description: "Sites et applications web pour des PME de la région."
                ),
            ],
            education: [
                .init(
                    degree: "Master Informatique", school: "Université du Val d'Erdre", period: .from(2016, to: 2018),
                    description: "Spécialité génie logiciel."
                ),
            ],
            skills: [
                .init(name: "Développement front-end", level: 5), .init(name: "Tests automatisés", level: 5),
                .init(name: "API REST", level: 4), .init(name: "Bases de données SQL", level: 4),
                .init(name: "Accessibilité numérique", level: 4), .init(name: "Méthodes agiles", level: 4),
            ],
            languages: [
                .init(language: "Français", proficiency: .native), .init(language: "Anglais", proficiency: .c1),
                .init(language: "Espagnol", proficiency: .b1),
            ],
            certifications: [
                .init(
                    name: "Auditrice en accessibilité numérique", issuer: "Institut du Val d'Erdre",
                    description: "Audit de l'accessibilité des sites et des applications web.",
                    issued: .init(year: 2022), link: "https://example.com/certificats/camille-laurent"
                ),
            ],
            profiles: [.init(platform: "Portfolio", link: "https://example.com/portfolio/camille-laurent")],
            interests: ["Escalade", "Musique", "Jeux de société"]
        )
    }
}

// MARK: - Portuguese

extension ScreenshotLanguage {
    private static func anaFerreira(saved: Date) -> SeedCV {
        SeedCV(
            title: "Engenheira de obras – Vale Verde", saved: saved, language: "pt-BR",
            personal: .init(
                fullName: "Ana Ferreira", professionalTitle: "Engenheira civil", email: "ana.ferreira@example.com",
                phone: "(00) 00000-0000", location: "Curitiba", website: "https://example.com/ana-ferreira",
                summary: "Engenheira civil com oito anos de experiência em obras residenciais e comerciais. Planejo e "
                    + "acompanho obras do início ao fim, com foco em prazo, orçamento e segurança."
            ),
            experiences: [
                .init(
                    role: "Engenheira de obras", company: "Construtora Vale Verde", location: "Curitiba",
                    period: .since(2019),
                    description: "Gestão de obras residenciais de até 12 pavimentos.\n"
                        + "• Coordeno equipes de até 40 pessoas\n"
                        + "• Redução de 15% no desperdício de materiais\n"
                        + "• Nenhum acidente com afastamento em 3 anos"
                ),
                .init(
                    role: "Engenheira civil júnior", company: "Araucária Projetos", location: "Curitiba",
                    period: .from(2016, to: 2019),
                    description: "Orçamentos, cronogramas e acompanhamento de obras comerciais."
                ),
            ],
            education: [
                .init(
                    degree: "Engenharia Civil", school: "Escola de Engenharia Serra do Mar",
                    period: .from(2011, to: 2016),
                    description: "Trabalho de conclusão sobre estruturas pré-moldadas."
                ),
            ],
            skills: [
                .init(name: "Gestão de obras", level: 5), .init(name: "Planejamento", level: 5),
                .init(name: "Leitura de projetos", level: 5), .init(name: "Orçamento", level: 4),
                .init(name: "Segurança do trabalho", level: 4), .init(name: "Liderança de equipes", level: 4),
            ],
            languages: [
                .init(language: "Português", proficiency: .native), .init(language: "Inglês", proficiency: .b2),
                .init(language: "Espanhol", proficiency: .b1),
            ],
            certifications: [
                .init(
                    name: "Especialização em Gestão de Obras", issuer: "Escola de Engenharia Serra do Mar",
                    description: "Planejamento, custos e qualidade na construção civil.",
                    issued: .init(year: 2018), link: "https://example.com/certificados/ana-ferreira"
                ),
            ],
            profiles: [.init(platform: "Portfólio", link: "https://example.com/portfolio/ana-ferreira")],
            interests: ["Ciclismo", "Fotografia", "Voluntariado"]
        )
    }
}
