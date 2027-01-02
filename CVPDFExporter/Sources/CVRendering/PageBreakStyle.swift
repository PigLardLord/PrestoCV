import CVDesignCatalog

/// The part of the builder's base style that says what stays together where a page ends: how much room a section's title
/// keeps for what follows it, and where an entry may break. `DocumentHTMLBuilder.baseStyle` puts these rules in their
/// place among the others and says what each is for.
enum PageBreakStyle {
    /// Room for the title's bottom padding and bottom margin and its bottom border, at what the markup contract lets a
    /// design set there, then for what must follow the title's last line: the next line, or the head and first line of
    /// a first entry with a description. Each part is in the title's em or in pt, whichever is larger (#467).
    static let reserve = room(following: "max(2.5em,\(lineReservePoints)pt)")
    static let descriptionReserve = room(following: "max(2.5em,\(descriptionReservePoints)pt)")

    /// The points that must follow a title's last line in pt, where the em is smaller: the next line, or the head and
    /// first line of a first entry with a description. `PageBreaks.largestEmptyFoot` is checked against these.
    static let lineReservePoints = 30
    static let descriptionReservePoints = 150

    private static func room(following next: String) -> String {
        "calc(2*\(atLeast(MarkupContract.titleBottomSpacing)) + \(atLeast(MarkupContract.borderWidth)) + \(next))"
    }

    private static func atLeast(_ limit: MarkupContract.Limit) -> String {
        func css(_ d: Double) -> String { d == d.rounded() ? String(Int(d)) : String(d) }
        return "max(\(css(limit.em))em,\(css(limit.pt))pt)"
    }

    /// The rules for every entry (see `DocumentHTMLBuilder.baseStyle`): a block, and kept whole after its section's first
    /// entry (#638). The split rules of a long later entry are more specific, and come after them.
    static let entryStyle = ".cv-entry{display:block!important}"
        + ".cv-section-start~.cv-entry{break-inside:avoid!important}"

    /// An entry of this many descriptions or more may break between two of them (#467).
    static let longEntryDescriptions = 6
    /// The descriptions a long entry of a design with a side column keeps with its head.
    static let startDescriptions = 2
    /// The points that must follow the last line of a later long entry's first block: the rest of its head and two
    /// description lines. The bundled designs need 129 to 134 pt; the head and first line need 143 pt at the contract's
    /// limits. `PageBreaks.largestEmptyFoot` is checked against it.
    static let entryHeadReservePoints = 170
    /// The points the two last descriptions of a long entry need: two lines of 1.6 x 10 pt and the space between them.
    static let entryTailReservePoints = 60

    /// The rules for a long entry (see `DocumentHTMLBuilder.baseStyle`). The entries after a section's first one are the
    /// siblings of `div.cv-section-start`; the first is inside it and keeps the rules of its start. A count of children is not CSS,
    /// so a long entry is one with six descriptions in a row. A block that holds an empty `::after` which overhangs the
    /// page's end by 1px moves whole with the lines the reserve covers, as a title does. `.cv-section-start~` also
    /// matches the first entry of an inline section (skills, profiles, interests), whose start holds only the title;
    /// those entries have no description lines, so the rules never apply to them. A certification whose last child is
    /// its link gets the tail reserve on the description before the link's two lines, so the next page can hold one
    /// description and the link.
    ///
    /// In narrow text such a reserve leaves a head alone at a page's foot, whatever its size, so the builder gives a long
    /// entry of a design with a side column a start that is kept whole by itself (`div.cv-entry-start`, #469).
    static func splitStyle(_ layout: PageLayout) -> String {
        let description = ".cv-entry-description"
        let long = ".cv-entry:has(>" + Array(repeating: description, count: longEntryDescriptions).joined(separator: "+") + ")"
        let later = ".cv-section-start~" + long, tail = ">\(description):nth-last-child(3)"
        func reserve(_ block: String, _ points: Int) -> String {
            block + "{display:flow-root!important;break-inside:avoid!important}"
                + block + "::after{content:\"\";display:block;height:\(points)pt;margin-bottom:calc(1px - \(points)pt);break-inside:avoid}"
        }
        switch layout {
        case .single:
            return later + "{break-inside:auto!important}" + reserve(later + ">:first-child", entryHeadReservePoints)
                + reserve(long + tail, entryTailReservePoints)
        case .sideColumn:
            let started = ".cv-entry:has(>.cv-entry-start)", later = ".cv-section-start~" + started
            return later + "{break-inside:auto!important}"
                + ".cv-entry-start{display:flow-root!important}" + later + ">.cv-entry-start{break-inside:avoid!important}"
                + reserve(started + tail, entryTailReservePoints)
        }
    }
}
