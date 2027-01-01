/// Reads the entries of an experience or education section (ADR 0027). Entries are anchored to their dates; whether a
/// CV puts the dates before or after the entry's other lines is read from the whole section (`EntryLayout`). The
/// labelled rows of the Europass and the formato europeo are read by their labels (`LabelledRows`). Within an entry,
/// the role and the employer (or the degree and the school) are told apart by a connector ("at", "presso", "bei"), by
/// their words (`EntryParts`), or, failing both, by the order the section's other entries use (`EntryReading`), and
/// then the entry is flagged (`EntryCheck`). `EntryBuilder` adds it to the CV.
enum EntryReader {

    enum Kind { case experience, education }

    /// A line of the section, as the entry rules see it.
    struct Line {
        let block: SourceBlock
        let cells: [Piece]
        let isBullet: Bool
        let isProse: Bool
        /// The period that anchors an entry, where the line states one prominently.
        var period: (piece: Piece, value: ImportedPeriod)?
        /// The durations LinkedIn computes.
        var durations: [Piece] = []
        /// The line is only a duration: LinkedIn's total of a company's roles.
        var isDurationOnly = false
        /// What a bullet that opens with a period says of itself: a head after the period ("• 2021 – Course – School",
        /// "• 2021 Leeds College") or not (a count, a sentence).
        var headEvidence = EntryVocabulary.HeadEvidence.none
        /// A Europass or formato europeo label, and its value.
        var label: EntryVocabulary.EntryLabel?
        var labelValue: [Piece] = []
        /// The line is a cell of a table row: only the row's first cell opens an entry.
        var opensRow: Bool?
        /// The line is a mapped row of a table that had a short row the header could not place before it: the mapping
        /// is kept, but the person is asked to check it.
        var isToCheck = false
        /// The period is a software-name range ("Unity 9.10 – 9.12") read as dates: it may be a version, to be checked.
        var periodReadsASoftwareRange = false

        var isBody: Bool { isBullet || isProse }
    }

    /// An entry being read: its lines by role.
    struct Draft {
        var head: [Line] = []
        var anchor: Line?
        var tail: [Line] = []
        var body: [Line] = []
        var inheritedEmployer: Piece?
        /// The employer the entry shares with the roles before it is a line that may be a heading the vocabulary does not
        /// know (#454).
        var inheritsADoubtfulHeading = false
        /// The section's two readings part the lines next to this entry's date differently, and neither fits better.
        var boundsUnsure = false

        /// The lines that hold the entry's parts, in their order: all but its description.
        var partLines: [Line] { head + (anchor.map { [$0] } ?? []) + tail }
    }

    static func read(_ section: Section, kind: Kind, into findings: inout Findings) throws {
        let lines = section.blocks.filter { !findings.consumedBlocks.contains($0.index) }
            .map { line($0, cells: section.cells(of: $0, in: findings.document)) }
        // Which undated lines under a table row head the next dated entry is read from the whole entry, the lines under
        // its date too (#545). The reading by the lines above the date alone is kept beside it: an entry it flags stays
        // flagged, so that no line read the new way hides a doubt the old way raised.
        var byLinesAbove = findings
        let entryParts = EntryParts(kind: kind, by: .withSchoolLeaverTitles)
        let tables = SectionTables(lines: lines) { entryParts.segments(of: [$0]) }
        let parts = tables.parts(headingsBy: .wholeEntry, findings: &findings)
        let partsByLinesAbove = tables.parts(headingsBy: .linesAbove, findings: &byLinesAbove)
        let before = (findings.cv.experience.count, findings.cv.education.count)
        try read(partsByLinesAbove, section: section, kind: kind, into: &byLinesAbove)
        guard parts.map(\.blocks) != partsByLinesAbove.map(\.blocks) else {
            findings = byLinesAbove
            return
        }
        findings.work = byLinesAbove.work
        try read(parts, section: section, kind: kind, into: &findings)
        keepChecks(of: byLinesAbove, after: before, into: &findings)
    }

