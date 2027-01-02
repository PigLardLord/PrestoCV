/// What the readers of the app's own PDFs share: the sizes, in points, that the bundled designs draw a CV in
/// (`OwnPDFHead`, `OwnPDFJobs`). A page may be drawn at any scale, so only the ratio of two sizes tells a design.
enum OwnPDFSizes {
    /// The text of every bundled design, its contacts and dates too in Line.
    static let text = 10.0
    /// The title of a job or a study in Line.
    static let lineEntryTitle = 10.8
    /// How far a ratio of two sizes may be from a design's: PDFKit gives each to a hundredth of a point.
    static let tolerance = 0.005

    /// Whether `ratio`, of two sizes of a page, is `expected`, of two of a design's.
    static func matches(_ ratio: Double, _ expected: Double, within tolerance: Double = tolerance) -> Bool {
        abs(ratio - expected) < tolerance
    }
}
