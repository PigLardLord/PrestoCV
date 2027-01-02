import CVDesignCatalog
import CVDocumentModel

/// The page's header in the form the design names (`HeaderForm`). Either way it reads the name, the title, then the
/// contacts: email, phone, place, website.
struct HeaderMarkup {
    let person: Person
    let form: HeaderForm

    /// What the base style adds for the form. Two groups side by side leave each less than the page's width, so a word
    /// too long for its group wraps; the drawings have one size in every design.
    static func style(for form: HeaderForm) -> String {
        switch form {
        case .stacked: ""
        case .contactsBeside: ".cv-header{overflow-wrap:anywhere}.cv-contact-icon>svg{display:block;width:11pt;height:11pt}"
        }
    }

    var html: HTML { el(.header, "cv-header", [], parts) }

    /// The header's texts as they read: one group, or the name with the title and then the contacts, side by side.
    var textGroups: [[String]] {
        switch form {
        case .stacked: [parts.flatMap(\.textNodes)]
        case .contactsBeside: parts.map(\.textNodes)
        }
    }

    private var parts: [HTML] {
        switch form {
        case .stacked:
            return [el(.h1, "cv-name", [], [.text(person.name)])] + title + contacts { _, text in [.text(text)] }
        case .contactsBeside:
            let contacts = contacts { icon, text in
                [el(.span, "cv-contact-icon", [], [.icon(icon)]),
                 el(.span, "cv-contact-text", [], [icon == .email ? .breakingAfterAt(text) : .text(text)])]
            }
            return [el(.div, "cv-identity", [], [el(.h1, "cv-name", [], nameInTwoParts)] + title)]
                + (contacts.isEmpty ? [] : [el(.div, "cv-contacts", [], contacts)])
        }
    }

    private var title: [HTML] {
        guard let title = person.professionalTitle, !title.isEmpty else { return [] }
        return [el(.p, "cv-title", [], [.text(title)])]
    }

    private func contacts(_ content: (ContactIcon, String) -> [HTML]) -> [HTML] {
        func line(_ icon: ContactIcon, _ value: String?, _ cls: String) -> [HTML] {
            guard let value, !value.isEmpty else { return [] }
            return [el(.p, cls, [], content(icon, value))]
        }
        let website = person.website.flatMap(WebLink.init)
            .map { [el(.a, "cv-website", [(.href, $0.url)], content(.website, $0.url))] } ?? []
        return line(.email, person.email, "cv-contact") + line(.phone, person.phone, "cv-phone")
            + line(.location, person.location, "cv-location") + website
    }

    /// The first word, then the others: a rule of type, not a guess at the family name, which a document does not tell
    /// from the rest. A name of one word is all in the second part.
    private var nameInTwoParts: [HTML] {
        let words = person.name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first, words.count > 1 else { return [el(.span, "cv-name-rest", [], [.text(person.name)])] }
        return [el(.span, "cv-name-first", [], [.text(String(first))]), .separator,
                el(.span, "cv-name-rest", [], [.text(words.dropFirst().joined(separator: " "))])]
    }
}
