import CVDocumentModel
import CVDesignCatalog
import CVRendering

/// #469: a CV in two columns whose long jobs start at the foot of a page as the main column moves down, in a dense design. The
/// reserve that keeps a job's head with its first lines in one column left heads alone here. The names and contacts are made up.
public enum SideColumnDocument {
    /// How far the main column's text starts below the header, in points. These take the third job
    /// to the foot of the first page on the Mac and the iPad; the fault showed in a band of 15 pt.
    public static let topPaddings = Array(stride(from: 23, through: 44, by: 3))

    public static func design(head: EntryHead, topPadding: Int) throws -> ValidatedDesign {
        try DesignStoreContract.design(id: "fixture-aside", css: """
            .cv{font-family:var(--font-body);font-size:10pt;line-height:1.3}
            .cv-side{padding:0 15pt 0 24pt}
            .cv-main{padding:\(topPadding)pt 34pt 0 45pt}
            .cv-header{display:flex;flex-wrap:wrap;column-gap:12pt;padding:0 34pt 0 24pt}
            .cv-name{font-family:var(--font-heading);font-size:20pt;line-height:1.15;margin:0}
            .cv-title{font-size:11pt;margin:1pt 0 3pt}
            .cv-name,.cv-title{width:100%}
            .cv-contact,.cv-phone,.cv-location{margin:0}
            .cv-section{margin-bottom:11pt}
            .cv-section-title{font-family:var(--font-heading);font-size:11pt;text-transform:uppercase;letter-spacing:0.5pt;border-bottom:0.75pt solid var(--color-primary);padding-bottom:1pt;margin:0 0 5pt}
            .cv-entry{break-inside:avoid;margin-bottom:7pt}
            .cv-entry-title-line{display:flex;justify-content:space-between;align-items:baseline;column-gap:12pt}
            .cv-entry-title{font-family:var(--font-heading);font-size:10.5pt;margin:0;flex:1}
            .cv-entry-period{font-size:9pt;margin:0}
            .cv-entry-subtitle,.cv-entry-subtitle-line{margin:0}
            .cv-entry-location{font-size:9pt;margin:0}
            .cv-entry-description{margin:2pt 0 0}
            .cv-summary{margin:0 0 3pt}
            .cv-skill{display:block;margin:0 0 3pt}
            """, defaultFonts: .serif, entryHead: head, layout: .sideColumn(Set(SideSection.allCases)))
    }

    /// A plain design in two columns with the rules of `css` after its own.
    public static func design(adding css: String, head: EntryHead = .stacked) throws -> ValidatedDesign {
        try DesignStoreContract.design(id: "fixture-aside-plain", css: """
            .cv{font-family:var(--font-body);font-size:10pt;line-height:1.3}
            .cv-side{padding:12pt 15pt 0 24pt}
            .cv-main{padding:12pt 34pt 0 20pt}
            .cv-header{padding:0 34pt 0 24pt}
            .cv-name{font-size:20pt;margin:0}
            .cv-title{font-size:11pt;margin:0}
            .cv-contact,.cv-phone,.cv-location,.cv-entry-period,.cv-entry-subtitle,.cv-entry-location,.cv-entry-subtitle-line{margin:0}
            .cv-section-title{font-size:11pt;margin:0 0 5pt}
            .cv-entry-title{font-size:10.5pt;margin:0}
            .cv-entry-description{margin:2pt 0 0}
            .cv-skill{display:block;margin:0 0 3pt}
            """ + css, entryHead: head, layout: .sideColumn(Set(SideSection.allCases)))
    }

    /// The document with the header of `person`.
    public static func document(of person: Person) -> CVDocument {
        CVDocument(language: document.language, person: person, sections: document.sections)
    }

    public static let document = CVDocument(
        language: "en",
        person: Person(name: "Alex Example", professionalTitle: "Warehouse manager", email: "alex@example.org",
                       phone: "+49 30 0000000", location: "Berlin"),
        sections: [
            .summary("Keeps a warehouse of forty people running day and night, with no accident in six years."),
            .experience([job(1, duties: 3), job(2, duties: 8), job(3, duties: 8), job(4, duties: 6)]),
            .skills((1...8).map { SkillItem(name: "Skill number \($0)") }),
            .languages([LanguageItem(language: "German", level: .native), LanguageItem(language: "English", level: .b2)]),
            // A name that wraps beside its year, in the order a PDF reader gives it, is a whole name.
            .certifications([CertificationItem(name: "Safety course for night work with forklift trucks", issuer: "Board", year: 2008)]),
        ])

    /// The lines that must never end a page of the main column: the titles and the heads of the jobs.
    public static func startLines(_ headings: Headings, head: EntryHead) -> [String] {
        [headings.summary, headings.experience] + (1...4).flatMap { n -> [String] in
            let dates = "03/200\(n) – 04/201\(n)"
            return switch head {
            case .stacked: ["Role\(n) Operations Manager", "Firm\(n) Works", "Town\(n)", dates]
            case .twoLines: ["Role\(n) Operations Manager", dates, "Role\(n) Operations Manager \(dates)", "Firm\(n) Works · Town\(n)"]
            }
        }
    }

    private static func job(_ n: Int, duties: Int) -> ExperienceItem {
        ExperienceItem(role: "Role\(n) Operations Manager", company: "Firm\(n) Works", location: "Town\(n)",
                       period: DocumentPeriod(start: DocumentDate(year: 2000 + n, month: 3), end: .date(DocumentDate(year: 2010 + n, month: 4))),
                       description: (1...duties).map { duty($0, of: n) }.joined(separator: "\n"))
    }

    /// Twenty-two words in an order of its own, so the duties wrap to different lines.
    private static func duty(_ number: Int, of job: Int) -> String {
        let words = ["planned", "checked", "loads", "drivers", "routes", "orders", "night", "stock", "forms", "crew", "safety", "week",
                     "returns", "scanned", "and", "the", "with", "for"]
        return "M\(job)0\(number) " + (0..<22).map { words[($0 * 7 + number * 3 + job) % words.count] }.joined(separator: " ")
    }
}
