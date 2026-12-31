// MARK: - Jobs under the summary

/// The jobs of a CV whose heading over them is missing (#688): a scan whose recognizer read no word of it, or a heading the
/// vocabulary does not know and the text does not mark. The lines of the jobs then come right after the summary, in its
/// section. Where an entry's shape begins after the summary's own sentences, the summary ends and a section of jobs
/// without a heading opens, each of its jobs to be checked: a job wrongly opened shows and is put right in a moment, a job
/// folded into the summary is lost to the person.
///
/// The cases, in order; the first entry that passes them all ends the summary:
/// 1. The CV has no section of jobs that holds a line: where it has one, the dated lines of its summary are the
///    summary's. A heading of jobs over nothing holds no job, and its word is text not imported (#689).
/// 2. The entry's dates are a range ("2019 – oggi", "since 2019", "– present"), stated where an entry states them, on a
///    line that is neither a bullet nor a sentence. A single date (an award, a course) is none.
/// 3. The summary keeps a line of its own, a sentence or a bullet: the jobs start after the last one before the dates.
/// 4. On one side of the dates, the entry's lines name a role or an employer by their words: the undated lines just
///    before them, or just after them where the dates come first; or the dated line names one in parts a separator
///    parts ("Data Analyst | Example Ltd | June 2021 – Present").
/// 5. Nothing on that side, nor the dated line, reads as a study: a school, or a degree that is no role. Each side is
///    read on its own, as the other holds the lines of the entry before or the head of the next: a study whose heading
///    is missing too, before the job or after it, does not keep the job in the summary.
enum JobsUnderTheSummary {

    /// The sections, where a summary holds jobs after its own sentences, with those lines in a section of jobs of their
    /// own that has no heading.
    /// - Throws: `LimitReached` with its steps when looking at the summaries' lines would pass the budget of `work`, and
    ///   `CancellationError` once the task is cancelled.
    static func split(_ sections: [Section], in document: SourceDocument, work: inout AnalysisWork) throws -> [Section] {
        guard !sections.contains(where: { $0.kind == .experience && !$0.blocks.isEmpty }) else { return sections }
        var split: [Section] = []
        for section in sections {
            guard section.kind == .summary else {
                split.append(section)
                continue
            }
            guard let start = try jobsStart(in: section, document: document, work: &work) else {
                split.append(section)
                continue
            }
            var summary = section
            summary.blocks = Array(section.blocks[..<start])
            split.append(summary)
            split.append(Section(
                kind: .experience, heading: nil, blocks: Array(section.blocks[start...]), languages: [], isUnderTheSummary: true
            ))
        }
        return split
    }

    /// The index of the block of the section where its jobs start, if it holds any after its own sentences. Each line
    /// is read once, and looked at once more beside the dates before it and after it: each reading and each look counts
    /// as it is made (R8).
    private static func jobsStart(
        in section: Section, document: SourceDocument, work: inout AnalysisWork
    ) throws -> Int? {
        let lines = try section.blocks.map { try line(of: $0, in: section, document: document, work: &work) }
        var hasOwnLine = false
        var runStart = 0
        var afterLastDates = 0
        for (index, line) in lines.enumerated() {
            if line.isBody {
                hasOwnLine = true
                runStart = index + 1
                continue
            }
            guard let period = line.period else { continue }
            defer { afterLastDates = index + 1 }
            guard hasOwnLine, period.value.end != nil else { continue }
            let before = lines[max(runStart, afterLastDates)..<index]
            let after = lines[(index + 1)...].prefix { !$0.isBody && $0.period == nil }
            try work.count(before.count + 1 + after.count)
            let holdsItsEntry = holdsItsEntry(line, in: document)
            let opens = [Array(before), Array(after)].contains { side in
                let head = side.map { text(of: $0) }
                return (holdsItsEntry || head.contains(where: namesARoleOrAnEmployer))
                    && !(head + [text(of: line)]).contains(where: namesAStudy)
            }
            if opens { return runStart }
        }
        return nil
    }

    private static func line(
        of block: SourceBlock, in section: Section, document: SourceDocument, work: inout AnalysisWork
    ) throws -> EntryReader.Line {
        try work.count(1)
        return EntryReader.line(block, cells: section.cells(of: block, in: document))
    }

    private static func text(of line: EntryReader.Line) -> String {
        line.cells.map(\.text).joined(separator: " | ")
    }

    private static func namesARoleOrAnEmployer(_ text: String) -> Bool {
        EntryVocabulary.isRole(text) || EntryVocabulary.isOrganisation(text)
    }

    /// A school, or a degree that is no role ("Ausbildung zum Elektroniker" is both).
    private static func namesAStudy(_ text: String) -> Bool {
        EntryVocabulary.isSchool(text) || (EntryVocabulary.isDegree(text) && !EntryVocabulary.isRole(text))
    }

    /// Whether the dated line holds its entry: beside its dates, two parts or more that a separator parts, one of them a
    /// role or an employer ("Data Analyst | Example Ltd | June 2021 – Present"). A connector alone parts nothing: "Since
    /// 2019 ward manager at St Mary's Hospital" is a sentence of the summary.
    private static func holdsItsEntry(_ line: EntryReader.Line, in document: SourceDocument) -> Bool {
        guard let dates = line.period?.piece.span, line.block.span.lowerBound <= dates.lowerBound,
              dates.upperBound <= line.block.span.upperBound else { return false }
        let around = [SourceSpan(line.block.span.lowerBound, dates.lowerBound), SourceSpan(dates.upperBound, line.block.span.upperBound)]
            .map { Piece(text: document.text(of: $0), span: $0) }
        let parts = around.flatMap { $0.split(by: Separators.strong + [","]) }.filter { $0.text.contains(where: \.isLetter) }
        return parts.count >= 2 && parts.contains { namesARoleOrAnEmployer($0.text) }
    }
}