    private static func read(_ parts: [SectionTables.Part], section: Section, kind: Kind,
                             into findings: inout Findings) throws {
        for part in parts {
            switch part {
            case .columns(let rows):
                LabelledRows(section: section, kind: kind).read(rows, into: &findings)
            case .ordinary(let ordinary, let isDoubtful):
                try readOrdinary(ordinary, isDoubtful: isDoubtful, section: section, kind: kind, into: &findings)
            }
        }
    }

    /// The entries read after `before` keep every check of `earlier`, the same section read by the lines above the
    /// dates alone, entry by entry: a line that goes back to a row leaves each entry in its place. Should the two
    /// readings hold a different number of entries, the earlier one is kept whole.
    private static func keepChecks(of earlier: Findings, after before: (Int, Int), into findings: inout Findings) {
        guard findings.cv.experience.count == earlier.cv.experience.count,
              findings.cv.education.count == earlier.cv.education.count else {
            let work = findings.work
            findings = earlier
            findings.work = work
            return
        }
        for place in before.0..<findings.cv.experience.count where findings.cv.experience[place].check == nil {
            findings.cv.experience[place].check = earlier.cv.experience[place].check
        }
        for place in before.1..<findings.cv.education.count where findings.cv.education[place].check == nil {
            findings.cv.education[place].check = earlier.cv.education[place].check
        }
    }

    /// The lines that are not a table's mapped rows, read by their dates, or by their labels where a Europass has them.
    /// The entries read from rows a table's header does not explain are marked for the person to check.
    private static func readOrdinary(_ lines: [Line], isDoubtful: Bool, section: Section, kind: Kind,
                                     into findings: inout Findings) throws {
        for line in lines where line.isDurationOnly {
            findings.leaveOut(line.block, .computedDuration)
        }
        for line in lines {
            for duration in line.durations where !line.isDurationOnly { findings.leaveOut(duration, .computedDuration) }
        }
        let labelled = lines.filter { $0.label != nil }.count
        let before = (findings.cv.experience.count, findings.cv.education.count)
        defer { if isDoubtful { flagColumnsByOrder(before, kind: kind, into: &findings) } }
        if labelled >= 2 {
            LabelledRows(section: section, kind: kind).read(lines, into: &findings)
        } else {
            let drafts = try drafts(of: lines, section: section, kind: kind, findings: &findings)
            let order = EntryReading.Order(of: drafts, by: EntryParts(kind: kind, by: .withSchoolLeaverTitles))
            let builder = EntryBuilder(section: section, kind: kind, order: order)
            for draft in drafts { builder.append(draft, into: &findings) }
        }
    }

    /// The entries read from a table whose columns the vocabulary does not name are marked for the person to check.
    private static func flagColumnsByOrder(_ before: (Int, Int), kind: Kind, into findings: inout Findings) {
        switch kind {
        case .experience:
            for place in before.0..<findings.cv.experience.count where findings.cv.experience[place].check == nil {
                findings.cv.experience[place].check = .roleOrEmployerByOrder
            }
        case .education:
            for place in before.1..<findings.cv.education.count where findings.cv.education[place].check == nil {
                findings.cv.education[place].check = .roleOrEmployerByOrder
            }
        }
    }

    // MARK: Lines

