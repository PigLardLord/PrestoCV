import Testing
import Foundation

// MARK: - Every piece of the look has a user

/// Every role, token, enum case, modifier and component that `PrestoCVNext/DesignSystem` declares has a user in the app
/// (ADR 0044, point 6): a piece lands with its first user and leaves with its last one. A test, a document, a preview and a line inside
/// `#if DEBUG` are not users. Not collected, a stated limit: an initialiser, a method and a property of a component.
@Suite("The look - every piece of the design system has a user")
struct FirstUserTests {

    @Test("The check reads the names of the folder: types, cases, roles, tokens, statics and modifiers")
    func checkReadsTheFolder() throws {
        let names = FolderNames(try LookSources.repository()).names

        let kinds = Set(names.map(\.kind))
        #expect(names.count >= 80, "Only \(names.count) names")
        #expect(kinds == [.type, .fontRole, .colourRole, .token, .staticMember, .modifier, .enumCase], "\(kinds)")
        #expect(names.contains { $0.name == "ButtonEmphasis.destructive" && $0.kind == .enumCase })
        #expect(names.contains { $0.name == "lead" && $0.kind == .fontRole })
        #expect(names.contains { $0.name == "action" && $0.owner == "ButtonBorderShape" })
    }

    @Test("Every name the folder declares has a user outside tests, previews and Debug-only lines")
    func everyNameHasAUser() throws {
        for name in FolderNames(try LookSources.repository()).unused() {
            Issue.record(Comment(rawValue: "`\(name.name)` (`\(name.path):\(name.line)`) has no user in the app. A role or a component lands "
                                 + "with its first user (ADR 0044, point 6), and leaves with its last one. A test, a preview or a Debug-only line is not a user."))
        }
    }

    @Test("The rule reports a name with no user and passes a name with one", arguments: PlantedFirstUser.samples)
    func plantedSamples(sample: PlantedFirstUser) throws {
        let names = FolderNames(try sample.sources(from: try LookSources.repository()))

        let found = names.names.filter { $0.name == sample.name && $0.kind == sample.kind }
        try #require(!found.isEmpty, "The rule collects no \(sample.kind) `\(sample.name)`")
        let unused = names.unused().contains { $0.name == sample.name && $0.kind == sample.kind }
        #expect(unused == sample.hasNoUser, "\(sample.what): the rule says \(unused ? "no user" : "live")")
    }
}

// MARK: - The planted samples

/// A sample of SPEC.md: files planted over the repository (or appended to a file of it, or a file of it with one text
/// replaced), and the name the rule reads.
struct PlantedFirstUser: Sendable, CustomStringConvertible {
    let what: String
    let files: [String: String]
    let appended: [String: String]
    /// A file of the repository -> the text it holds, and the text that takes its place
    let replaced: [String: [String]]
    let name: String
    let kind: FolderName.Kind
    let hasNoUser: Bool

    init(_ what: String, _ files: [String: String], appended: [String: String] = [:],
         replaced: [String: [String]] = [:], name: String, _ kind: FolderName.Kind, hasNoUser: Bool) {
        self.what = what
        self.files = files
        self.appended = appended
        self.replaced = replaced
        self.name = name
        self.kind = kind
        self.hasNoUser = hasNoUser
    }

    var description: String { what }

    func sources(from repository: LookSources) throws -> LookSources {
        var planted = files
        for (path, text) in appended { planted[path] = (repository.file(path)?.source ?? "") + text }
        for (path, texts) in replaced {
            let source = try #require(repository.file(path)?.source, "\(path) is not in the repository")
            try #require(texts.count == 2 && source.contains(texts[0]), "\(path) does not hold \(texts.first ?? "")")
            planted[path] = source.replacingOccurrences(of: texts[0], with: texts[1])
        }
        return repository.planting(planted)
    }

    private static let folder = LookSources.folder
    private static let screen = "PrestoCVNext/Features/Planted.swift"
    private static let mood = "enum Mood {\n    case fine\n    case bad\n}\nstruct MoodLine: View {\n    init(mood: Mood) {}\n    var body: some View { Text(\"a\") }\n}"

