// MARK: - How sharp a scan is

/// How sure the text recognizer was of a scanned page's words (#167). A page whose letters stand mostly in words the
/// recognizer is unsure of was too blurred, too dark or too skewed to read: its words would come out wrong, so the scan is
/// refused as a whole and the person scans it again, rather than being given a CV read wrong. A page with no word, such as
/// a blank sheet, is not unclear: it is left out.
enum RecognizedPage {
    /// Below this, the recognizer is unsure of a word. Vision gives the lines of a sharp scan 0.35 to 0.75, with at most a
    /// third of a page's letters below 0.6; a scan blurred until its words come out wrong has two thirds below it (#167).
    static let sureFrom = 0.6

    /// More than half of the page's letters stand in words the recognizer is unsure of. A word without a confidence, as
    /// a PDF's text layer gives, counts as sure.
    static func isUnclear(_ page: ExtractedPage) -> Bool {
        var letters = 0
        var unsure = 0
        for word in page.words {
            let count = word.text.count(where: \.isLetter)
            letters += count
            if let confidence = word.confidence, !(confidence >= sureFrom) { unsure += count }
        }
        return 2 * unsure > letters
    }

    /// The words the recognizer is unsure of, for the log.
    static func unsureWords(in pages: [ExtractedPage]) -> Int {
        pages.reduce(0) { $0 + $1.words.count { word in word.confidence.map { !($0 >= sureFrom) } ?? false } }
    }
}