    static func line(_ block: SourceBlock, cells: [Piece]) -> Line {
        let text = cells.map(\.text).joined(separator: " ")
        let words = text.words
        let isBullet = block.kind == .listItem
        // A sentence: long, or ended by a full stop with words in lower case, as a description is
        let lowerCaseWords = words.filter { $0.first?.isLowercase == true }.count
        let isProse = !isBullet && !block.isEmphasized
            && (words.count > 16 || (text.hasSuffix(".") && words.count >= 4 && lowerCaseWords >= 2))
        var line = Line(block: block, cells: cells, isBullet: isBullet, isProse: isProse)
        line.isDurationOnly = DurationReader.isDurationOnly(text)
        if !isProse {
            for cell in cells {
                line.durations += DurationReader.ranges(in: cell.text).map { cell.sub($0) }
            }
        }
        if let (label, value) = LabelledRows.label(of: cells) {
            line.label = label
            line.labelValue = value
        }
        if !isProse && !line.isDurationOnly {
            let anchorCells = line.label == .period ? line.labelValue : cells
            var anchor = anchorPeriod(in: anchorCells, isBullet: isBullet)
            // A range after a software name ("Unity 9.10 – 9.12") is a period unless the line itself says it is a duty:
            // split rather than merge, as a wrong split keeps every word and shows, and a wrong merge hides a job.
            if anchor == nil, !isBullet, !isDutyLine(text) {
                anchor = anchorPeriod(in: anchorCells, isBullet: isBullet, readsSoftwareRanges: true)
                line.periodReadsASoftwareRange = anchor != nil
            }
            line.period = anchor.map { ($0.0, $0.1) }
            line.headEvidence = anchor?.evidence ?? .none
        }
        return line
    }

    /// A bullet or a dash line: a duty, where a software range is a version and not a period.
    private static func isDutyLine(_ text: String) -> Bool {
        text.first.map { "•·▪◦‣*-–—".contains($0) } == true
    }

    /// What the text after a bullet's period says: nothing but the period, another cell, or a head (see
    /// `EntryVocabulary.headEvidence`). A count ("2000 hours of training", "2000 – hours of placement") and a year
    /// with prose ("2019 led the move to the cloud") are no head, so they are details.
    private static func headEvidence(after: String, laterCells: [Piece]) -> EntryVocabulary.HeadEvidence {
        guard after.isEmpty || laterCells.isEmpty else { return .strong }
        return EntryVocabulary.headEvidence(after: after)
    }

    /// A period stated as a line's anchor: alone in its cell, or at a cell's start or end, next to a separator. A
    /// bullet anchors an entry only with its period at the start.
    private static func anchorPeriod(in cells: [Piece], isBullet: Bool, readsSoftwareRanges: Bool = false) -> (Piece, ImportedPeriod, evidence: EntryVocabulary.HeadEvidence)? {
        for (cellIndex, cell) in cells.enumerated() {
            for match in DateReader.periods(in: cell.text, readsSoftwareRanges: readsSoftwareRanges) {
                let before = cell.text[..<match.range.lowerBound].trimmingSpaces()
                // The text after the period as a string of its own: a range read in it indexes that string
                let after = String(cell.text[match.range.upperBound...].trimmingSpaces())
                let opensCell = before.isEmpty || before.last.map { "|·•—–-,(:/[*".contains($0) } == true
                let closesCell = after.isEmpty || after.first.map { "|·•—–-,):/]*".contains($0) } == true
                    || DurationReader.ranges(in: after).first?.lowerBound == after.startIndex
                if isBullet ? before.isEmpty : (opensCell || closesCell) {
                    let evidence = isBullet ? headEvidence(after: after, laterCells: Array(cells[(cellIndex + 1)...])) : .none
                    return (cell.sub(match.range), match.period, evidence)
                }
            }
        }
        return nil
    }

    /// The section's entries in their order: the jobs without dates of the app's own PDF by their titles (#986), and
    /// every other line by its dates, as if those jobs were not there.
    private static func drafts(of lines: [Line], section: Section, kind: Kind,
                               findings: inout Findings) throws -> [Draft] {
        let undated = kind == .experience ? OwnPDFJobs.withoutDates(in: lines) : []
        guard !undated.isEmpty else { return try entries(of: lines, section: section, kind: kind, findings: &findings) }
        let others = lines.indices.filter { place in !undated.contains { $0.contains(place) } }.map { lines[$0] }
        let dated = others.isEmpty ? [] : try entries(of: others, section: section, kind: kind, findings: &findings)
        let firstBlock = { (draft: Draft) in (draft.head.first ?? draft.anchor)?.block.index ?? 0 }
        return (dated + undated.map { OwnPDFJobs.draft(of: lines[$0]) }).sorted { firstBlock($0) < firstBlock($1) }
    }

