/// How the builder lays out the page's header, which a design's manifest chooses (`header`) and its CSS is written for
/// (#1052). Either way the markup is in reading order: the name, the title, the contacts.
public enum HeaderForm: String, Sendable, Equatable, CaseIterable, Codable {
    /// The name, the title and each contact, one block after the other. Every design that names no form.
    case stacked
    /// Two groups a design can set side by side: the name, with its first word apart from the others, and the title; then
    /// the contacts, each after a small drawing of what it is.
    case contactsBeside
}

/// How the builder writes a section's title, which a design's manifest chooses (`sectionTitle`) and its CSS is written
/// for (#1052).
public enum SectionTitleForm: String, Sendable, Equatable, CaseIterable, Codable {
    /// The heading alone. Every design that names no form.
    case plain
    /// The heading's words are an element of their own, as wide as they are, so a design can draw a line under them that
    /// lies on the line under the whole title.
    case marked
}

/// How the builder writes an entry's description of several lines, which a design's manifest chooses (`descriptions`)
/// and its CSS is written for (#1052).
public enum DescriptionForm: String, Sendable, Equatable, CaseIterable, Codable {
    /// A paragraph for each line. Every design that names no form.
    case paragraphs
    /// A bullet before each line of a description of two lines or more; a line that starts with a mark or a number of
    /// its own keeps it, and a description of one line has none.
    case bulleted
}

/// What the builder writes between two skills and between two interests, which a design's manifest chooses
/// (`inlineLists`) and its CSS is written for (#1052).
public enum InlineListForm: String, Sendable, Equatable, CaseIterable, Codable {
    /// A space: the design sets the entries apart. Every design that names no form.
    case spaced
    /// A comma and a space.
    case commas
}

/// The forms of markup a design's manifest names, all optional keys: a manifest that names none has the first
/// form of each, the only one before its key existed. The builder emits them and the design's CSS is written for them.
public struct MarkupForms: Sendable, Equatable, Codable {
    public var entryHead = EntryHead.stacked
    public var header = HeaderForm.stacked
    public var sectionTitle = SectionTitleForm.plain
    public var descriptions = DescriptionForm.paragraphs
    public var inlineLists = InlineListForm.spaced
    /// The one form of two keys: a side column comes with the kinds of section it holds.
    public var layout = PageLayout.single

    public init() {}

    enum CodingKeys: String, CodingKey, CaseIterable {
        case entryHead, header, sectionTitle, descriptions, inlineLists, layout, sideSections
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entryHead = try c.decodeIfPresent(EntryHead.self, forKey: .entryHead) ?? entryHead
        header = try c.decodeIfPresent(HeaderForm.self, forKey: .header) ?? header
        sectionTitle = try c.decodeIfPresent(SectionTitleForm.self, forKey: .sectionTitle) ?? sectionTitle
        descriptions = try c.decodeIfPresent(DescriptionForm.self, forKey: .descriptions) ?? descriptions
        inlineLists = try c.decodeIfPresent(InlineListForm.self, forKey: .inlineLists) ?? inlineLists
        layout = try Self.layout(in: c)
    }

    private static func layout(in c: KeyedDecodingContainer<CodingKeys>) throws -> PageLayout {
        let (layout, violations) = PageLayout.read(try c.decodeIfPresent(String.self, forKey: .layout),
                                                   sideSections: try c.decodeIfPresent([String].self, forKey: .sideSections))
        guard let layout else {
            let reason = violations.map(\.description).joined(separator: "; ")
            throw DecodingError.dataCorruptedError(forKey: .layout, in: c, debugDescription: reason)
        }
        return layout
    }

    /// The first form of each is written as no key, so a design stored before a key existed is written as it was.
    public func encode(to encoder: any Encoder) throws {
        let first = MarkupForms()
        var c = encoder.container(keyedBy: CodingKeys.self)
        if entryHead != first.entryHead { try c.encode(entryHead, forKey: .entryHead) }
        if header != first.header { try c.encode(header, forKey: .header) }
        if sectionTitle != first.sectionTitle { try c.encode(sectionTitle, forKey: .sectionTitle) }
        if descriptions != first.descriptions { try c.encode(descriptions, forKey: .descriptions) }
        if inlineLists != first.inlineLists { try c.encode(inlineLists, forKey: .inlineLists) }
        if let sideSections = layout.sideSections {
            try c.encode(layout.name, forKey: .layout); try c.encode(sideSections, forKey: .sideSections)
        }
    }

    /// The forms `manifest` names, and the violations of the keys that name a form the catalog does not know or that do
    /// not go together. Nil when a key is not a string, or `sideSections` no list of strings: an explicit null names no
    /// form, so it is as malformed as a number.
    static func read(from manifest: [String: Any]) -> (forms: MarkupForms, violations: [DesignPackageViolation])? {
        var forms = MarkupForms(), violations: [DesignPackageViolation] = []
        let isWellFormed = CodingKeys.allCases.allSatisfy { key in
            guard let value = manifest[key.rawValue] else { return true }
            return key == .sideSections ? value is [String] : value is String
        }
        guard isWellFormed else { return nil }
        func set<Form: RawRepresentable<String>>(_ key: CodingKeys, _ path: WritableKeyPath<MarkupForms, Form>) {
            guard let name = manifest[key.rawValue] as? String else { return }
            if let form = Form(rawValue: name) { forms[keyPath: path] = form } else { violations.append(.unknownForm(key.rawValue, name)) }
        }
        set(.entryHead, \.entryHead)
        set(.header, \.header)
        set(.sectionTitle, \.sectionTitle)
        set(.descriptions, \.descriptions)
        set(.inlineLists, \.inlineLists)
        let (layout, layoutViolations) = PageLayout.read(manifest[CodingKeys.layout.rawValue] as? String,
                                                         sideSections: manifest[CodingKeys.sideSections.rawValue] as? [String])
        forms.layout = layout ?? forms.layout
        return (forms, violations + layoutViolations)
    }
}
