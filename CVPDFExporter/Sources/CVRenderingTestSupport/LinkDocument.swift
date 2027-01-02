import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVBundledHeadings

/// A CV of several pages with the links that are hard to place (#390): one that wraps, one that begins another, one that
/// occurs twice, and a web address the summary names as well, with
/// punctuation around it.
public enum LinkDocument {
    public static let site = "https://marta.example", repeated = "https://courses.example/a(1)/b"
    public static let long = "https://verify.example.org/certificates/2026/advanced-warehouse-logistics-and-safety/"
        + "holder/marta-kowalska/session-0042/document-7781-final-version?lang=en&format=full"
    /// Every link of the document, in its order.
    public static let destinations = [site, repeated, long, repeated, site + "/blog", "https://code.example/mk", "https://code.example/mk-two"]

    public static let document = CVDocument(
        language: "en",
        person: Person(name: "Marta Kowalska", professionalTitle: "Warehouse lead", email: "marta@example.org", website: site),
        sections: [
            .summary("Fifteen years in warehouses. More at \(site), and on paper (see \(site))."),
            .experience((1...4).map { ExperienceItem(role: "Warehouse clerk \($0)", company: "Company \($0)", description: duties) }),
            .certifications([
                CertificationItem(name: "Forklift", issuer: "Courses", year: 2020, url: repeated),
                CertificationItem(name: "Safety", issuer: "Verify", year: 2021, url: long),
                CertificationItem(name: "Crane", issuer: "Courses", year: 2022, url: repeated),
            ]),
            .profiles([ProfileLink(platform: "Blog", url: site + "/blog"), ProfileLink(platform: "Code", url: "https://code.example/mk"),
                       ProfileLink(platform: "More code", url: "https://code.example/mk-two")]),
        ]
    )

    private static let duties = Array(repeating: "Prepared and checked the orders of the day with the team, and kept the stock counts right.",
                                      count: 6).joined(separator: "\n")

    /// The document as the builder renders it with `design`, in the design's default palette, in `fonts`.
    public static func rendered(with design: ValidatedDesign, fonts: FontScheme) throws -> RenderedDocument {
        DocumentHTMLBuilder().render(document, stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette,
                                     fonts: fonts, headings: try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en"))
    }
}
