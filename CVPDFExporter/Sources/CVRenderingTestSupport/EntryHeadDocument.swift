import Foundation
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVBundledHeadings

/// A CV whose experience, education and certification entries have every part of their heads, in words found nowhere
/// else in it (#644). Its printed text reads each head in the order of the design's form (`EntryHead`): the title, the
/// organisation, the place, then the dates when stacked; the title, the dates, the organisation, the place on two
/// lines, the title with its dates on one and the organisation with its place on the next.
public enum EntryHeadDocument {
    /// One entry's head, its parts by role. Education and certifications have no place.
    public struct Head: Sendable, Equatable {
        public let title: String, dates: String, organisation: String, place: String?
    }

    /// The heads as the builder prints them in English.
    public static let heads = [
        Head(title: "Quartermaster", dates: "03/2019 – Present", organisation: "Zephyr Freight", place: "Ravenna"),
        Head(title: "Oceanography", dates: "2010 – 2014", organisation: "Tirrenia Institute", place: nil),
        Head(title: "Rigging Licence", dates: "2021", organisation: "Harbour Board", place: nil),
    ]

    public static let document = CVDocument(language: "en", person: Person(name: "Ada Lovelace"), sections: [
        .experience([ExperienceItem(role: "Quartermaster", company: "Zephyr Freight", location: "Ravenna",
                                    period: DocumentPeriod(start: DocumentDate(year: 2019, month: 3), end: .present),
                                    description: "Planned the loading of every ship.")]),
        .education([EducationItem(degree: "Oceanography", school: "Tirrenia Institute",
                                  period: DocumentPeriod(start: DocumentDate(year: 2010),
                                                         end: .date(DocumentDate(year: 2014))))]),
        .certifications([CertificationItem(name: "Rigging Licence", issuer: "Harbour Board", year: 2021)]),
    ])

    /// The document as the builder renders it with `design`, in the design's default palette and fonts.
    public static func rendered(with design: ValidatedDesign) throws -> RenderedDocument {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        return DocumentHTMLBuilder().render(document, stylesheet: design.stylesheet,
                                            palette: design.manifest.defaultPalette.palette,
                                            fonts: design.manifest.defaultFonts, headings: headings)
    }

    /// A head's parts in the order the form prints them.
    public static func order(of head: Head, in form: EntryHead) -> [String] {
        switch form {
        case .stacked: [head.title, head.organisation] + [head.place].compactMap { $0 } + [head.dates]
        case .twoLines: [head.title, head.dates, head.organisation] + [head.place].compactMap { $0 }
        }
    }

    /// What the printed `text` gets wrong: a part of a head missing or printed more than once, or two parts out of the
    /// form's order. With `lines`, for a reader that keeps the page's lines (PDFKit), a two-line head must also have its
    /// title and dates on one line, its organisation and place on one line, and the organisation below the dates.
    public static func faults(in text: String, form: EntryHead, lines: Bool) -> [String] {
        var faults: [String] = []
        for head in heads {
            let faultsBefore = faults.count
            let parts = order(of: head, in: form)
            let found = parts.map { part in text.ranges(of: part) }
            for (part, ranges) in zip(parts, found) where ranges.count != 1 {
                faults.append("\(part) printed \(ranges.count) times")
            }
            let starts = found.compactMap { $0.count == 1 ? $0[0] : nil }
            guard starts.count == parts.count else { continue }
            for i in 1..<starts.count where starts[i].lowerBound < starts[i - 1].upperBound {
                faults.append("\(parts[i]) before \(parts[i - 1])")
            }
            guard lines, form == .twoLines, faults.count == faultsBefore else { continue }
            func breaks(_ a: Range<String.Index>, _ b: Range<String.Index>) -> Bool {
                text[a.upperBound..<b.lowerBound].contains(where: \.isNewline)
            }
            if breaks(starts[0], starts[1]) { faults.append("\(head.title) and \(head.dates) on two lines") }
            if !breaks(starts[1], starts[2]) { faults.append("\(head.organisation) on the line of \(head.dates)") }
            if starts.count == 4, breaks(starts[2], starts[3]) {
                faults.append("\(head.organisation) and \(head.place ?? "") on two lines")
            }
        }
        return faults
    }
}
