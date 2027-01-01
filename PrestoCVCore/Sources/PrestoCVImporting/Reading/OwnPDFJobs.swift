/// The jobs without dates in the app's own PDF (#986). The entries of a section are found by their dates, so a job
/// without any left its lines to the job above it, or, first in its section, to the text not imported.
///
/// The bundled designs write a job in three sizes, whatever the scale of the page: its title at 11, 10.8 or 10.5 points,
/// its employer and its description at 10, its place and its dates at 9, or at 10 in Line. Where a whole section keeps
/// to them, each title starts a job. The bold of a title tells nothing: PDFKit gives its short words ("de", "in") as
/// regular. A section with any other size, or with two titles in a row (an employer drawn as the role under it, or a
/// title on two lines), is read by its dates alone, as any CV is, and so is a scan, whose sizes are the heights of its lines.
enum OwnPDFJobs {
    private static let textSize = 10.0
    private static let smallSize = 9.0
    /// How far a ratio of two sizes may be from the designs'.
    private static let tolerance = 0.005
    /// The title of Line, whose section holds no third size to tell it by. Titles of 13 over a text of 12, or of 14
    /// over 13, are common and nearly as far apart, so its ratio must be exact: PDFKit gives a size to a hundredth.
    private static let lineTitleSize = 10.8
    private static let exactTolerance = 0.001

    /// The places in `lines`, a section's, of the jobs without dates, each from its title to its last line. None when
    /// the section is not drawn as the app draws one.
    static func withoutDates(in lines: [EntryReader.Line]) -> [Range<Int>] {
        let sizes = lines.compactMap(\.block.fontSize)
        guard sizes.count == lines.count, !lines.contains(where: \.block.isRecognized), let largest = sizes.max(),
              isDrawnByTheApp(sizes.map { $0 / largest }) else { return [] }
        let titles = lines.indices.filter { matches(sizes[$0] / largest, 1) }
        guard titles.first == 0, zip(titles, titles.dropFirst()).allSatisfy({ $1 - $0 > 1 }) else { return [] }
        let jobs = zip(titles, titles.dropFirst() + [lines.count]).map { $0..<$1 }
        return jobs.filter { job in lines[job].allSatisfy { $0.period == nil } }
    }

    /// The entry of a job without dates: its title, its employer and its place are its head, the rest its description.
    /// Nothing but the look of the page parts it from the jobs beside it, so the person checks it.
    static func draft(of job: ArraySlice<EntryReader.Line>) -> EntryReader.Draft {
        let title = job[job.startIndex].block.fontSize ?? 0
        let isSmall = { (line: EntryReader.Line) in
            let ratio = (line.block.fontSize ?? 0) / title
            return titleSizes.contains { matches(ratio, smallSize / $0) }
        }
        // A line that is only a duration is left out of every entry
        let rest = job.dropFirst().filter { !$0.isDurationOnly }
        let employer = rest.prefix(1).filter { !$0.isBody && !isSmall($0) }
        let place = rest.dropFirst(employer.count).prefix(while: isSmall)
        var draft = EntryReader.Draft()
        draft.head = [job[job.startIndex]] + employer + place
        draft.body = Array(rest.dropFirst(employer.count + place.count))
        draft.boundsUnsure = true
        return draft
    }

    /// Professional and Modern, then Minimal and Compact.
    private static let titleSizes = [11.0, 10.5]

    /// Whether the sizes, as parts of the largest, are those of one design. Titles of 11 over a text of 10 are common,
    /// so there a line of 9 must be among them.
    private static func isDrawnByTheApp(_ ratios: [Double]) -> Bool {
        titleSizes.contains { title in
            ratios.allSatisfy { ratio in [title, textSize, smallSize].contains { matches(ratio, $0 / title) } }
                && (title < 11 || ratios.contains { matches($0, smallSize / title) })
        } || ratios.allSatisfy { ratio in
            [1, textSize / lineTitleSize].contains { abs(ratio - $0) < exactTolerance }
        }
    }

    private static func matches(_ ratio: Double, _ expected: Double) -> Bool { abs(ratio - expected) < tolerance }
}
