import Foundation
import Testing

// MARK: - Modules Names Tests

/// A target or a type that `docs/architecture/modules.md` names in code style is in the repository: deleted and renamed
/// names stayed in the guide unseen.
@Suite("Modules Names Tests")
struct ModulesNamesTests {

    private static let modulesPath = "docs/architecture/modules.md"
    private static let rulesPath = "Tools/ArchitectureCheck/rules.json"

    /// Names the guide may use although no source holds them, each with its reason. An entry that is no longer needed
    /// fails the check.
    private static let exceptions: [String: String] = [
        "LSSupportsOpeningDocumentsInPlace": "a key of the built Info.plist, set in the project file",
        "MinimumOSVersion": "a key of the built Info.plist, read by a shell script",
        "NSInvalidArgumentException": "an exception of Apple's that only comments name",
    ]

    /// The names the guide claims that the repository at `paths` does not hold.
    static func missing(in guide: String, paths: [String], excluding: [String],
                        text: (String) throws -> String) rethrows -> Set<String> {
        try SourceNames.notHeld(ClaimedNames.read(in: guide), paths: paths, excluding: excluding, text: text)
    }

    private static func excludedFolders() throws -> [String] {
        let rules = try JSONDecoder().decode(ModulesDocsTests.Rules.self, from: Data(Repository.text(rulesPath).utf8))
        let excluded = rules.targets.filter { $0.kind == "excluded" }.compactMap(\.path)
        #expect(!excluded.isEmpty, "\(rulesPath) excludes no folder: the reading of its paths is broken")
        return excluded
    }

    // MARK: Checks of the repository

    @Test("modules.md names only targets and types the repository holds")
    func namedTargetsAndTypesExist() throws {
        let guide = try Repository.text(Self.modulesPath)
        #expect(ClaimedNames.read(in: guide).count > 200, "the reading of \(Self.modulesPath) finds too few names")
        let missing = try Self.missing(
            in: guide, paths: Repository.presentFiles(), excluding: Self.excludedFolders(), text: Repository.text)
        let unexplained = missing.subtracting(Self.exceptions.keys)
        #expect(unexplained.isEmpty, "\(Self.modulesPath) names what no source holds: \(unexplained.sorted())")
        let unneeded = Set(Self.exceptions.keys).subtracting(missing)
        #expect(unneeded.isEmpty, "these exceptions are no longer needed: \(unneeded.sorted())")
    }

    // MARK: Checks of the reading

    private static let sources = [
        "App/Sources/Kit/Store.swift": """
            import PDFKit
            // GoneFromComments
            struct Store { let name = "a GoneFromText"; let header = "Authorization"; let file = "Records.csv"
                func load(_ id: CVID) {} }
            """,
        "App/Sources/Shim/Shim.m": "@implementation ShimReader /* GoneFromObjC */ @end",
        "App/Tests/KitTests/Info.plist": "<string>GoneFromData</string>",
        "App/Tests/KitTests/Samples.swift": #"let planted = "GoneFromTests""#,
        "Old/Sources/Gone.swift": "struct GoneFromExcluded {}",
    ]

    private static func missingFromSample(in guide: String) -> Set<String> {
        missing(in: guide, paths: Array(sources.keys), excluding: ["Old"]) { sources[$0] ?? "" }
    }

    @Test("A name that no source holds is missing", arguments: [
        "`GoneType`", "`Store.GoneMember`", "`GoneType.load(_:)`", "`GoneType<Store>`", "`any GoneType`", "`GoneType?`",
        "`GoneFromComments`", "`GoneFromText`", "`GoneFromObjC`", "`GoneFromData`", "`GoneFromTests`",
        "`GoneFromExcluded`", "`Old`", "`Store → GoneType`", "`GoneType → Store`",
        "| `GoneType` | adapter |",
    ])
    func missingNameIsFound(guide: String) {
        #expect(Self.missingFromSample(in: guide).count == 1)
    }

    @Test("A name the sources hold, and what claims no name, raise nothing", arguments: [
        "`Store`", "`CVID`", "`ShimReader`", "`Store.load(_:)`", "`Store<CVID>`",
        // A string literal of the code, and names all in capitals.
        "`Authorization`", "`Records.csv`", "`GONE_VARIABLE`", "`MAJOR.MINOR`",
        // A target and a folder, by their path.
        "`Kit`", "`KitTests`", "`Info.plist`",
        // An Apple framework, a file path, a command, generic forms and a plain word.
        "`PDFKit`", "`Sources/GoneType/File.swift`", "`swift test --filter GoneType`", "`<GoneType>.cv.json`",
        "`Gone_<uuid>.json`", "`-GoneArgument`", "`gone(_:)`", "GoneType",
        // Fenced code, and a row of a target that is not built yet.
        "```\n`GoneType`\n```", "| *(future)* `GoneType` | adapter |",
    ])
    func presentNameIsNotMissing(guide: String) {
        #expect(Self.missingFromSample(in: guide).isEmpty)
    }
}
