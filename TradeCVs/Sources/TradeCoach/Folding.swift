// MARK: - Text compared ignoring case and accents

/// Folds a text for comparisons that ignore case and accents, with the standard library alone: Foundation's
/// `folding(options:locale:)` needs the full Foundation, which a pure target avoids (R18).
enum Folding {
    /// The text in lower case, each Latin letter with a diacritic replaced by its base letter ("É" and "e" followed by
    /// a combining acute both give "e"), and every combining mark dropped. Other characters are kept as they are, so
    /// "ß", "æ" and letters of other scripts stay themselves.
    static func folded(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.lowercased().unicodeScalars where scalar.properties.generalCategory != .nonspacingMark {
            scalars.append(baseLetter(of: scalar) ?? scalar)
        }
        return String(scalars)
    }

    /// The words of a text once folded: the runs of letters and digits, so that a space, a slash, a hyphen or an
    /// apostrophe ends a word.
    static func words(_ text: String) -> [Substring] {
        let folded = folded(text)
        return folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
    }

    /// The base letter of a small Latin letter with a diacritic, read from its Unicode name: "LATIN SMALL LETTER E WITH
    /// ACUTE" gives "e". Nil for any other scalar.
    private static func baseLetter(of scalar: Unicode.Scalar) -> Unicode.Scalar? {
        guard !scalar.isASCII, let name = scalar.properties.name, name.hasPrefix("LATIN SMALL LETTER ") else { return nil }
        let parts = name.dropFirst("LATIN SMALL LETTER ".count).split(separator: " ")
        guard parts.count >= 3, parts[1] == "WITH", parts[0].count == 1,
              let letter = parts[0].lowercased().unicodeScalars.first, letter.isASCII else { return nil }
        return letter
    }
}
