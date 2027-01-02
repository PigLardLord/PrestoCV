import CVDocumentModel
import CVDesignCatalog
import CVRendering

/// #467: CVs whose section after the profile falls at every height of a page's foot as the profile grows, one profile
/// line per paragraph. The names and contacts are made up.
public enum PageBreakDocument {
    /// Enough profile lengths that the section after the profile starts at every height of a page's foot.
    public static let summaryLines = 4...39

    /// A4 with room for every document: the longest takes five pages in the macOS fonts, one more than `PageSetup.a4`
    /// keeps, and a page the renderer drops would read as lost text.
    public static let page = PageSetup(widthPoints: PageSetup.a4.widthPoints, heightPoints: PageSetup.a4.heightPoints, maxPages: 8)

    /// What follows the profile.
    public enum Body: String, Sendable, CaseIterable {
        /// One role of eight one-line duties.
        case shortRole
        /// The most skills a section holds, 200, with names long enough that the section is longer than a page.
        case manySkills
        /// A first role of one-line duties, then a short role at another firm. The duties grow with the profile, from 20 to
        /// 55, so the first role grows from shorter than a page to longer than one.
        case longFirstRole
        /// A first role of fifteen one-line duties, shorter than a page, then two short roles at other firms (#620). Under
        /// a short profile the first role starts on the first page and breaks to the next one, so the first page is full.
        case threeRoles
        /// A short first role (one duty), then a role of `summaryLines + 16` one-line duties, then a short one: the long
        /// role's start falls at every height of a page's foot as the profile grows, and it splits (#467).
        case longLaterRole
        /// Two roles of twenty one-line duties: a long role also follows a long one (#467).
        case twoLongRoles
    }

    /// The role whose head is in a section's start: it may have one line above a page break (#620).
    public static let firstRole = "senior developer"
    /// What every duty of a role starts with.
    public static let bodyPrefix = "Duty "

    /// The role a duty line names, in lower case, or nil for any other line.
    public static func role(of line: String) -> String? {
        guard line.hasPrefix(bodyPrefix), let start = line.range(of: " of the "),
              let end = line.range(of: ", one line long.", range: start.upperBound..<line.endIndex) else { return nil }
        return String(line[start.upperBound..<end.lowerBound])
    }

    /// An imported design that sets the most the markup contract lets a section title set below its last line: the
    /// bottom padding and the bottom margin at `MarkupContract.titleBottomSpacing`, and a bottom border at
    /// `MarkupContract.borderWidth`, in em or, on a small title, in pt. Unlike the bundled designs, none keeps an entry
    /// whole itself, as an imported design need not (#638): `em` says nothing about page breaks, `pt` lets an entry
    /// break, `grid` lays an entry out as a grid of two columns and `flex` as a flex column, with titles in em. The
    /// base style keeps a later entry whole unless it is long, and prints every entry as a block.
    public enum LimitDesign: String, Sendable, CaseIterable {
        case em, pt, grid, flex

        public var css: String {
            let spacing = MarkupContract.titleBottomSpacing, border = MarkupContract.borderWidth
            let em = ".cv-section-title{padding-bottom:\(spacing.em)em;margin-bottom:\(spacing.em)em;"
                + "border-bottom:\(border.em)em solid var(--color-primary)}"
            return switch self {
            case .em: em
            case .pt: ".cv-entry{break-inside:auto}.cv-section-title{font-size:7pt;padding-bottom:\(spacing.pt)pt;"
                + "margin-bottom:\(spacing.pt)pt;border-bottom:\(border.pt)pt solid var(--color-primary)}"
            case .grid: ".cv-entry{display:grid;grid-template-columns:1fr 1fr;column-gap:3pt}" + em
            case .flex: ".cv-entry{display:flex;flex-direction:column;column-gap:3pt}" + em
            }
        }
    }

    public static func document(summaryLines: Int, body: Body) -> CVDocument {
        let profile = Section.summary((1...summaryLines).map { "Line \($0) of a profile that fills the page." }.joined(separator: "\n"))
        return CVDocument(language: "en", person: Person(name: "Alex Example", professionalTitle: "Software developer",
                                                         email: "alex@example.org", phone: "+49 30 0000000", location: "Berlin"),
                          sections: [profile] + sections(body, summaryLines: summaryLines))
    }

