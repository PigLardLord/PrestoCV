import Testing
import Foundation

// MARK: - No keyboard focus of a piece's own

/// The pieces a form's rows are built from, the components and the platform shims, declare no keyboard focus of their
/// own (#945). A field that declared one (`@FocusState`), even without using it, was drawn again in a loop when its
/// page opened right after the app's start, and the app stood still for as long as the loop went on: two to four
/// seconds on a quiet machine, over a minute on a busy one. Without the declaration the loop did not come. Why the
/// declaration brings it is not known: the framework's code is not public.
///
/// A piece takes the form's focus instead (`FieldFocus`), which its screen declares once, and a tap beside a field's
/// text reaches the text input with `TextInputReach`. VoiceOver's focus (`@AccessibilityFocusState`) is not the
/// keyboard's, and the check does not read it. The check reads the code of the files, not their comments or the text of
/// their strings (`SwiftCode`).
@Suite("Focus state - a piece of a form's rows declares no keyboard focus of its own")
struct FieldFocusStateTests {

    // MARK: - The rule

    private static let folders = ["PrestoCVNext/DesignSystem/", "PrestoCVNext/Platform/"]

    /// A keyboard focus declared with the property wrapper, written with its module or without. A focus handed in
    /// (`FocusState<Field?>.Binding`) is not a declaration, nor is a wrapper whose name only starts with the same
    /// words.
    private static let declaration = try! NSRegularExpression(pattern: #"@(?:SwiftUI\.)?FocusState\b"#)

    /// The lines of `source` that declare a keyboard focus, counted from 1
    static func problems(in source: String) -> [Int] {
        SwiftCode(source).skeletonLines(matching: declaration).map { $0 + 1 }
    }

    private static func swiftFiles() throws -> [String] {
        try Repository.presentFiles().filter { path in
            path.hasSuffix(".swift") && folders.contains { path.hasPrefix($0) }
        }
    }

    // MARK: - Tests

    @Test("the check reads the components and the platform shims, so that a wrong folder does not pass it")
    func checkReadsThePieces() throws {
        let files = try Self.swiftFiles()

        #expect(files.count >= 80, "Only \(files.count) Swift files under \(Self.folders)")
        #expect(files.contains("PrestoCVNext/DesignSystem/LabeledField.swift"))
        #expect(files.contains("PrestoCVNext/DesignSystem/ParagraphField.swift"))
        #expect(files.contains("PrestoCVNext/Platform/TextInputReach.swift"))
    }

    @Test("no component and no platform shim declares a keyboard focus of its own")
    func noFocusOfItsOwn() throws {
        var found: [String] = []
        for path in try Self.swiftFiles() {
            found += Self.problems(in: try Repository.text(path)).map { "\(path):\($0)" }
        }

        #expect(found.isEmpty, """
            A field with a keyboard focus of its own is drawn again in a loop when its page opens right after the \
            app's start (#945): take the form's focus (FieldFocus), and reach the text input with TextInputReach: \
            \(found)
            """)
    }

    // MARK: - The check itself

    @Test("the check finds a keyboard focus declared with the wrapper", arguments: [
        "@FocusState private var isTyping: Bool",
        "    @FocusState private var isTyping: Bool",
        "@FocusState var focus: Field?",
        "@SwiftUI.FocusState private var isTyping: Bool",
        "@State private var text = \"\"; @FocusState private var isTyping: Bool",
    ])
    func findsADeclaration(source: String) {
        #expect(Self.problems(in: source) == [1], "\(source)")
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

        #expect(Self.problems(in: source) == [3])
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

        #expect(Self.problems(in: source).isEmpty, "\(Self.problems(in: source))")
    }
}
