import Testing
import Foundation

// MARK: - Colour sets and the names the build makes for them

/// The build makes a symbol for each colour set of the catalogue (`PasteButtonFill` gives `Color.pasteButtonFill`), so a
/// role of the same name is declared twice: the Mac build fails, and Linux cannot see it (#640). And a colour set that no
/// role reads is a colour the design system does not name: it is read by a role, or listed with the issue that will use it.
@Suite("The look - colour sets have readers, and roles keep clear of their generated names")
struct AssetSymbolClashTests {

    private static let colourExtension = NumberedText.lines(#"^extension\s+(Color|\w*ShapeStyle)\b[^{]*\{"#)
    private static let member = try! NSRegularExpression(pattern: #"\bstatic\s+(?:var|let)\s+(\w+)"#)

    /// The roles that take the name the build makes for a colour set: a `static var` or `static let` in an extension of
    /// `Color` or of a type whose name ends in `ShapeStyle`, anywhere under `PrestoCVNext`.
    static func clashes(in sources: LookSources) -> [String] {
        let generated = Dictionary(sources.colourSets.flatMap { folder in
            LookRules.generatedNames(of: LookSources.setName(folder)).map { ($0, LookSources.setName(folder)) }
        }, uniquingKeysWith: { first, _ in first })
        var problems: [String] = []
        for file in sources.files {
            let text = file.skeleton
            for found in text.matches(Self.colourExtension) {
                let open = NSMaxRange(found.range) - 1
                let body = text.slice(NSMaxRange(found.range), text.blockEnd(from: open))
                for role in LookStructure.matchesOf(Self.member, in: body) {
                    let name = LookStructure.substring(body, role.range(at: 1))
                    guard let set = generated[name] else { continue }
                    let line = text.line(at: NSMaxRange(found.range) + role.range.location)
                    problems.append("The role `\(name)` (`\(file.path):\(line)`) has the name the build generates for the colour set `\(set)`. "
                                    + "Name the role for what it marks.")
                }
            }
        }
        return problems
    }

    /// The colour sets that no role reads and no pending entry of the family `colourSet` lists.
    static func setsWithoutReader(in sources: LookSources, pending: [LookPendingFile.Entry]) -> [String] {
        let listed = Set(pending.filter { $0.family == LookFamily.colourSet.rawValue }.map(\.file))
        return LookRules(sources).setsWithoutReader().filter { !listed.contains($0) }.map { folder in
            "The colour set `\(LookSources.setName(folder))` has no reader. Give it a role in Colours.swift, delete it, or list it in "
                + "docs/design/look-pending.json with the issue that will use it."
        }
    }

    // MARK: - Tests

    @Test("The check reads the colour sets of the catalogue and their generated names")
    func checkReadsTheSets() throws {
        let sets = try LookSources.repository().colourSets.map(LookSources.setName)

        #expect(sets.contains("AccentColor") && sets.contains("FilledControlFill") && sets.contains("PasteButtonFill"), "\(sets)")
        #expect(LookRules.generatedNames(of: "OnAccentColor") == ["onAccentColor", "onAccent"])
        #expect(LookRules.generatedNames(of: "PasteButtonFill") == ["pasteButtonFill"])
    }

    @Test("No role takes the name the build makes for a colour set")
    func noRoleTakesAGeneratedName() throws {
        for problem in Self.clashes(in: try LookSources.repository()) { Issue.record(Comment(rawValue: problem)) }
    }

    @Test("Every colour set is read by a role, or listed with the issue that will use it")
    func everyColourSetHasAReader() throws {
        let pending = try LookPendingFile.decode(try Repository.text(LookPendingFile.path))

        for problem in Self.setsWithoutReader(in: try LookSources.repository(), pending: pending.pending) {
            Issue.record(Comment(rawValue: problem))
        }
    }

    @Test("The rules catch a role with a generated name and a set with no reader, and pass the rest", arguments: PlantedColourSet.samples)
    func plantedSamples(sample: PlantedColourSet) throws {
        let sources = try LookSources.repository().planting([LookRules.colours: sample.colours, LookRules.filledControl: ""])
            .with(colourSets: sample.sets.map { LookSources.catalogue + $0 + ".colorset" })

        let problems = Self.clashes(in: sources) + Self.setsWithoutReader(in: sources, pending: [])

        #expect(problems.isEmpty != sample.fails, "\(sample.what): \(problems)")
    }
}

/// A sample of SPEC.md: `Colours.swift` replaced, `FilledControl.swift` emptied (it reads two sets), and the colour sets
/// of the catalogue.
struct PlantedColourSet: Sendable, CustomStringConvertible {
    let what: String
    let colours: String
    let sets: [String]
    let fails: Bool

    var description: String { what }

    private static let reader = #"Color(ColorResource(name: "PasteButtonFill", bundle: .main))"#

    static let samples: [PlantedColourSet] = [
        PlantedColourSet(what: "a set OnAccentColor with static var onAccent",
                         colours: "extension ShapeStyle where Self == Color {\n    static var onAccent: Color { Color(ColorResource(name: \"OnAccentColor\", bundle: .main)) }\n}",
                         sets: ["OnAccentColor"], fails: true),
        PlantedColourSet(what: "a set PasteButtonFill with static var pasteButtonFill",
                         colours: "extension Color {\n    static var pasteButtonFill: Color { \(reader) }\n}",
                         sets: ["PasteButtonFill"], fails: true),
        PlantedColourSet(what: "a role named like a set in an extension of AnyShapeStyle",
                         colours: "extension AnyShapeStyle {\n    static var onAccent: AnyShapeStyle { AnyShapeStyle(.primary) }\n}\nlet r = ColorResource(name: \"OnAccentColor\", bundle: .main)",
                         sets: ["OnAccentColor"], fails: true),
        PlantedColourSet(what: "a set with no reader and no entry",
                         colours: "extension Color {\n    static var pasteButton: Color { \(reader) }\n}",
                         sets: ["PasteButtonFill", "BrandInk"], fails: true),
        PlantedColourSet(what: "a set whose name is read only in a comment",
                         colours: "extension Color {\n    // ColorResource(name: \"PasteButtonFill\", bundle: .main)\n    static var pasteButton: Color { .primary }\n}",
                         sets: ["PasteButtonFill"], fails: true),
        PlantedColourSet(what: "PasteButtonFill read by static var pasteButton",
                         colours: "extension Color {\n    static var pasteButton: Color { \(reader) }\n}",
                         sets: ["PasteButtonFill"], fails: false),
        PlantedColourSet(what: "AccentColor with no reader",
                         colours: "extension Color {\n    static var pasteButton: Color { \(reader) }\n}",
                         sets: ["AccentColor", "PasteButtonFill"], fails: false),
        PlantedColourSet(what: "a role named like a set, as a function",
                         colours: "extension Color {\n    static func onAccent() -> Color { Color(ColorResource(name: \"OnAccentColor\", bundle: .main)) }\n}",
                         sets: ["OnAccentColor"], fails: false),
        PlantedColourSet(what: "a reader with no space after name: is no reader",
                         colours: spaced(#"name:"PasteButtonFill""#), sets: ["PasteButtonFill"], fails: true),
        PlantedColourSet(what: "a reader with three spaces after name: is no reader",
                         colours: spaced(#"name:   "PasteButtonFill""#), sets: ["PasteButtonFill"], fails: true),
        PlantedColourSet(what: "a reader with a line break after name: is no reader",
                         colours: spaced("name:\n        \"PasteButtonFill\""), sets: ["PasteButtonFill"], fails: true),
    ]

    /// A role that reads `PasteButtonFill` with `argument` as the name of the resource.
    private static func spaced(_ argument: String) -> String {
        "extension Color {\n    static var pasteButton: Color { Color(ColorResource(\(argument), bundle: .main)) }\n}"
    }
}
