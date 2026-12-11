// MARK: - How sure the recognizer was

/// How sure the text recognizer was of a scanned page's words (#167), for the log that support reads. It refuses nothing:
/// Vision's confidence does not follow how sharp a scan is (#677). On a Mac, the words of sharp and blurred scans alike
/// stand mostly between 0.4 and 0.8, around 0.6, and on a phone a sharp CV falls below it; the words read go to the
/// review, where the person checks them.
enum RecognizedPage {
    /// Below this, the log counts a word as one the recognizer is unsure of: about the middle of what Vision gives.
    static let sureFrom = 0.6

    /// The words the recognizer is unsure of, for the log. A word without a confidence, as a PDF's text layer gives,
    /// counts as sure.
    static func unsureWords(in pages: [ExtractedPage]) -> Int {
        pages.reduce(0) { $0 + $1.words.count { word in word.confidence.map { !($0 >= sureFrom) } ?? false } }
    }
}
