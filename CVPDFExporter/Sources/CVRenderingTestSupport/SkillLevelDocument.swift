import Foundation
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVBundledHeadings

/// A CV whose skills carry every rating, 1 to 5, and one skill without a rating (#619). Its printed text shows each
/// rated skill's level as "n/5" right after the skill's name, and nothing after the unrated skill's name.
public enum SkillLevelDocument {
    public static let rated: [(name: String, rating: Int)] = [("Welding", 1), ("Plumbing", 2), ("Carpentry", 3), ("Tiling", 4), ("Masonry", 5)]
    public static let unrated = "Driving"

    public static let document = CVDocument(language: "en", person: Person(name: "Ada Lovelace"), sections: [
        .skills(rated.map { SkillItem(name: $0.name, rating: $0.rating) } + [SkillItem(name: unrated)]),
    ])

    /// The document as the builder renders it with `design`, in the design's default palette and fonts.
    public static func rendered(with design: ValidatedDesign) throws -> RenderedDocument {
        DocumentHTMLBuilder().render(document, stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette,
                                     fonts: design.manifest.defaultFonts, headings: try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en"))
    }

    /// What the printed `text` gets wrong: a rated skill whose name is not followed by its level, or a level after the
    /// unrated skill's name. Any run of white space, a no-break space or a line end included, separates two words.
    public static func faults(in text: String) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let missing = rated.filter { !words.contains("\($0.name) \($0.rating)/5") }.map { "no level after \($0.name): \($0.rating)/5" }
        let unratedLevel = NSRegularExpression.escapedPattern(for: unrated) + " [0-9]+/[0-9]+"
        let extra = words.range(of: unratedLevel, options: .regularExpression) == nil ? [] : ["a level after \(unrated)"]
        return missing + extra
    }
}
