import Testing
import Foundation

// MARK: - Only the screen of a form declares a keyboard focus

/// A keyboard focus (`@FocusState`) is declared by the screen of a form, once for the form, and by no other code of
/// the app (#945): not by a component, a platform shim, a row or another piece of a screen. A field that declared one,
/// even without using it, was drawn again in a loop when its page opened right after the app's start, and the app
/// stood still for as long as the loop went on: two to four seconds on a quiet machine, over a minute on a busy one.
/// Without the declaration the loop did not come. Why the declaration brings it is not known: the framework's code is
/// not public.
///
/// A piece of a form takes the focus of its screen instead (`FieldFocus`), and a tap beside a field's text reaches the
/// text input with `TextInputReach`. VoiceOver's focus (`@AccessibilityFocusState`) is not the keyboard's, and the
/// check does not read it. The check reads the code of the files, not their comments or the text of their strings
/// (`SwiftCode`).
@Suite("Focus state - only the screen of a form declares a keyboard focus")
struct FieldFocusStateTests {

    // MARK: - The rule

    private static let folder = "PrestoCVNext/"

    /// The screens that hold a form, each with the number of keyboard focuses it declares: the editor has one for the
    /// details of the CV and one for its rows. A new screen with a form of its own joins the list.
    static let screens = [
        "PrestoCVNext/Features/Coach/CoachChatView.swift": 1,
        "PrestoCVNext/Features/Coach/TradeSearchView.swift": 1,
        "PrestoCVNext/Features/Editor/ChipSheet.swift": 1,
        "PrestoCVNext/Features/Editor/DetailsPage.swift": 1,
        "PrestoCVNext/Features/Editor/EditorView.swift": 2,
        "PrestoCVNext/Features/Editor/EntryPage.swift": 1,
        "PrestoCVNext/Features/Editor/CorrectionsPageView.swift": 1,
        "PrestoCVNext/Features/Editor/ProposedProfilePageView.swift": 1,
        "PrestoCVNext/Features/Editor/ReadyLinesPageView.swift": 1,
        "PrestoCVNext/Features/Import/ImportView.swift": 1,
    ]

