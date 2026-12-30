// MARK: - The texts of a file, printed

/// How a text that comes from a file is printed, on a terminal and in the report: nothing in it moves the cursor, turns
/// the reading order, hides itself or is read as Markdown or HTML.
enum PrintedText {
    /// The text with every control, format and other invisible character as its number, `\u{202E}`. The spaces stay.
    static func visible(_ text: String, keeping kept: Set<Unicode.Scalar> = []) -> String {
        var printed = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if isInvisible(scalar), !kept.contains(scalar) {
                printed.append(contentsOf: "\\u{\(String(scalar.value, radix: 16, uppercase: true))}".unicodeScalars)
            } else {
                printed.append(scalar)
            }
        }
        return String(printed)
    }

    private static func isInvisible(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: true
        // The blank of Braille has the look of a space and is none.
        default: scalar.properties.isDefaultIgnorableCodePoint || scalar == "\u{2800}"
        }
    }

    // MARK: In Markdown

    /// A code span, where Markdown reads neither its own signs nor an entity: its marks are one more than any run of
    /// them in the text, so the text does not end it.
    static func code(_ text: String) -> String {
        let shown = visible(text), marks = marks(around: shown, atLeast: 1)
        let space = shown.isEmpty || shown.hasPrefix("`") || shown.hasSuffix("`") ? " " : ""
        return marks + space + shown + space + marks
    }

    /// A fenced block, with the lines and tabs of the text, which the text does not end either.
    static func block(_ text: String) -> String {
        // `\r\n` is one character of a `String`.
        let lines = String(text.map { $0 == "\r\n" ? "\n" : $0 })
        let shown = visible(lines, keeping: ["\n", "\t"]), marks = marks(around: shown, atLeast: 3)
        return "\(marks)text\n\(shown)\(shown.hasSuffix("\n") ? "" : "\n")\(marks)"
    }

    private static func marks(around text: String, atLeast fewest: Int) -> String {
        let longest = text.split(whereSeparator: { $0 != "`" }).map(\.count).max() ?? 0
        return String(repeating: "`", count: max(fewest, longest + 1))
    }
}
