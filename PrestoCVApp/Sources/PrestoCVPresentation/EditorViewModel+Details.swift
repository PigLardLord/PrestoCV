/// What the card at the top of the editor's form shows (#696): the person's name, their job title, and the ways to
/// reach them that hold text, in the order the CV prints them, each without the spaces around it. The website is not
/// on the card. The view words the placeholder of a blank name and builds the card's label from `spoken` (R13).
public struct NameCardContent: Hashable, Sendable {
    /// The full name; nil while it is blank, for the placeholder.
    public let name: String?
    /// The job title; nil while it is blank.
    public let professionalTitle: String?
    /// The e-mail address, the phone and the place, each only when it holds text.
    public let contacts: [CardContact]

    /// What VoiceOver reads of the card: the name, or `placeholder` while it is blank, then each line, as the card shows
    /// them, one after the other.
    public func spoken(placeholder: String) -> String {
        ([name ?? placeholder] + [professionalTitle].compactMap { $0 } + contacts.map(\.text)).joined(separator: ", ")
    }
}

/// A way to reach the person, as the card shows it: its kind, which the view gives a symbol, and its text.
public struct CardContact: Hashable, Sendable {
    public let kind: ContactKind
    public let text: String

    public init(kind: ContactKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// The kind of a way to reach the person on the card.
public enum ContactKind: Hashable, Sendable, CaseIterable {
    case email, phone, location
}

extension EditorViewModel {

    /// The card at the top of the form, from the text the form holds now.
    public var nameCard: NameCardContent {
        let contacts: [(ContactKind, String)] = [(.email, form.email), (.phone, form.phone), (.location, form.location)]
        return NameCardContent(
            name: Self.shown(form.fullName), professionalTitle: Self.shown(form.professionalTitle),
            contacts: contacts.compactMap { kind, text in Self.shown(text).map { CardContact(kind: kind, text: $0) } }
        )
    }

    /// Opens the page of the personal details, from the card. The page stays open on a wide screen and a narrow one.
    public func openDetails() {
        isDetailsOpen = true
    }

    /// The person went back to the form. A focus the page was asked for and never gave is asked for no more.
    public func closeDetails() {
        isDetailsOpen = false
        fieldToFocus = nil
        spotToShow = nil
    }

    /// Whether a page stands over the form: a row's, or the personal details'. While one does, the system's Back leads
    /// to the form, not to the list.
    public var showsAPage: Bool {
        !pages.isEmpty
    }

    /// `text` without the spaces and line breaks around it, nil when nothing else is left.
    private static func shown(_ text: String) -> String? {
        let start = text.firstIndex { !$0.isWhitespace } ?? text.endIndex
        let end = text.lastIndex { !$0.isWhitespace }.map(text.index(after:)) ?? start
        return start < end ? String(text[start..<end]) : nil
    }
}
