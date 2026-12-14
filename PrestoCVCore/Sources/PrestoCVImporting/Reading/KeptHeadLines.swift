/// The lines in the shape of a name that a list kept as its items, a few lines before the profile's heading, where the
/// rule for LinkedIn's sidebar would open a head (#777). Without a contact nothing tells such lines from the head of a
/// second person, so they keep the doubt that head would carry: the head they would make is read as well, and each
/// value of a list that this head would take for the person is to be checked.
enum KeptHeadLines {

    /// A value that the head of the kept lines would take, by its spans, and the check a value of a list there gets.
    struct Field: Equatable {
        let spans: [SourceSpan]
        let check: CheckReason
    }

    /// What the head the kept lines would make takes for the person; nothing when no list kept a line. The document is
    /// split again with each such line opening a head, as the rule for LinkedIn's sidebar reads it alone, and that head
    /// is read from the findings so far, which hold the noise. Both count against the budget of `findings` (R8). The
    /// name and the title keep their checks by place, and any other field the place's: the three read alike.
    static func fields(of sections: [Section], findings: inout Findings) throws -> [Field] {
        guard sections.contains(where: { !$0.keptHeadLines.isEmpty }) else { return [] }
        var opened = findings
        let split = try SectionSegmenter.sections(of: findings.document, keepingListItems: false, work: &opened.work)
        CVReader.readHead(of: split, into: &opened)
        findings.work = opened.work
        let person = opened.cv.person
        var fields: [Field] = []
        func add(_ spans: [SourceSpan]?, _ check: CheckReason) {
            if let spans { fields.append(Field(spans: spans, check: check)) }
        }
        add(person.name?.spans, .nameByPosition)
        add(person.title?.spans, .titleByPosition)
        for spans in [person.location?.spans, person.summary?.spans, person.email?.spans, person.phone?.spans]
            + person.links.map(\.address.spans) {
            add(spans, .locationByPosition)
        }
        return fields
    }

    /// Gives each value of a list that one of the `fields` takes, in part or whole, the field's check, unless it has
    /// one: a skill, a language (on its name) or a certification (as a whole). The spans are looked up by the lines
    /// they lie in, and each look counts a step for each line and for each span of a field there (R8).
    static func check(_ fields: [Field], in findings: inout Findings) throws {
        guard !fields.isEmpty else { return }
        let lines = Lines(of: findings.document)
        var taken: [Int: [(span: SourceSpan, check: CheckReason)]] = [:]
        for field in fields {
            for span in field.spans {
                let touched = lines.touched(by: span)
                try findings.work.count(touched.count)
                for line in touched { taken[line, default: []].append((span, field.check)) }
            }
        }
        var work = findings.work
        func reason(of spans: [SourceSpan]) throws -> CheckReason? {
            for span in spans {
                for line in lines.touched(by: span) {
                    let near = taken[line] ?? []
                    try work.count(1 + near.count)
                    let field = near.first {
                        $0.span.lowerBound < span.upperBound && span.lowerBound < $0.span.upperBound
                    }
                    if let field { return field.check }
                }
            }
            return nil
        }
        var cv = findings.cv
        for index in cv.skills.indices where cv.skills[index].check == nil {
            cv.skills[index].check = try reason(of: cv.skills[index].spans)
        }
        for index in cv.languages.indices where cv.languages[index].name.check == nil {
            let language = cv.languages[index]
            cv.languages[index].name.check = try reason(
                of: language.name.spans + (language.level?.spans ?? []) + (language.levelWords?.spans ?? [])
            )
        }
        for index in cv.certifications.indices where cv.certifications[index].check == nil {
            let certification = cv.certifications[index]
            cv.certifications[index].check = try reason(
                of: certification.name.spans + (certification.issuer?.spans ?? []) + (certification.year?.spans ?? [])
                    + (certification.link?.spans ?? []) + (certification.description?.spans ?? [])
            )
        }
        findings.cv = cv
        findings.work = work
    }

    /// The lines of the document by where they start, in order: the lines a span lies in are found by a search (R8).
    private struct Lines {
        let starts: [Int]

        init(of document: SourceDocument) {
            starts = document.blocks.map(\.span.lowerBound)
        }

        /// The positions of the lines from the one the span starts in to the one it ends in.
        func touched(by span: SourceSpan) -> ClosedRange<Int> {
            line(at: span.lowerBound)...max(line(at: span.lowerBound), line(at: span.upperBound - 1))
        }

        /// The last line that starts at or before the offset; the first one for an offset before all.
        private func line(at offset: Int) -> Int {
            var low = 0, high = starts.count
            while low < high {
                let middle = (low + high) / 2
                if starts[middle] <= offset { low = middle + 1 } else { high = middle }
            }
            return max(low - 1, 0)
        }
    }
}
