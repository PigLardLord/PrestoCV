import Testing
import Foundation

// MARK: - The accent marks what acts

/// Teal marks only what acts (#643, HIG: Color): a person learns that the accent can be tapped, so a picture, a check
/// or a word drawn in it that does nothing reads as a control. The rule reads every colour the code of the new stack
/// gives a view (`foregroundStyle`, `foregroundColor`, `fill`, `stroke`, `strokeBorder`, `background`) and lets the
/// accent (`.tint`, `Color.accentColor`) in only where it marks a control that acts. A control's own tint (`.tint(...)`,
/// a filled button) is not a colour the code gives a view, and the system draws it as what it is.
///
/// The check reads the code of the files, not their comments or the text of their strings (`SwiftCode`).
@Suite("The accent - teal marks only what acts")
struct AccentOnActionsTests {

    // MARK: - The rule

    private static let folder = "PrestoCVNext/"

    /// The start of a call that gives a view a colour.
    private static let colourCall = try! NSRegularExpression(
        pattern: #"\.(foregroundStyle|foregroundColor|fill|stroke|strokeBorder|background)\("#
    )

    /// A colour in the arguments of such a call that is the accent: the tint as a style, or the accent colour by name.
    private static let accent = try! NSRegularExpression(pattern: #"\.tint\b|accentColor"#)

    /// Where the accent marks a control that acts: a file, and what it marks. Each entry covers every hit of its file, so
    /// a new one in that file needs a new look at the entry.
    private static let allowed: [String: String] = [
        "PrestoCVNext/DesignSystem/CopyRow.swift":
            "the words under a phrase that say what a tap does, on the row that copies it",
        "PrestoCVNext/DesignSystem/LookCard.swift":
            "the ring and the check of the chosen design, colour or fonts, on the card that chooses it",
        "PrestoCVNext/DesignSystem/Motion.swift":
            "the light behind a field that takes the focus, as the person's tap led to it",
        "PrestoCVNext/DesignSystem/QuickPick.swift":
            "the tick and the ring of a chosen quick answer, on the button that chooses it",
        "PrestoCVNext/DesignSystem/TickRow.swift":
            "the tick of the chosen row, on the row that chooses it",
    ]

    /// The lines of `source` where a call that gives a view a colour starts and the accent is among its arguments, from
    /// the opening parenthesis to the one that closes it, over as many lines as the call takes, counted from 1.
    static func problems(in source: String) -> [Int] {
        let text = SwiftCode(source).skeleton.joined(separator: "\n")
        let whole = NSRange(text.startIndex..., in: text)
        return colourCall.matches(in: text, range: whole).compactMap { call in
            guard let open = Range(call.range, in: text)?.upperBound else { return nil }
            let arguments = SwiftCode.arguments(of: text, from: open)
            guard accent.firstMatch(in: arguments, range: NSRange(arguments.startIndex..., in: arguments)) != nil else {
                return nil
            }
            return text[..<open].filter { $0 == "\n" }.count + 1
        }
    }

    private static func swiftFiles() throws -> [String] {
        try Repository.presentFiles().filter { $0.hasPrefix(folder) && $0.hasSuffix(".swift") }
    }

    // MARK: - Tests

    @Test("the check reads the code of the new stack, so that a wrong folder does not pass it")
    func checkReadsTheNewStack() throws {
        let files = try Self.swiftFiles()

        #expect(files.count >= 40, "Only \(files.count) Swift files under \(Self.folder)")
        #expect(files.contains("PrestoCVNext/Features/FirstRun/FirstRunView.swift"))
    }

    @Test("the accent is found in each way the code gives it to a view, and not in a comment or on a control's tint")
    func accentIsFound() {
        let source = """
            Image(systemName: "doc.text")
                .foregroundStyle(.tint)
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .tint)
            Text("Change").foregroundColor(.accentColor)
            RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 2)
            Circle().fill(Color.accentColor)
            // Image(systemName: "star").foregroundStyle(.tint)
            Button("Delete") { }.tint(.accentColor)
            Image(systemName: "doc.text").foregroundStyle(.secondary)
            """

        #expect(Self.problems(in: source) == [2, 3, 4, 5, 6])
    }

    @Test("the accent is found after a call inside the arguments, and in a call split over lines")
    func accentIsFoundPastTheFirstParenthesis() {
        let source = """
            Image(systemName: "star").foregroundStyle(Color("Brand"), .tint)
            Image(systemName: "star")
                .foregroundStyle(
                    Color("Brand"),
                    .tint
                )
            Circle().fill(Color(red: 0.1, green: 0.2, blue: 0.3).opacity(0.5).mix(with: Color.accentColor, by: 0.5))
            Image(systemName: "star").foregroundStyle(Color("Brand"), .secondary)
            Image(systemName: "star")
                .foregroundStyle(
                    Color("Brand"),
                    .secondary
                )
            Button("Delete") { }
                .tint(.accentColor)
                .background(Color("Plain"))
            Text("a .tint in a string").foregroundStyle(.primary)
            """

        #expect(Self.problems(in: source) == [1, 3, 7])
    }

    @Test("every file allowed the accent still gives it, so that an entry does not outlive its code")
    func allowedFilesStillUseIt() throws {
        for path in Self.allowed.keys.sorted() {
            #expect(!Self.problems(in: try Repository.text(path)).isEmpty, "\(path) no longer gives a view the accent")
        }
    }

    @Test("no view of the new stack is drawn in the accent unless it marks a control that acts")
    func accentOnlyOnActions() throws {
        var found: [String] = []
        for path in try Self.swiftFiles() where Self.allowed[path] == nil {
            found += Self.problems(in: try Repository.text(path)).map { "\(path):\($0)" }
        }

        #expect(
            found.isEmpty,
            "Teal is the colour of what acts: a picture, a check or a word that does nothing takes .secondary or .primary: \(found)"
        )
    }
}