    /// A keyboard focus declared with the property wrapper, written with its module or without. A focus handed in
    /// (`FocusState<Field?>.Binding`) is not a declaration, nor is a wrapper whose name only starts with the same
    /// words.
    private static let declaration = try! NSRegularExpression(pattern: #"@(?:SwiftUI\.)?FocusState\b"#)

    /// The lines of `source` that declare a keyboard focus, counted from 1
    static func declarations(in source: String) -> [Int] {
        SwiftCode(source).skeletonLines(matching: declaration).map { $0 + 1 }
    }

    /// What is wrong with the keyboard focuses `declared`, the lines of each file that declares one, when only the
    /// `screens` may declare them: each one in a file that is no listed screen, and each listed screen that declares
    /// another number than its own.
    static func problems(declared: [String: [Int]], screens: [String: Int]) -> [String] {
        var problems: [String] = []
        for (path, lines) in declared.sorted(by: { $0.key < $1.key }) where screens[path] == nil {
            problems += lines.map { "\(path):\($0) declares a keyboard focus and is not the screen of a form" }
        }
        for (path, listed) in screens.sorted(by: { $0.key < $1.key }) {
            let found = declared[path, default: []].count
            if found != listed {
                problems.append("\(path) declares \(found) keyboard focuses, not the \(listed) listed")
            }
        }
        return problems
    }

    private static func swiftFiles() throws -> [String] {
        try Repository.presentFiles().filter { $0.hasSuffix(".swift") && $0.hasPrefix(folder) }
    }

    // MARK: - Tests

    @Test("the check reads the app's components, shims and screens, so that a wrong folder does not pass it")
    func checkReadsTheApp() throws {
        let files = try Self.swiftFiles()

        #expect(files.count >= 150, "Only \(files.count) Swift files under \(Self.folder)")
        #expect(files.contains("PrestoCVNext/DesignSystem/LabeledField.swift"))
        #expect(files.contains("PrestoCVNext/DesignSystem/ParagraphField.swift"))
        #expect(files.contains("PrestoCVNext/Platform/TextInputReach.swift"))
        #expect(files.contains("PrestoCVNext/Features/Editor/RowsSection.swift"))
        #expect(files.contains("PrestoCVNext/Features/Editor/DateFields.swift"))
    }

    @Test("only the screen of a form declares a keyboard focus, as many as the form has")
    func onlyAScreenDeclaresAFocus() throws {
        var declared: [String: [Int]] = [:]
        for path in try Self.swiftFiles() {
            let lines = Self.declarations(in: try Repository.text(path))
            if !lines.isEmpty {
                declared[path] = lines
            }
        }
        let found = Self.problems(declared: declared, screens: Self.screens)

        #expect(found.isEmpty, """
            A field or a row with a keyboard focus of its own is drawn again in a loop when its page opens right \
            after the app's start (#945). A piece of a form takes the focus of its screen (FieldFocus), and a tap \
            beside a field's text reaches the text input with TextInputReach; a new screen with a form of its own \
            joins the screens of this check: \(found)
            """)
    }

    // MARK: - The check itself

    @Test("the check names each focus declared outside the screen of a form, by its file and line")
    func namesAFocusOutsideAScreen() {
        let found = Self.problems(
            declared: ["A/Row.swift": [12, 30], "A/Field.swift": [4], "A/Screen.swift": [7]],
            screens: ["A/Screen.swift": 1])

        #expect(found == [
            "A/Field.swift:4 declares a keyboard focus and is not the screen of a form",
            "A/Row.swift:12 declares a keyboard focus and is not the screen of a form",
            "A/Row.swift:30 declares a keyboard focus and is not the screen of a form",
        ])
    }

    @Test("the check names a listed screen that declares more focuses than its own, fewer, or none")
    func namesAScreenThatDeclaresAnotherNumber() {
        let found = Self.problems(
            declared: ["A/One.swift": [3, 4], "A/Two.swift": [9], "A/Right.swift": [5, 6]],
            screens: ["A/One.swift": 1, "A/Two.swift": 2, "A/Gone.swift": 1, "A/Right.swift": 2])

        #expect(found == [
            "A/Gone.swift declares 0 keyboard focuses, not the 1 listed",
            "A/One.swift declares 2 keyboard focuses, not the 1 listed",
            "A/Two.swift declares 1 keyboard focuses, not the 2 listed",
        ])
    }

    @Test("the check finds a keyboard focus declared with the wrapper", arguments: [
        "@FocusState private var isTyping: Bool",
        "    @FocusState private var isTyping: Bool",
        "@FocusState var focus: Field?",
        "@SwiftUI.FocusState private var isTyping: Bool",
        "@State private var text = \"\"; @FocusState private var isTyping: Bool",
    ])
    func findsADeclaration(source: String) {
        #expect(Self.declarations(in: source) == [1], "\(source)")
    }

    @Test("the check finds a declaration whose attribute stands on a line of its own, on that line")
    func findsASplitDeclaration() {
        let source = """
        struct Field: View {
            @Binding var text: String
            @FocusState
            private var isTyping: Bool
        }
        """

        #expect(Self.declarations(in: source) == [3])
    }

    @Test("the check does not mind a focus handed in, VoiceOver's focus, a comment, a string or another wrapper")
    func ignoresWhatIsNotADeclaration() {
        let source = """
        // @FocusState private var isTyping: Bool
        /* @FocusState private var isTyping: Bool */
        /// A field with a `@FocusState` of its own is drawn again in a loop.
        let keyboard: FocusState<Field?>.Binding
        func focusingOnTap<Focus: Hashable>(_ focus: FocusState<Focus?>.Binding, as name: Focus) -> some View {
        @AccessibilityFocusState private var focused: Bool
        @SwiftUI.AccessibilityFocusState private var focused: Bool
        @FocusStateful private var isTyping: Bool
        @FocusedValue(\\.field) private var field
        let words = "@FocusState private var isTyping: Bool"
        .focused(focus.keyboard, equals: name)
        """

        #expect(Self.declarations(in: source).isEmpty, "\(Self.declarations(in: source))")
    }
}