    // MARK: Entries by their dates

    private static func entries(of lines: [Line], section: Section, kind: Kind, findings: inout Findings) throws -> [Draft] {
        // A table's row of column names heads no entry: it stays visible
        for line in lines where isColumnHeader(line) {
            for cell in line.cells { findings.unplace(cell, in: section) }
        }
        let usable = lines.filter { !$0.isDurationOnly && !isColumnHeader($0) }
        let onlyBullets = usable.allSatisfy { $0.isBullet }
        let bulletsAreEntries = bulletsAreEntries(usable)
        // A section of bullets only reads as it always did: every dated bullet is an entry. In a section that mixes bullets
        // with other lines, a bullet is an entry only when a head follows its year; anything unclear is a detail
        let anchors = usable.indices.filter { index in
            guard usable[index].period != nil else { return false }
            guard usable[index].isBullet, !onlyBullets else { return true }
            return bulletsAreEntries && usable[index].headEvidence == .strong
        }
        guard !anchors.isEmpty else { return entriesWithoutDates(usable) }

        // Which lines belong to which date, read both ways over the whole section
        let usuallyDatesFirst = opensWithItsFirstDate(usable, anchors: anchors, in: findings.document)
        let layout = try EntryLayout.reading(usable, anchors: anchors, kind: kind, usuallyDatesFirst: usuallyDatesFirst,
                                             by: .withSchoolLeaverTitles, work: &findings.work)
        // A study's start stays doubtful where the reading before the school-leaving titles found it so (#299)
        let earlierLayout = kind == .education
            ? try EntryLayout.reading(usable, anchors: anchors, kind: kind, usuallyDatesFirst: usuallyDatesFirst,
                                      by: .beforeSchoolLeaverTitles, work: &findings.work)
            : nil

        // LinkedIn groups a company's roles: the line before the company's total duration names it
        var groupStarts: [Int: Piece] = [:]
        for (index, line) in lines.enumerated() where line.isDurationOnly && index > 0 && !lines[index - 1].isBody {
            if let employer = lines[index - 1].cells.first { groupStarts[lines[index - 1].block.index] = employer }
        }

        // Lines before the first entry, and a range that sums up the section, stay visible
        let firstEntry = layout.opensWithSummary ? 1 : 0
        let shown = firstEntry < anchors.count ? layout.starts[firstEntry] : usable.count
        for line in usable[..<shown] {
            for cell in line.cells { findings.unplace(cell, in: section) }
        }
        var drafts: [Draft] = []
        var group: (employer: Piece, block: Int)?
        for position in anchors.indices.dropFirst(firstEntry) {
            let anchor = anchors[position]
            let entry = layout.range(of: position, lineCount: usable.count)
            var draft = Draft()
            draft.head = Array(usable[entry.lowerBound..<anchor])
            // A group's roles share its company until a role names a company of its own
            if let start = draft.head.first(where: { groupStarts[$0.block.index] != nil }),
               let employer = groupStarts[start.block.index] {
                group = (employer, start.block.index)
            } else if draft.head.count >= 2 {
                group = nil
            }
            draft.anchor = usable[anchor]
            var index = anchor + 1
            while index < entry.upperBound, !usable[index].isBody, usable[index].period == nil {
                draft.tail.append(usable[index])
                index += 1
            }
            draft.body = Array(usable[index..<entry.upperBound])
            if let group, draft.head.count < 2 {
                draft.inheritedEmployer = group.employer
                draft.inheritsADoubtfulHeading = section.doubtfulHeadings.contains(group.block)
            }
            // Where the entry starts is doubtful too when its dates are a range after a software name
            draft.boundsUnsure = layout.unsure.contains(position) || earlierLayout?.unsure.contains(position) == true
                || draft.anchor?.periodReadsASoftwareRange == true
            drafts.append(draft)
        }
        return drafts
    }

