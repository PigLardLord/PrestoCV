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

    /// A colour given to a view that is the accent: the tint as a style, or the accent colour by name.
    private static let accent = try! NSRegularExpression(
        pattern: #"\.(foregroundStyle|foregroundColor|fill|stroke|strokeBorder|background)\([^)\n]*(\.tint\b|accentColor)"#
    )

    /// Where the accent marks a control that acts: a file, and what it marks. Each entry covers every hit of its file, so
    /// a new one in that file needs a new look at the entry.
    private static let allowed: [String: String] = [
        "PrestoCVNext/Features/Export/LookLine.swift":
            "\"Change\" on the line that names the look, which opens the look picker",
        "PrestoCVNext/Features/Export/LookItemButton.swift":
            "the ring and the check of the chosen design, font or colour, on the button that chooses it",
        "PrestoCVNext/Features/Settings/DiagnosticsView.swift":
            "the check of the chosen run, on the row that chooses it",
    ]

    /// The lines of `source` that give a view the accent, counted from 1.
    static func problems(in source: String) -> [Int] {
        SwiftCode(source).skeleton.enumerated().compactMap { index, line in
            accent.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) == nil ? nil : index + 1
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
