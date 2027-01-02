/// Where the builder puts the sections, which a design's manifest chooses (`layout`, `sideSections`) and its CSS is
/// written for (#469, ADR 0050). The design never places a box itself: the builder's base style owns the
/// columns.
public enum PageLayout: Sendable, Equatable {
    /// One column: every section in the document's order. Every design that names no layout.
    case single
    /// The header across the page, then a side column on the left, with the sections of these kinds, and a main one beside
    /// it, with the others. The markup is in that order, and each column keeps the document's.
    case sideColumn(Set<SideSection>)

    /// The layouts as a manifest names them.
    public static let names = ["single", "sideColumn"]
    public var name: String {
        switch self {
        case .single: Self.names[0]
        case .sideColumn: Self.names[1]
        }
    }

    /// The kinds beside as a manifest lists them, in one order whatever the package's; nil where there is no side column.
    public var sideSections: [String]? {
        switch self {
        case .single: nil
        case .sideColumn(let kinds): SideSection.allCases.filter(kinds.contains).map(\.rawValue)
        }
    }

    /// The layout that the two keys of a manifest name together, each nil where the manifest lacks it. Each fault is
    /// reported, and only a layout without one is returned.
    static func read(_ name: String?, sideSections: [String]?) -> (layout: PageLayout?, violations: [DesignPackageViolation]) {
        switch name ?? names[0] {
        case names[0]:
            return sideSections == nil ? (.single, []) : (nil, [.sideSectionsWithoutSideColumn])
        case names[1]:
            guard let sideSections else { return (nil, [.noSideSections]) }
            var kinds = Set<SideSection>()
            for text in sideSections {
                guard let kind = SideSection(rawValue: text) else { return (nil, [.unknownSideSection(text)]) }
                guard kinds.insert(kind).inserted else { return (nil, [.repeatedSideSection(text)]) }
            }
            return (.sideColumn(kinds), [])
        case let other:
            return (nil, [.unknownForm(MarkupForms.CodingKeys.layout.rawValue, other)])
        }
    }
}

/// The kinds of section a design may put in the side column, as `MarkupContract.sectionKinds` names them: lists of short
/// entries. The summary, the experience and the education hold running text, which a third of a page is too narrow for.
public enum SideSection: String, Sendable, Equatable, CaseIterable, Codable {
    case skills, languages, certifications, profiles, interests
}
