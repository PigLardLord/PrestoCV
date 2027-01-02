import CVDocumentModel
import CVDesignCatalog

/// Which sections of a document go in the side column of a design that has one (#469, ADR 0050). The design names the
/// kinds, and each column keeps the document's order.
///
/// The side column starts under the header and holds the named sections as long as it ends on the first page, by an
/// estimate of both heights in lines: a PDF is read page by page, so each column is read whole only when the first one
/// does. What does not fit stays whole in the main column, in its place among the others: a section taller than the room
/// on its own, then the last ones backwards. The estimate decides where a section goes, never whether it prints: a side
/// column longer than a page goes on. Under a header that leaves it no room nothing stands beside.
struct SectionPlacement: Equatable {
    let side: [Section], main: [Section]

    /// The lines of 18 pt that a page of 770 pt between its margins holds under the room at its top (`ColumnStyle`).
    static let pageLines = 42
    /// The characters of 10 pt that fit on a line of the side column, a third of an A4 page less its padding.
    static let lineCharacters = 24
    /// A section's title with the space around it, and the space after an entry, in lines.
    static let titleLines = 3, entryGap = 1
    /// The header's lines besides its text, which are the space above, inside and below it, and those of a line of the name,
    /// in the largest type of a CV.
    static let headerSpace = 5, nameLines = 2
    /// The characters on a line of the name, and on one of the title and the contacts, where the header starts at the main
    /// column's edge. The contacts follow each other with the space of a few characters between them.
    static let nameCharacters = 16, headerCharacters = 50, contactGap = 4
    /// The same where the contacts stand beside the name: half a line for each of the two.
    static let halfHeaderCharacters = 25

    init(of document: CVDocument, beside kinds: Set<SideSection>, under header: HeaderForm) {
        let free = Self.pageLines - Self.headerLines(document.person, header)
        var taken = 0
        let places = document.sections.enumerated().compactMap { index, section in
            Self.kind(of: section).flatMap { kinds.contains($0) ? (index: index, lines: Self.titleLines + Self.lines(of: section)) : nil }
        }.filter { $0.lines <= free }.prefix { section in
            taken += section.lines
            return taken <= free
        }.map(\.index)
        side = places.map { document.sections[$0] }
        main = document.sections.indices.filter { !places.contains($0) }.map { document.sections[$0] }
    }

    /// Contacts beside the name are counted under it, a line or more each: where they do not fit beside it, they wrap there.
    private static func headerLines(_ person: Person, _ form: HeaderForm) -> Int {
        let contacts = [person.email, person.phone, person.location, person.website].compactMap(\.self).filter { !$0.isEmpty }
        let name = headerSpace + nameLines * nameRows(person.name)
        switch form {
        case .stacked:
            return name + lines(person.professionalTitle, of: headerCharacters)
                + lines(contacts.reduce(0) { $0 + $1.count + contactGap }, of: headerCharacters)
        case .contactsBeside:
            return name + lines(person.professionalTitle, of: halfHeaderCharacters)
                + contacts.reduce(0) { $0 + lines($1, of: halfHeaderCharacters) }
        }
    }

    /// The lines of the name. In so large a type few words fit on one, so it is measured word by word.
    private static func nameRows(_ name: String) -> Int {
        name.split(whereSeparator: \.isWhitespace).reduce(into: (rows: 0, room: 0)) { line, word in
            if word.count < line.room {
                line.room -= word.count + 1
            } else {
                let rows = lines(word.count, of: nameCharacters)
                line = (line.rows + rows, rows * nameCharacters - word.count)
            }
        }.rows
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

    /// The lines a text takes, its own line breaks included.
    private static func lines(_ text: String?, of characters: Int = lineCharacters) -> Int {
        (text ?? "").split(separator: "\n").reduce(0) { $0 + lines($1.count, of: characters) }
    }

    private static func lines(_ count: Int, of characters: Int) -> Int { (count + characters - 1) / characters }
}