    /// `document` with a name, a title, contacts, jobs and employers too long for one line in any design (#1052). The
    /// duties keep their words. The jobs have no dates: in a two-line head PDFKit read them among the lines of titles
    /// this long, so a title counted as missing, and with a text missing no repeat is looked for.
    public static func wrappingHeads(_ document: CVDocument) -> CVDocument {
        var long = document
        long.person.name = "Alexandra Maximiliane Example and Sample of the Long Names Who Needs More Lines Than One"
        long.person.professionalTitle = "Software developer" + tail
        long.person.email = "alexandra.maximiliane.example.and.sample@a-long-name-of-a-company-and-of-its-town.example.org"
        long.person.location = "Berlin" + tail
        long.sections = document.sections.map { section in
            guard case .experience(let jobs) = section else { return section }
            return .experience(jobs.map { job in
                var job = job
                job.role += tail
                job.company += tail
                job.period = nil
                return job
            })
        }
        return long
    }

    /// `headings` with a title of the jobs too long for one line in any design.
    public static func wrappingTitles(_ headings: Headings) -> Headings {
        var long = headings
        long.experience += tail
        return long
    }

    private static let tail = " with a second part that says much more about the same thing, so that no design"
        + " has the room to print the whole of it on a single line of the page"

    /// The lines that must never end a page: the titles, and the heads of the roles.
    public static func startLines(_ headings: Headings) -> [String] {
        [headings.summary, headings.experience, headings.skills, "Senior developer", "Example GmbH", "Berlin",
         "01/2020 – \(headings.present)", "Developer", "Sample AG", "Hamburg", "03/2015 – \(headings.present)",
         "Trainee", "Demo KG", "Munich", "09/2012 – \(headings.present)"]
    }

    private static func sections(_ body: Body, summaryLines: Int) -> [Section] {
        switch body {
        case .shortRole:
            [.experience([firstRole(duties: 8)])]
        case .manySkills:
            [.skills((1...200).map { SkillItem(name: "Skill \(number($0)) with a long name") })]
        case .longFirstRole:
            [.experience([firstRole(duties: summaryLines + 16),
                          role("Developer", at: "Sample AG", in: "Hamburg", from: DocumentDate(year: 2015, month: 3), duties: 3)])]
        case .threeRoles:
            [.experience([firstRole(duties: 15),
                          role("Developer", at: "Sample AG", in: "Hamburg", from: DocumentDate(year: 2015, month: 3), duties: 4),
                          role("Trainee", at: "Demo KG", in: "Munich", from: DocumentDate(year: 2012, month: 9), duties: 4)])]
        case .longLaterRole:
            [.experience([firstRole(duties: 1), later("Developer", at: "Sample AG", duties: summaryLines + 16),
                          role("Trainee", at: "Demo KG", in: "Munich", from: DocumentDate(year: 2012, month: 9), duties: 3)])]
        case .twoLongRoles:
            [.experience([firstRole(duties: 20), later("Developer", at: "Sample AG", duties: 20)])]
        }
    }

    private static func later(_ name: String, at company: String, duties: Int) -> ExperienceItem {
        role(name, at: company, in: "Hamburg", from: DocumentDate(year: 2015, month: 3), duties: duties)
    }

    /// The first role, whose head is in `startLines`.
    private static func firstRole(duties: Int) -> ExperienceItem {
        role("Senior developer", at: "Example GmbH", in: "Berlin", from: DocumentDate(year: 2020, month: 1), duties: duties)
    }

    private static func role(_ name: String, at company: String, in place: String, from start: DocumentDate, duties: Int) -> ExperienceItem {
        ExperienceItem(role: name, company: company, location: place, period: DocumentPeriod(start: start, end: .present),
                       description: (1...duties).map { "Duty \(number($0)) of the \(name.lowercased()), one line long." }
                           .joined(separator: "\n"))
    }

    /// Three digits, so no item's text is part of another's.
    private static func number(_ n: Int) -> String { n < 10 ? "00\(n)" : n < 100 ? "0\(n)" : "\(n)" }
}
