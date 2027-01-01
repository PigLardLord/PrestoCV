import CVDocumentModel
import CVDesignCatalog

/// Which sections of a document go in the side column of a design that has one (#469, ADR 0050). The design names the
/// kinds, and each column keeps the document's order.
///
/// The side column holds the named sections, under the contacts, as long as it ends on the first page by an estimate of its
/// lines: a PDF is read page by page, so each column is read whole only when the first one does. What does not fit stays
/// whole in the main column, in its place among the others: a section taller than the room on its own, then the last ones
/// backwards. The estimate decides where a section goes, never whether it prints: a side column longer than a page goes on.
struct SectionPlacement: Equatable {
    let side: [Section], main: [Section]

    /// The lines of 18 pt that a page of 770 pt between its margins holds.
    static let pageLines = 42
    /// The characters of 10 pt that fit on a line of the side column, a third of an A4 page less its padding.
    static let lineCharacters = 24
    /// A section's title with the space around it, and the space after an entry, in lines.
    static let titleLines = 3, entryGap = 1

    init(of document: CVDocument, beside kinds: Set<SideSection>) {
        let free = Self.pageLines - Self.contactLines(document.person)
        var beside = document.sections.enumerated().compactMap { index, section in
            Self.kind(of: section).flatMap { kinds.contains($0) ? (index: index, lines: Self.titleLines + Self.lines(of: section)) : nil }
        }.filter { $0.lines <= free }
        while beside.reduce(0, { $0 + $1.lines }) > free { beside.removeLast() }
        let places = Set(beside.map(\.index))
        side = beside.map { document.sections[$0.index] }
        main = document.sections.indices.filter { !places.contains($0) }.map { document.sections[$0] }
    }

    private static func contactLines(_ person: Person) -> Int {
        titleLines + [person.email, person.phone, person.location, person.website].reduce(0) { $0 + lines($1) }
    }

    /// The kind of a section as a design may name it, or nil for one that never stands beside.
    private static func kind(of section: Section) -> SideSection? {
        switch section {
        case .summary, .experience, .education: nil
        case .skills: .skills
        case .languages: .languages
        case .certifications: .certifications
        case .profiles: .profiles
        case .interests: .interests
        }
    }

    /// The lines the entries of a section take in the side column: none for a kind that never stands there.
    private static func lines(of section: Section) -> Int {
        switch section {
        case .summary, .experience, .education: 0
        case .skills(let items): items.reduce(0) { $0 + lines($1.name) }
        case .certifications(let items):
            items.reduce(0) { sum, item in
                sum + lines(item.name) + lines(item.issuer) + (item.year == nil ? 0 : 1) + lines(item.description)
                    + lines(item.url) + entryGap
            }
        case .languages(let items): items.reduce(0) { $0 + lines($1.language) }
        case .profiles(let links): links.reduce(0) { $0 + lines($1.platform + " " + $1.url) }
        case .interests(let items): items.reduce(0) { $0 + lines($1) }
        }
    }

    /// The lines of the side column a text takes, its own line breaks included.
    private static func lines(_ text: String?) -> Int {
        (text ?? "").split(separator: "\n").reduce(0) { $0 + ($1.count + lineCharacters - 1) / lineCharacters }
    }
}