    /// Whether the bullets of a section that mixes bullets with other lines are its entries: when no other line is dated
    /// (a period read only as a software range counts as no date) and a bullet heads an entry. Detail bullets never vote: an undated one, a count, or a year with prose stays a detail.
    private static func bulletsAreEntries(_ usable: [Line]) -> Bool {
        // A period read only through the software-range fallback is no date: it must not veto the bullets
        guard !usable.contains(where: { !$0.isBullet && $0.period != nil && !$0.periodReadsASoftwareRange }) else { return false }
        return usable.contains(where: { $0.headEvidence == .strong })
    }

    /// A table's row of column names: two cells or more, each an entry label ("Zeitraum | Schule | Abschluss").
    private static func isColumnHeader(_ line: Line) -> Bool {
        let names = line.cells.flatMap { $0.split(by: Separators.strong) }.map { $0.trimmed() }
        return names.count >= 2 && line.period == nil && names.allSatisfy { EntryVocabulary.entryLabel($0.text) != nil }
    }

    /// Whether the section opens with its first entry's date, the line holding nothing before it: the more common
    /// layout when the two readings fit the section equally (a date at the end of the first line says nothing, that
    /// line holds its entry's head).
    private static func opensWithItsFirstDate(_ usable: [Line], anchors: [Int], in document: SourceDocument) -> Bool {
        guard anchors[0] == 0, let first = surroundings(of: usable[0], in: document) else { return false }
        return !hasContent(first.before)
    }

    /// The text of the line before and after its period.
    private static func surroundings(of line: Line, in document: SourceDocument) -> (before: String, after: String)? {
        guard let period = line.period?.piece, line.block.span.lowerBound <= period.span.lowerBound,
              period.span.upperBound <= line.block.span.upperBound else { return nil }
        return (document.text(of: SourceSpan(line.block.span.lowerBound, period.span.lowerBound)),
                document.text(of: SourceSpan(period.span.upperBound, line.block.span.upperBound)))
    }

    /// Whether the text holds a letter or a digit, not only marks.
    private static func hasContent(_ text: String) -> Bool {
        text.contains { $0.isLetter || $0.isNumber }
    }

    /// Entries with no dates: a new entry at each line of a head that follows a body or a gap.
    private static func entriesWithoutDates(_ lines: [Line]) -> [Draft] {
        var drafts: [Draft] = []
        var current = Draft()
        // A list of one-line entries: each line names its parts with a separator
        let oneLineEach = lines.allSatisfy { !$0.isBody && $0.cells.count == 1 && hasSeparator($0.cells[0].text) }
        for line in lines {
            if line.isBody {
                if current.head.isEmpty && current.body.isEmpty && !drafts.isEmpty {
                    drafts[drafts.count - 1].body.append(line)
                } else {
                    current.body.append(line)
                }
                continue
            }
            if !current.head.isEmpty && (!current.body.isEmpty || line.block.followsGap || oneLineEach || current.head.count >= 3) {
                drafts.append(current)
                current = Draft()
            } else if current.head.isEmpty && !current.body.isEmpty {
                drafts.append(current)
                current = Draft()
            }
            current.head.append(line)
        }
        if !current.head.isEmpty || !current.body.isEmpty { drafts.append(current) }
        return drafts
    }

    private static func hasSeparator(_ text: String) -> Bool {
        Separators.strong.contains { text.contains($0) } || text.contains(", ")
            || EntryVocabulary.roleEmployerConnectors.contains { text.contains($0) }
    }
}
