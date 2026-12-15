/// Pasted text keeps a PDF's wraps as line breaks, and where no joining word or marker shows that a line goes on,
/// the line stays split (#788). The values a wrap may have cut are then to be checked: a certification on a line that
/// may go on in the next, or that may be the end of the one above (one course or two), and a job or a school whose head
/// line, holding parts between separators, may go on in another of its head lines (the employer and the place cut
/// where the line wrapped). Skills and interests have no check a person sees (#779): the joins are all they get.
enum WrappedLines {

    /// Marks the values of `findings` that a line which may go on cuts, when they have no check yet. Counts against the
    /// budget of `findings` (R8).
    static func check(in findings: inout Findings) throws {
        let blocks = findings.document.blocks
        guard blocks.contains(where: \.mayGoOn) else { return }
        let starts = blocks.map(\.span.lowerBound)
        // The block that holds an offset of the text: the last that starts at or before it
        func block(at offset: Int) -> Int {
            var low = 0, high = starts.count
            while low < high {
                let middle = (low + high) / 2
                if starts[middle] <= offset { low = middle + 1 } else { high = middle }
            }
            return max(low - 1, 0)
        }
        func lines(_ spans: [SourceSpan]) -> Set<Int> {
            var found = Set<Int>()
            for span in spans where !span.isEmpty {
                found.formUnion(block(at: span.lowerBound)...block(at: span.upperBound - 1))
            }
            return found
        }
        func hasParts(_ line: Int) -> Bool {
            let text = findings.document.text(of: blocks[line].span)
            return [", ", " | ", " – ", " — ", " - ", " · ", "; "].contains { text.contains($0) }
        }
        // A head line with parts that may go on, through lines of the entry that may go on too (its period's, its
        // details'), in another head line
        func headMayBeCut(_ head: [SourceSpan], rest: [SourceSpan]) throws -> Bool {
            let headLines = lines(head), entryLines = headLines.union(lines(rest))
            try findings.work.count(headLines.count * entryLines.count)
            return headLines.contains { start in
                guard hasParts(start) else { return false }
                var line = start
                while blocks[line].mayGoOn, entryLines.contains(line + 1) {
                    line += 1
                    if headLines.contains(line) { return true }
                }
                return false
            }
        }

        var cv = findings.cv
        for index in cv.certifications.indices where cv.certifications[index].check == nil {
            let course = cv.certifications[index]
            let spans = course.name.spans + (course.issuer?.spans ?? []) + (course.description?.spans ?? [])
            if lines(spans).contains(where: { blocks[$0].mayGoOn || ($0 > 0 && blocks[$0 - 1].mayGoOn) }) {
                cv.certifications[index].check = .descriptionOrEntryUnsure
            }
        }
        for index in cv.experience.indices {
            let job = cv.experience[index]
            guard job.check == nil else { continue }
            let head = (job.role?.spans ?? []) + (job.employer?.spans ?? []) + (job.location?.spans ?? [])
            if try headMayBeCut(head, rest: (job.period?.spans ?? []) + job.details.flatMap(\.spans)) {
                cv.experience[index].check = .locationByPosition
            }
        }
        for index in cv.education.indices {
            let study = cv.education[index]
            guard study.check == nil else { continue }
            let head = (study.degree?.spans ?? []) + (study.school?.spans ?? []) + (study.location?.spans ?? [])
            if try headMayBeCut(head, rest: (study.period?.spans ?? []) + study.details.flatMap(\.spans)) {
                cv.education[index].check = .locationByPosition
            }
        }
        findings.cv = cv
    }
}