    private static let pieces = #"""
        enum Pieces {
            case fieldsInARow
            case other
        }
        struct Side: View {
            init(_ pieces: Pieces) {}
            var body: some View { Text("a") }
        }
        """#
    private static let settings = "PrestoCVNext/Features/Settings/SettingsView.swift"

    static let samples: [PlantedFirstUser] = [
        PlantedFirstUser("a font role whose only text is `.orphan` outside a font( call",
                         [folder + "Typography.swift": "extension Font {\n    static var lead: Font { .headline }\n    static var orphan: Font { .body }\n}",
                          screen: "let x = model.orphan\nlet y = [.orphan]"],
                         name: "orphan", .fontRole, hasNoUser: true),
        PlantedFirstUser("a colour role used only inside #if DEBUG",
                         [folder + "Colours.swift": "extension ShapeStyle where Self == Color {\n    static var debugOnly: Color { .primary }\n}",
                          screen: "#if DEBUG\nText(\"a\").foregroundStyle(.debugOnly)\n#endif"],
                         name: "debugOnly", .colourRole, hasNoUser: true),
        PlantedFirstUser("a colour role used only inside a #Preview block with no #if DEBUG around it",
                         [folder + "Colours.swift": "extension ShapeStyle where Self == Color {\n    static var shown: Color { .primary }\n}",
                          screen: "#Preview {\n    Text(\"a\").foregroundStyle(.shown)\n}"],
                         name: "shown", .colourRole, hasNoUser: true),
        PlantedFirstUser("a token used only by its own declaration", [folder + "Planted.swift": ""],
                         appended: [folder + "Tokens.swift": "\nenum Lonely {\n    static let gap: CGFloat = 3\n}\n"],
                         name: "Lonely.gap", .token, hasNoUser: true),
        PlantedFirstUser("a case `add` when a screen holds `.add` as a member of another type",
                         [folder + "Planted.swift": "enum Mark: CaseIterable {\n    case add\n    case other\n}\nstruct MarkView: View {\n    init(mark: Mark) {}\n}",
                          screen: "let a = section.words.add\nMarkView(mark: .other)"],
                         name: "Mark.add", .enumCase, hasNoUser: true),
        PlantedFirstUser("a type named only in a comment and in a string",
                         [folder + "Planted.swift": "struct Ghost: View {\n    var body: some View { Text(\"a\") }\n}",
                          screen: "// Ghost()\nlet s = \"Ghost\""],
                         name: "Ghost", .type, hasNoUser: true),
        PlantedFirstUser("a modifier whose only text is a local function of a screen and its call with no dot",
                         [folder + "Planted.swift": "extension View {\n    func tidy() -> some View { self }\n}",
                          screen: "func tidy() {}\nfunc go() { tidy() }"],
                         name: "tidy()", .modifier, hasNoUser: true),
        PlantedFirstUser("a public type used only by a private type of the folder that nothing uses",
                         [folder + "Planted.swift": "struct Held: Equatable {}\nprivate struct Holder: View {\n    let held: Held\n    var body: some View { Text(\"a\") }\n}",
                          screen: "Text(\"a\")"],
                         name: "Held", .type, hasNoUser: true),
        PlantedFirstUser("a case used only in a preview that is not inside #if DEBUG",
                         [folder + "Planted.swift": mood, screen: "MoodLine(mood: .fine)\n#Preview {\n    MoodLine(mood: .bad)\n}"],
                         name: "Mood.bad", .enumCase, hasNoUser: true),
        PlantedFirstUser("a type whose only text in a screen is a type of the screen with a longer name",
                         [folder + "Planted.swift": "struct Stamp: View {\n    var body: some View { Text(\"a\") }\n}",
                          screen: "struct StampList: View {}\nlet c = StampList()"],
                         name: "Stamp", .type, hasNoUser: true),
        PlantedFirstUser("a role used by a component that a screen uses",
                         [folder + "Typography.swift": "extension Font {\n    static var inner: Font { .body }\n}",
                          folder + "Planted.swift": "struct Shown: View {\n    var body: some View { Text(\"a\").font(.inner) }\n}",
                          screen: "Shown()"],
                         name: "inner", .fontRole, hasNoUser: false),
        PlantedFirstUser("LookTile.usualSizeMinimumWidth, used by minimumWidth(at:) in the same enum", [:],
                         name: "LookTile.usualSizeMinimumWidth", .token, hasNoUser: false),
        PlantedFirstUser("ButtonEmphasis.destructive, used through ActionEmphasisLook.swift", [:],
                         name: "ButtonEmphasis.destructive", .enumCase, hasNoUser: false),
        PlantedFirstUser("ReadableMargins, used only by a private type that a modifier of its file uses", [:],
                         name: "ReadableMargins", .type, hasNoUser: false),
        PlantedFirstUser("a case used only as one of the two results of a choice after its label",
                         [folder + "Planted.swift": mood, screen: "MoodLine(mood: failed ? .bad : .fine)"],
                         name: "Mood.bad", .enumCase, hasNoUser: false),
        PlantedFirstUser("a case used only as the default of an initialiser that a screen calls",
                         [folder + "Planted.swift": mood.replacingOccurrences(of: "init(mood: Mood)", with: "init(mood: Mood = .bad)"),
                          screen: "MoodLine()"],
                         name: "Mood.bad", .enumCase, hasNoUser: false),
        PlantedFirstUser("a case used only as one of the two results of a choice after an opening bracket",
                         [folder + "Planted.swift": mood.replacingOccurrences(of: "init(mood: Mood)", with: "init(_ mood: Mood)"),
                          screen: "MoodLine(big ? .fine : .bad)"],
                         name: "Mood.bad", .enumCase, hasNoUser: false),
        PlantedFirstUser("a case used only in a constant typed with the enum",
                         [folder + "Planted.swift": mood, screen: "let mood: Mood = .bad\nMoodLine(mood: mood)"],
                         name: "Mood.bad", .enumCase, hasNoUser: false),
        PlantedFirstUser("a modifier of the folder that starts the body of another modifier of the folder, with no dot",
                         [folder + "Planted.swift": "extension View {\n    func tidy() -> some View { self }\n    func neat() -> some View {\n        tidy()\n    }\n}",
                          screen: "Text(\"a\").neat()"],
                         name: "tidy()", .modifier, hasNoUser: false),
        PlantedFirstUser("a case `fieldsInARow` whose only text is `section.fieldsInARow` in a screen",
                         [folder + "Planted.swift": pieces, screen: "let f = section.fieldsInARow\nSide(.other)"],
                         name: "Pieces.fieldsInARow", .enumCase, hasNoUser: true),
        PlantedFirstUser("a case `close` of `SheetBarButton` whose only text is `.close` after a label of another type",
                         [:], replaced: [settings: ["button: .close", "role: .close"]],
                         name: "SheetBarButton.close", .enumCase, hasNoUser: true),
    ]
}
