import PrestoCVDomain

/// Reads the entries of an experience or education section (ADR 0027). Entries are anchored to their dates; whether a
/// CV puts the dates before or after the entry's other lines is read from the whole section (`EntryLayout`). The
/// labelled rows of the Europass and the formato europeo are read by their labels. Within an entry, the role and the
/// employer (or the degree and the school) are told apart by a connector ("at", "presso", "bei"), by their words, or,
/// failing both, by the order the section's other entries use, and then the entry is flagged.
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
    }

    static func read(_ section: Section, kind: Kind, into findings: inout Findings) throws {
        let lines = section.blocks.filter { !findings.consumedBlocks.contains($0.index) }
            .map { line($0, cells: section.cells(of: $0, in: findings.document)) }
        // Which undated lines under a table row head the next dated entry is read from the whole entry, the lines under
        // its date too (#545). The reading by the lines above the date alone is kept beside it: an entry it flags stays
        // flagged, so that no line read the new way hides a doubt the old way raised.
        var byLinesAbove = findings
        let tables = SectionTables(lines: lines) {
            segments(of: Draft(head: [$0]), kind: kind, by: .withSchoolLeaverTitles)
        }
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
                readLabelled(rows, section: section, kind: kind, into: &findings)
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
            readLabelled(lines, section: section, kind: kind, into: &findings)
        } else {
            let drafts = try drafts(of: lines, section: section, kind: kind, findings: &findings)
            let order = sectionOrder(drafts, kind: kind, by: .withSchoolLeaverTitles)
            for draft in drafts {
                append(draft, kind: kind, order: order, section: section, into: &findings)
            }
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
        if let (label, value) = entryLabel(cells) {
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

    /// A Europass row: its label in the first cell, or before a colon.
    private static func entryLabel(_ cells: [Piece]) -> (EntryVocabulary.EntryLabel, [Piece])? {
        guard let first = cells.first else { return nil }
        if let label = EntryVocabulary.entryLabel(first.text) {
            return (label, Array(cells.dropFirst()))
        }
        guard cells.count == 1, let colon = first.text.firstIndex(of: ":") else { return nil }
        let name = first.sub(first.text.startIndex..<colon).trimmed()
        guard name.words.count <= 9, let label = EntryVocabulary.entryLabel(name.text) else { return nil }
        let value = first.sub(first.text.index(after: colon)..<first.text.endIndex).trimmed()
        return (label, value.isEmpty ? [] : [value])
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

    // MARK: The parts of an entry

    enum Part: Equatable { case primary, secondary, location, unknown, address }

    struct Segment {
        let piece: Piece
        var part: Part
        /// The part came from a connector or a word, not from the order.
        var isMarked: Bool
        /// A place whose start no rule tells: the person checks it.
        var isUnsure = false
        /// A weak connector split the entry before words with no legal form ("for Systems and Services"): the split keeps every
        /// word, and the person checks which part is the role.
        var isGuessedSplit = false
        /// The segment is what follows a connector, and this is the span of what comes before it: a line parted at "at"
        /// stays one line where its parts are details (#313).
        var followsConnectorOf: SourceSpan?
        /// The segment is one of the parts a comma divides its line into: "Kingsway Sixth Form College, Leeds".
        var isCommaPart = false
        /// A place that opens with a part the lists do not name by its names alone (`isNamedByTheLists`): that part may
        /// be the employer or the school ("Larkin Hardware, Ohio, USA", "Roma Capitale"), so the place is checked when
        /// the entry names no other.
        var mayHoldAMainPart = false
    }

    /// How a line's place is cut from the parts before it.
    enum PlaceCut: Equatable {
        /// By the place lists alone, as before #320. The reading by evidence keeps every check this one gives.
        case byTheLists
        /// By the lists, with evidence they do not give (#320): which main parts the entry's other pieces name, and
        /// whether a province or state code in brackets ends the line, as in "Imola (BO)".
        case byEvidence(namesPrimary: Bool, namesSecondary: Bool, codeFollows: Bool)
    }

    /// Which short part that no word marks an entry takes for its place, once its role and employer (degree and school)
    /// are filled.
    enum ShortPlace: Equatable {
        /// The first short capitalised one, wherever it stands, as before #312. The reading by its line keeps every
        /// check this one gives.
        case byItsShape
        /// The same on a line of the entry's head: the line of its dates or of a main part. A line of its own is the
        /// place only when it is shaped as a place's name, and then it is checked, since a short detail can be written
        /// so ("Promoted"); one that reads as text ("Built the tools") is a detail (#312).
        case byItsLine
    }

    /// The segments of an entry's lines without its dates and durations, each with the part it reads as by `lists`.
    static func segments(of draft: Draft, kind: Kind, by lists: EntryVocabulary.StudyWords) -> [Segment] {
        segments(of: draft, kind: kind, by: lists, places: .byTheLists)
    }

    /// The segments of an entry's lines, each place cut as `places` says. By evidence, each piece's place is cut
    /// knowing which main parts the entry's other pieces name by their words.
    static func segments(of draft: Draft, kind: Kind, by lists: EntryVocabulary.StudyWords,
                         places: PlaceCut) -> [Segment] {
        let lines = draft.head + (draft.anchor.map { [$0] } ?? []) + draft.tail
        let pieces = lines.flatMap { linePieces($0) }
        let segments = pieces.enumerated().flatMap { index, piece in
            let others = pieces.enumerated().filter { $0.offset != index }.map(\.element)
            var cut = places
            if case .byEvidence = places {
                let elsewhere = others.flatMap {
                    split($0, kind: kind, by: lists, readsWeakConnectors: false, places: .byTheLists)
                }
                cut = .byEvidence(namesPrimary: elsewhere.contains { $0.part == .primary },
                                  namesSecondary: elsewhere.contains { $0.part == .secondary }, codeFollows: false)
            }
            return split(piece, kind: kind, by: lists,
                         readsWeakConnectors: !otherPartHoldsEmployer(piece, others: others, kind: kind), places: cut)
        }
        return kind == .education && lists == .withSchoolLeaverTitles ? levelsBesideANamedSchool(segments) : segments
    }

    /// A school named only by its kind or level ("High School", "Oberschule") reads as the school only where no
    /// other piece names one: beside "Lincoln High School" it is the level the person reached, so the degree, or a
    /// detail when a qualification is named too.
    private static func levelsBesideANamedSchool(_ segments: [Segment]) -> [Segment] {
        let levels = segments.indices.filter { EntryVocabulary.namesOnlyAKindOfSchool(segments[$0].piece.text) }
        let namesASchool = segments.indices.contains { segments[$0].part == .secondary && !levels.contains($0) }
        guard namesASchool else { return segments }
        let namesADegree = segments.contains { $0.part == .primary }
        var result = segments
        for index in levels { result[index].part = namesADegree ? .unknown : .primary }
        return result
    }

    /// Whether something besides the weak connector can name the employer: another piece, or a part after a comma of the
    /// piece itself, that reads as an organisation or is no recognised place, by the lists or by its shape (four unknown words are a name, not a
    /// city). Then the weak connector stays in the title: "Teacher for Special Needs, Acme Ltd, Leeds", a title above
    /// "Acme Ltd" and "Leiter für Logistik" above "Beispiel Nord Süd West" keep it. A short name no list knows ("Acme")
    /// has the shape of a place and is no evidence either way.
    private static func otherPartHoldsEmployer(_ piece: Piece, others: [Piece], kind: Kind) -> Bool {
        let afterComma = piece.split(by: [", "]).dropFirst()
            .map { classify($0, kind: kind, by: .withSchoolLeaverTitles) }
        let inOthers = others.flatMap {
            split($0, kind: kind, by: .withSchoolLeaverTitles, readsWeakConnectors: false, places: .byTheLists)
        }
        let ownEmployerIsNamed = namesAnEmployer(after: piece)
        return (afterComma + inOthers).contains { canHoldEmployer($0, shortNameCounts: !ownEmployerIsNamed) }
    }

    /// Whether what follows a weak connector in the piece is a name on its own: a legal form or two capitalised words ("for Acme Ltd",
    /// "für Klinikum Beispiel"). One word ("for Systems", "für Logistik") may be the end of a title.
    private static func namesAnEmployer(after piece: Piece) -> Bool {
        for connector in EntryVocabulary.weakConnectors {
            guard let range = piece.text.firstRange(of: connector) else { continue }
            let head = employerHead(piece.sub(range.upperBound..<piece.text.endIndex).trimmed())
            if namesAnOrganisation(head, asCompetingEmployer: true) && (hasLegalForm(head) || head.words.count >= 2 && EntryVocabulary.isCapitalisedName(head)) { return true }
        }
        return false
    }

    /// Whether a name reads as an organisation: by the lists, or a school-word name of three or more capitalised words
    /// ("Institut für Informatik"); a school word alone ("für Grundschule") is a title's tail.
    private static func namesAnOrganisation(_ name: String, asCompetingEmployer: Bool = false) -> Bool {
        // A tail that reads as a name only through its particle and holds nothing but generic vocabulary ("Systems and
        // Integration") is a title's tail: it never displaces the employer beside it. With no employer beside it, it still splits
        // (flagged), because a real employer without a legal form must not be hidden inside the title.
        if asCompetingEmployer, EntryVocabulary.hasLinkingParticle(name), !EntryVocabulary.isOrganisationBeyondGenericWords(name),
           !EntryVocabulary.isSchool(name) { return false }
        return EntryVocabulary.isOrganisation(name)
            || EntryVocabulary.isSchool(name) && name.words.count >= 3 && EntryVocabulary.isCapitalisedName(name)
    }

    /// A short name no list knows ("Acme") fills the employer slot when the weak connector's own employer is no name by
    /// itself; beside a named employer it is read as a place ("Developer for Acme Ltd | Leeds").
    private static func canHoldEmployer(_ segment: Segment, shortNameCounts: Bool) -> Bool {
        switch segment.part {
        case .secondary: true
        case .unknown: shortNameCounts || !hasPlaceShape(segment.piece, by: .withSchoolLeaverTitles)
        case .primary, .address, .location: false
        }
    }

    /// The pieces of a line without its dates and durations, cut at the strong separators.
    private static func linePieces(_ line: Line) -> [Piece] {
        var removed = line.durations
        if let period = line.period?.piece { removed.append(period) }
        return line.cells.flatMap { cell -> [Piece] in
            let ranges = removed.filter { cell.span.contains($0.span) }.map { cell.range(of: $0.span) }
            return cell.removing(ranges).flatMap { $0.split(by: Separators.strong + [" - "]) }
        }
    }

    /// A segment split at a role's connector ("Developer at Acme") or at its commas, each part classified. A place in
    /// brackets at the end, "Tienda Ejemplo S.L. (Madrid)", is a part of its own.
    private static func split(_ piece: Piece, kind: Kind, by lists: EntryVocabulary.StudyWords,
                              readsWeakConnectors: Bool, places: PlaceCut) -> [Segment] {
        if piece.text.hasSuffix(")"), let open = piece.text.lastIndex(of: "("), open > piece.text.startIndex {
            let inside = piece.sub(piece.text.index(after: open)..<piece.text.index(before: piece.text.endIndex)).trimmed()
            let before = piece.sub(piece.text.startIndex..<open).trimmed()
            let looksLikePlace = (1...3).contains(inside.words.count) && inside.text.first?.isUppercase == true
                && !inside.text.contains(where: \.isNumber) && EntryVocabulary.isOrganisation(before.text)
            if !before.isEmpty, Places.isKnownPlace(inside.text) || Places.isCountryOrRegion(inside.text) || looksLikePlace {
                var cut = places
                if case .byEvidence(let namesPrimary, let namesSecondary, _) = places {
                    // Two capitals in brackets are the code of a province or a state: "Imola (BO)", "Medford (NY)"
                    let isCode = inside.text.count == 2 && inside.text.allSatisfy(\.isUppercase)
                    cut = .byEvidence(namesPrimary: namesPrimary, namesSecondary: namesSecondary, codeFollows: isCode)
                }
                // "Harbor Clinic (London, OR)": a code the place does not vouch for leaves it to be checked (#781)
                let isUnsure = !namesTheRegionsOfItsTowns(inside.split(by: [", "])[...])
                return split(before, kind: kind, by: lists, readsWeakConnectors: readsWeakConnectors, places: cut)
                    + [Segment(piece: inside, part: .location, isMarked: true, isUnsure: isUnsure)]
            }
        }
        if kind == .experience {
            for connector in EntryVocabulary.roleEmployerConnectors {
                guard readsWeakConnectors || !EntryVocabulary.weakConnectors.contains(connector),
                      let range = piece.text.firstRange(of: connector) else { continue }
                let role = piece.sub(piece.text.startIndex..<range.lowerBound).trimmed()
                let employer = piece.sub(range.upperBound..<piece.text.endIndex).trimmed()
                // A weak connector splits only before an organisation ("Developer for Acme Ltd"); "for Special Needs" is a title.
                if EntryVocabulary.weakConnectors.contains(connector), !namesAnOrganisation(employerHead(employer)) { continue }
                guard !role.isEmpty, !employer.isEmpty, EntryVocabulary.isRole(role.text) || EntryVocabulary.isOrganisation(employer.text)
                        || role.words.count <= 4 && employer.words.count <= 5 else { continue }
                let guessed = EntryVocabulary.weakConnectors.contains(connector)
                    && !hasLegalForm(employerHead(employer))
                let parts = piece.sub(range.upperBound..<piece.text.endIndex).split(by: [", "])
                let named = [Segment(piece: role, part: .primary, isMarked: true)]
                    + parts.prefix(1).map {
                        Segment(piece: $0, part: .secondary, isMarked: true, isGuessedSplit: guessed,
                                followsConnectorOf: role.span)
                    }
                // The role and the employer the connector names leave the town before a code to the place
                let rest = Array(parts.dropFirst())
                guard case .byEvidence(_, _, true) = places, let town = rest.last, hasPlaceShape(town, by: lists) else {
                    return named + rest.map { classify($0, kind: kind, by: lists) }
                }
                return named + rest.dropLast().map { classify($0, kind: kind, by: lists) }
                    + [Segment(piece: town, part: .location, isMarked: true)]
            }
        }
        let parts = piece.split(by: [", "])
        // "Leeds, United Kingdom": short capitalised parts that end with a known country or region are one place
        if let place = placeStart(in: parts, kind: kind, by: lists, places: places) {
            return placed(parts, from: place, in: piece, kind: kind, by: lists)
        }
        return parts.map { part in
            var segment = classify(part, kind: kind, by: lists)
            segment.isCommaPart = parts.count > 1
            return segment
        }
    }

    /// The parts of a line before its place, each classified, then the place from `place.start` to the line's end.
    private static func placed(_ parts: [Piece], from place: (start: Int, isUnsure: Bool, mayHoldAMainPart: Bool),
                               in piece: Piece, kind: Kind, by lists: EntryVocabulary.StudyWords) -> [Segment] {
        guard let last = parts.last else { return [] }
        let lower = piece.range(of: parts[place.start].span).lowerBound
        let upper = piece.range(of: last.span).upperBound
        var location = Segment(piece: piece.sub(lower..<upper), part: .location, isMarked: true,
                               isUnsure: place.isUnsure)
        location.mayHoldAMainPart = place.mayHoldAMainPart
        return parts[..<place.start].map { classify($0, kind: kind, by: lists) } + [location]
    }

    /// The text of an employer up to its first comma: what follows ("Leeds") is a place, not a part of the name.
    private static func employerHead(_ employer: Piece) -> String {
        employer.split(by: [", "]).first?.text ?? employer.text
    }

    /// Where the place starts in the parts of a line, cut as `places` says (#320). By evidence, a town before the code
    /// of its province or state, "CEFLA Società Cooperativa, Imola (BO)", is the place where the entry names both
    /// its main parts by their words, on its other pieces or before the town. Otherwise the lists cut the place, and a
    /// place that opens with a part no list knows may hold a main part ("Larkin Hardware, Ohio, USA"): the entry checks
    /// it where it names no other. A part no list knows before a known town stays in the details, whatever the entry
    /// names: it may be a district or a department, "Prenzlauer Berg, Berlin" or "Team Payments, Berlin".
    private static func placeStart(in parts: [Piece], kind: Kind, by lists: EntryVocabulary.StudyWords,
                                   places: PlaceCut) -> (start: Int, isUnsure: Bool, mayHoldAMainPart: Bool)? {
        guard case .byEvidence(let namesPrimary, let namesSecondary, let codeFollows) = places else {
            return placeStart(in: parts, by: lists).map { ($0.start, $0.isUnsure, false) }
        }
        if codeFollows, let town = parts.last, hasPlaceShape(town, by: lists) {
            let before = parts.dropLast().map { classify($0, kind: kind, by: lists) }
            if namesPrimary || before.contains(where: { $0.part == .primary }),
               namesSecondary || before.contains(where: { $0.part == .secondary }) {
                return (parts.count - 1, false, false)
            }
        }
        guard let place = placeStart(in: parts, by: lists) else { return nil }
        return (place.start, place.isUnsure, !isNamedByTheLists(parts[place.start].text))
    }

    /// Whether the lists name a part of a place by its names alone: known cities and areas, a country or a region, or
    /// a postal code or a mode of work beside them. Anything else may be an employer's or a school's name: a part no
    /// list knows ("Larkin Hardware"), a known name beside other words ("Roma Capitale", "Sciences Po Paris"), or an
    /// area by its form, which is also how an administration is named ("Provincia di Siena", "Regione Veneto") (#296).
    private static func isNamedByTheLists(_ text: String) -> Bool {
        Places.isPlaceOnly(text) || Places.isCountryOrRegion(text)
    }

    /// Where the place starts in the parts of a line that ends with a country or a region: the city before it, and the
    /// regions before that, as in "Springfield, Illinois, United States". What comes before the city, "Harbor Law Firm,
    /// Medford, Ohio", is no part of the place. The lists cut the place from what comes before it only where they tell the
    /// city: a known city, or a part before an area by its form or before a region that is no country. Before a country a
    /// part no list knows may be the city or the employer ("Curitiba, Paraná, Brasil"), so the run of short capitalised
    /// parts back to an organisation, a role, a school or a degree is the place, unsure, and no part of it moves to the
    /// employer (ADR 0027, #301). A region's code with no evidence that it names the town's region leaves the place
    /// unsure too: "London, OR" may name an operating room (#781).
    private static func placeStart(in parts: [Piece],
                                   by lists: EntryVocabulary.StudyWords) -> (start: Int, isUnsure: Bool)? {
        guard parts.count >= 2, let last = parts.last, Places.isCountryOrRegion(last.text) else { return nil }
        var start = parts.count - 2
        while start > 0, Places.isCountryOrRegion(parts[start].text) { start -= 1 }
        // A city before an area the rules do not know: "Leeds, West Yorkshire, United Kingdom". An area by its form, or a known
        // city before a part that is none, belongs to the place; "Harbor Law Firm, Medford, Ohio" keeps its employer.
        if start > 0, Places.isArea(parts[start].text) || (!Places.isPlaceOnly(parts[start].text) && Places.isPlaceOnly(parts[start - 1].text)) {
            start -= 1
        }
        guard parts[start...].allSatisfy({ hasPlaceShape($0, by: lists) }) else { return nil }
        let cut = start
        if start > 0, !isCityByTheLists(parts[start], before: parts[start + 1]) {
            while start > 0, hasPlaceShape(parts[start - 1], by: lists) { start -= 1 }
        }
        return (start, start < cut || !namesTheRegionsOfItsTowns(parts[cut...]))
    }

    /// Whether each country or region after a place's town, its first part, names the town's region, as a place after a
    /// connector needs (`Places.isRegion`, #771): a region named in full or a country does, a code only before its own
    /// country or after a town the lists know in its region ("Akron, OH", "Akron, Summit County, OH"). "OR" in "London,
    /// OR" may name an operating room, and nothing tells which, so the place stays as it is read and the person checks
    /// it (#781).
    private static func namesTheRegionsOfItsTowns(_ parts: ArraySlice<Piece>) -> Bool {
        parts.indices.dropFirst().allSatisfy { index in
            let next = parts.indices.contains(index + 1) ? parts[index + 1].text : nil
            return !Places.isCountryOrRegion(parts[index].text)
                || Places.isRegion(parts[index].text, of: parts[parts.startIndex].text, before: next)
        }
    }

    /// A part that can be a part of a place: up to three words, capitalised, that name no organisation, role, school or
    /// degree.
    private static func hasPlaceShape(_ part: Piece, by lists: EntryVocabulary.StudyWords) -> Bool {
        part.words.count <= 3 && part.text.first?.isUppercase == true && !EntryVocabulary.isOrganisation(part.text)
            && !EntryVocabulary.isRole(part.text) && !EntryVocabulary.isSchool(part.text, by: lists)
            && !EntryVocabulary.isDegree(part.text, by: lists)
    }

    /// Whether the lists tell `part` as the city that starts a place: a city they know, or a part before an area by its
    /// form ("Leeds, West Yorkshire") or before a region that is no country ("Medford, Ohio").
    private static func isCityByTheLists(_ part: Piece, before next: Piece) -> Bool {
        (Places.isPlaceOnly(part.text) && !Places.isCountryOrRegion(part.text)) || Places.isArea(next.text)
            || (Places.isCountryOrRegion(next.text) && !Places.isCountry(next.text))
    }

    static func classify(_ piece: Piece, kind: Kind, by lists: EntryVocabulary.StudyWords) -> Segment {
        let text = piece.text
        let isPlace = Places.isKnownPlace(text) && piece.words.count <= 4
        switch kind {
        case .experience:
            let isOrganisation = EntryVocabulary.isOrganisation(text)
            let isRole = EntryVocabulary.isRole(text)
            if isOrganisation && !isRole { return Segment(piece: piece, part: .secondary, isMarked: true) }
            if isRole && !isOrganisation { return Segment(piece: piece, part: .primary, isMarked: true) }
            if isRole && isOrganisation {
                return Segment(piece: piece, part: hasLegalForm(text) ? .secondary : .primary, isMarked: true)
            }
        case .education:
            let isSchool = EntryVocabulary.isSchool(text, by: lists)
            let isDegree = EntryVocabulary.isDegree(text, by: lists)
            // A piece with a word of each names the degree when a degree word opens it ("Diploma di scuola
            // superiore"), or when it names a qualification and no school word opens it ("High School Diploma"); a
            // school word before a subject keeps the school ("School of Computer Science", "Facoltà di Ingegneria")
            if isSchool && isDegree {
                let firstWord = piece.words.first.map(String.init) ?? ""
                let namesTheDegree = EntryVocabulary.isDegree(firstWord, by: lists) || lists == .withSchoolLeaverTitles
                    && EntryVocabulary.namesADegree(text) && !EntryVocabulary.isSchool(firstWord, by: lists)
                return Segment(piece: piece, part: namesTheDegree ? .primary : .secondary, isMarked: true)
            }
            if isSchool { return Segment(piece: piece, part: .secondary, isMarked: true) }
            if isDegree { return Segment(piece: piece, part: .primary, isMarked: true) }
        }
        if isPlace {
            // A known place's name beside words no list knows may be an employer's or a school's: "Roma Capitale",
            // "ASL Napoli 1", "Sciences Po Paris" (#296). The entry checks it where it names no other.
            var place = Segment(piece: piece, part: .location, isMarked: true)
            place.mayHoldAMainPart = !isNamedByTheLists(text)
            return place
        }
        if Places.isAddress(text) { return Segment(piece: piece, part: .address, isMarked: true) }
        return Segment(piece: piece, part: .unknown, isMarked: false)
    }

    private static func hasLegalForm(_ text: String) -> Bool {
        let words = Set(text.words.map { $0.folded })
        return ["gmbh", "ag", "spa", "srl", "ltd", "inc", "llc", "sa", "sl", "sarl", "lda", "kg"].contains(where: words.contains)
            || ["s.p.a", "s.r.l", "s.a.", "e.v"].contains { text.folded.contains($0) }
    }

    /// The order in which the section's entries put their two main parts, learned from the entries that mark both.
    struct Order: Equatable {
        let secondaryFirst: Bool
    }

    private static func sectionOrder(_ drafts: [Draft], kind: Kind, by lists: EntryVocabulary.StudyWords) -> Order {
        var primaryFirst = 0
        var secondaryFirst = 0
        for draft in drafts {
            let segments = segments(of: draft, kind: kind, by: lists)
            guard let primary = segments.firstIndex(where: { $0.part == .primary && $0.isMarked }),
                  let secondary = segments.firstIndex(where: { $0.part == .secondary && $0.isMarked }) else { continue }
            if primary < secondary { primaryFirst += 1 } else { secondaryFirst += 1 }
        }
        return Order(secondaryFirst: secondaryFirst > primaryFirst)
    }

    // MARK: Building an entry

    /// An entry's parts as one reading of its lines takes them: each part its words mark, then what no word marked
    /// in the section's order.
    private struct Reading {
        /// Every segment of the lines, in their order, before any takes a part.
        let inTheirOrder: [Segment]
        var primary: Segment?
        var secondary: Segment?
        var locations: [Segment] = []
        var extra: [Segment] = []
        /// A main part was taken by its order: no word marked it.
        var byOrder = false

        /// Whether the entry names both main parts and took one by its order, or by a split a weak connector guessed:
        /// the person checks the parts.
        var isReadByOrder: Bool {
            (byOrder || secondary?.isGuessedSplit == true) && primary != nil && secondary != nil
        }
    }

    /// The parts of an entry's lines read by `lists`, with no other effect.
    private static func reading(of draft: Draft, kind: Kind, order: Order, by lists: EntryVocabulary.StudyWords,
                                places: PlaceCut, shortPlace: ShortPlace) -> Reading {
        let segments = segments(of: draft, kind: kind, by: lists, places: places)
        var reading = Reading(inTheirOrder: segments)
        for segment in segments where segment.isMarked {
            switch segment.part {
            case .primary where reading.primary == nil: reading.primary = segment
            case .secondary where reading.secondary == nil: reading.secondary = segment
            case .location, .address: reading.locations.append(segment)
            default: reading.extra.append(segment)
            }
        }
        if reading.secondary == nil, let inherited = draft.inheritedEmployer, kind == .experience {
            reading.secondary = Segment(piece: inherited, part: .secondary, isMarked: true)
        }
        // What no word marked fills the empty parts in the section's order; a short one after them is a place
        let slots: [Part] = order.secondaryFirst ? [.secondary, .primary] : [.primary, .secondary]
        for segment in segments where !segment.isMarked {
            if let slot = slots.first(where: { ($0 == .primary ? reading.primary : reading.secondary) == nil }) {
                var filled = segment
                filled.part = slot
                if slot == .primary { reading.primary = filled } else { reading.secondary = filled }
                reading.byOrder = true
            } else if segment.piece.words.count <= 4, reading.locations.isEmpty,
                      segment.piece.text.first?.isUppercase == true,
                      let place = Self.place(segment, of: draft, beside: [reading.primary, reading.secondary],
                                             by: shortPlace) {
                reading.locations.append(place)
            } else {
                reading.extra.append(segment)
            }
        }
        // A place with words no list knows may hold the part the entry leaves empty
        if reading.primary == nil || reading.secondary == nil {
            for index in reading.locations.indices where reading.locations[index].mayHoldAMainPart {
                reading.locations[index].isUnsure = true
            }
        }
        return reading
    }

    /// A short part no word marks, after the main parts, as the place `rule` takes it: nil where it is a detail.
    private static func place(_ segment: Segment, of draft: Draft, beside mainParts: [Segment?],
                              by rule: ShortPlace) -> Segment? {
        guard rule == .byItsLine, !standsInTheHead(segment, of: draft, beside: mainParts) else { return segment }
        guard hasAPlaceNameShape(segment.piece.text) else { return nil }
        var place = segment
        place.isUnsure = true
        return place
    }

    /// Whether a part stands on a line of the entry's head: the line of its dates, or a line that holds its role or its
    /// employer (degree or school).
    private static func standsInTheHead(_ segment: Segment, of draft: Draft, beside mainParts: [Segment?]) -> Bool {
        let lines = draft.head + (draft.anchor.map { [$0] } ?? []) + draft.tail
        return lines.contains { line in
            line.block.span.contains(segment.piece.span)
                && (line.block.index == draft.anchor?.block.index
                    || mainParts.contains { $0.map { line.block.span.contains($0.piece.span) } == true })
        }
    }

    /// Whether a short text has the shape of a place's name: no digit, and every word capitalised but the particles
    /// that link the words of a name ("Newcastle upon Tyne", "Weil am Rhein", "Villanueva de los Infantes", "Reggio
    /// nell'Emilia"). "Built the tools", "Magna cum laude" and "Covid-19 Response" read as text.
    private static func hasAPlaceNameShape(_ text: String) -> Bool {
        !text.contains(where: \.isNumber)
            && text.words.allSatisfy { isCapitalised(String($0)) || placeParticles.contains($0.lowercased()) }
    }

    /// A word that starts with a capital, or a particle elided before one ("nell'Emilia", "d'Ascq").
    private static func isCapitalised(_ word: String) -> Bool {
        if word.first?.isUppercase == true { return true }
        guard let apostrophe = word.firstIndex(where: { $0 == "'" || $0 == "\u{2019}" }) else { return false }
        let particle = word[...apostrophe].lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        return placeParticles.contains(particle) && word[word.index(after: apostrophe)...].first?.isUppercase == true
    }

    /// Whether one of an entry's lines may be a heading the vocabulary does not know, left in its section (#454).
    private static func holdsALineThatMayBeAHeading(_ draft: Draft, in section: Section) -> Bool {
        (draft.head + [draft.anchor].compactMap { $0 } + draft.tail + draft.body)
            .contains { section.doubtfulHeadings.contains($0.block.index) }
    }

    /// The lowercase words that link the words of a place's name, besides those of an organisation's.
    private static let placeParticles = EntryVocabulary.linkingParticles.union([
        "am", "an", "im", "ob", "vor", "upon", "on", "sur", "sous", "lès", "les", "los", "las", "al", "sul", "nell'",
        "sull'",
    ])

    private static func append(_ draft: Draft, kind: Kind, order: Order, section: Section, into findings: inout Findings) {
        let byEvidence = PlaceCut.byEvidence(namesPrimary: false, namesSecondary: false, codeFollows: false)
        // An entry with a line that may be a heading is read as before #312: which of its lines is the heading decides
        // its other parts, and it is checked for that line anyway (#454)
        let shortPlace: ShortPlace = holdsALineThatMayBeAHeading(draft, in: section) ? .byItsShape : .byItsLine
        let reading = reading(of: draft, kind: kind, order: order, by: .withSchoolLeaverTitles, places: byEvidence,
                              shortPlace: shortPlace)
        let (primary, secondary) = (reading.primary, reading.secondary)
        // The values come from the place cut by evidence and the short place read by its line; every check the reading
        // by the shape alone gives the same lines (#312), and the cut by the lists alone (#320), stays, on the place or
        // on the entry: a doubt those readings raised is never hidden
        let byItsShape = Self.reading(of: draft, kind: kind, order: order, by: .withSchoolLeaverTitles,
                                      places: byEvidence, shortPlace: .byItsShape)
        let byTheLists = Self.reading(of: draft, kind: kind, order: order, by: .withSchoolLeaverTitles,
                                      places: .byTheLists, shortPlace: .byItsShape)
        // A study keeps the check the reading before the school-leaving titles gives its lines: the new words never
        // hide a doubt that reading raised (#299). The order decides which empty part a piece fills, not whether one
        // is filled, so the section's order serves both readings.
        let isReadByOrderBefore = kind == .education
            && Self.reading(of: draft, kind: kind, order: order, by: .beforeSchoolLeaverTitles, places: .byTheLists,
                            shortPlace: .byItsShape).isReadByOrder
        // An entry has one place: the first; any other place line stays visible. A region after its town joins it
        // (#771).
        let (locations, extra) = placeWithItsRegion(of: reading, in: findings.document)
        var places = locationGroups(locations, in: findings.document)
        let placeByTheLists = locationGroups(byTheLists.locations, in: findings.document).first
        // A place the reading by the shape alone takes and this one drops is a part no word marks, which that reading
        // never checks; where it takes no place, this one takes none either. So the place keeps the check the cut by
        // the lists gives, as before, and the entry keeps the checks of both readings before #312.
        let checkByItsShape = Self.check(of: byItsShape, draft: draft, kind: kind, section: section,
                                         document: findings.document, isReadByOrderBefore: isReadByOrderBefore)
            ?? Self.check(of: byTheLists, draft: draft, kind: kind, section: section, document: findings.document,
                          isReadByOrderBefore: isReadByOrderBefore)
        if places.first?.check == nil, !places.isEmpty { places[0].check = placeByTheLists?.check }
        let location = places.first
        let period = draft.anchor?.period.map { periodValue($0.piece, $0.value) }
        let details = lines(of: extra, in: findings.document) + draft.body.flatMap(\.cells).map { $0.quote() }
        let check = Self.check(of: reading, draft: draft, kind: kind, section: section, document: findings.document,
                               isReadByOrderBefore: isReadByOrderBefore)
            ?? checkByItsShape ?? (location == nil ? placeByTheLists?.check : nil)
        switch kind {
        case .experience:
            var entry = ImportedExperience()
            entry.role = primary?.piece.quote()
            entry.employer = secondary?.piece.quote()
            entry.location = location
            entry.period = period
            entry.details = details
            entry.check = check
            entry.heading = findings.heading(of: section)
            guard entry.role != nil || entry.employer != nil || entry.period != nil else { return unplace(details + places, in: section, &findings) }
            findings.cv.experience.append(entry)
            unplace(Array(places.dropFirst()), in: section, &findings)
        case .education:
            var entry = ImportedEducation()
            entry.degree = primary?.piece.quote()
            entry.school = secondary?.piece.quote()
            entry.location = location
            entry.period = period
            entry.details = details
            entry.check = check
            entry.heading = findings.heading(of: section)
            guard entry.degree != nil || entry.school != nil || entry.period != nil else { return unplace(details + places, in: section, &findings) }
            findings.cv.education.append(entry)
            unplace(Array(places.dropFirst()), in: section, &findings)
        }
    }

    /// The check an entry's parts get when `reading` reads them: a job no heading marks, unsure bounds, a heading the
    /// entry may take, or parts read by their order.
    private static func check(of reading: Reading, draft: Draft, kind: Kind, section: Section, document: SourceDocument,
                              isReadByOrderBefore: Bool) -> CheckReason? {
        let (primary, secondary) = (reading.primary, reading.secondary)
        let (locations, extra) = (reading.locations, reading.extra)
        // Lines that may be another entry's come first, then a line that may be a heading: either may also be why the parts
        // were read by their order
        let takesADoubtfulHeading = holdsALineThatMayBeAHeading(draft, in: section)
            || (draft.inheritsADoubtfulHeading && secondary?.piece == draft.inheritedEmployer)
        // A study read by its words is still unsure where its own lines hold more than its parts: a second school, or a
        // second title a degree word opens, as when two studies without dates are read as one; a degree a comma may
        // have cut, the subjects after "A-Levels in Mathematics" going to the details or the place; or a place taken by
        // its order beside a part of a line no list reads, which a comma cut off and the details took, as a country no
        // list knows (#299). The person checks it, as when its parts were read by their order.
        let holdsASecondStudy = extra.contains { segment in
            let firstWord = segment.piece.words.first.map(String.init) ?? ""
            return segment.part == .secondary || segment.part == .primary && EntryVocabulary.isDegree(firstWord)
        }
        let leavesUnreadText = locations.contains { !$0.isMarked }
            && extra.contains { !$0.isMarked && $0.isCommaPart }
        let cutsTheDegree = primary
            .map { isCutByAComma($0, in: reading.inTheirOrder, document: document) } == true
        let holdsMoreThanItsParts = kind == .education && (holdsASecondStudy || cutsTheDegree || leavesUnreadText)
        // A job no heading marks is checked as a whole: that doubt comes first
        return section.isUnderTheSummary ? .experienceWithoutHeading
            : draft.boundsUnsure ? .entryBoundsUnsure
            : takesADoubtfulHeading ? .headingUnsure
            : reading.isReadByOrder || holdsMoreThanItsParts && primary != nil && secondary != nil
                || isReadByOrderBefore ? .roleOrEmployerByOrder : nil
    }

    /// One quote for each line of the leftover segments: the two sides of a connector are one detail, the connector kept.
    private static func lines(of segments: [Segment], in document: SourceDocument) -> [Sourced<String>] {
        var runs: [(first: Piece, last: Piece)] = []
        for segment in segments {
            if let before = segment.followsConnectorOf, let index = runs.lastIndex(where: { $0.last.span == before }) {
                runs[index].last = segment.piece
            } else {
                runs.append((segment.piece, segment.piece))
            }
        }
        return runs.map { $0.first.span == $0.last.span ? $0.first.quote() : covering($0.first, $0.last, in: document) }
    }

    private static func unplace(_ values: [Sourced<String>], in section: Section, _ findings: inout Findings) {
        for value in values { findings.unplace(value, in: section) }
    }

    /// The places and the details of an entry as `reading` takes them, with the parts after its place's town that make
    /// one place with it (#771). After a connector each part after the employer is read alone, so in "Nurse at Harbor
    /// Clinic, Akron, Ohio, USA" the region the lists know only as a region went to the details and the country made a
    /// second place. The run of parts that follows the town, each after a comma alone, joins it where it is a region or
    /// a country the lists name, then at most a sovereign country, and the place reader reads the town and it as one
    /// place, as it reads a line that ends so; that reader refuses a part that names a role or an organisation. A
    /// region's code joins only with evidence that it names the town's region (`Places.isRegion`): "OR" in "London,
    /// OR" may be an operating room. Any other run stays where it is: "Ohio, Kentucky and Indiana" or "Texas, Ohio" may
    /// start the details. The place grows by exactly the run or nothing changes, and the entry keeps `reading`'s
    /// checks.
    private static func placeWithItsRegion(of reading: Reading,
                                           in document: SourceDocument) -> (locations: [Segment], extra: [Segment]) {
        let unchanged = (reading.locations, reading.extra)
        guard let place = locationRuns(reading.locations, in: document).first, let town = place.last else {
            return unchanged
        }
        var after: [Segment] = []
        var end = town.piece
        for segment in (reading.extra + reading.locations).sorted(by: { $0.piece.span < $1.piece.span })
        where segment.piece.span.lowerBound >= end.span.upperBound {
            guard isACommaAlone(between: end, and: segment.piece, in: document) else { break }
            after.append(segment)
            end = segment.piece
        }
        guard (1...2).contains(after.count),
              Places.isRegion(after[0].piece.text, of: town.piece.text, before: after.dropFirst().first?.piece.text),
              after.count == 1 || Places.isSovereignCountry(after[1].piece.text),
              placeStart(in: (place + after).flatMap { $0.piece.split(by: [", "]) }, by: .withSchoolLeaverTitles)?
                  .start == 0 else { return unchanged }
        let joined = after.filter { $0.part != .location }.map { segment in
            var location = segment
            location.part = .location
            return location
        }
        let locations = reading.locations + joined
        let grown = SourceSpan(place[0].piece.span.lowerBound, end.span.upperBound)
        guard locationGroups(locations, in: document).first?.spans == [grown] else { return unchanged }
        return (locations, reading.extra.filter { segment in !joined.contains { $0.piece.span == segment.piece.span } })
    }

    /// Whether only a comma, with spaces about it, parts two pieces of a line.
    private static func isACommaAlone(between first: Piece, and second: Piece, in document: SourceDocument) -> Bool {
        document.text(of: SourceSpan(first.span.upperBound, second.span.lowerBound)).filter { $0 != " " } == ","
    }

    /// The places of an entry, in order: one quote for each run of location segments that only a separator parts, so
    /// "Leeds, United Kingdom" is one place and the same two on two lines are two. A place with an unsure part is to be
    /// checked.
    private static func locationGroups(_ segments: [Segment], in document: SourceDocument) -> [Sourced<String>] {
        locationRuns(segments, in: document).map { group in
            let check: CheckReason? = group.contains(where: \.isUnsure) ? .locationByPosition : nil
            var span = SourceSpan(group[0].piece.span.lowerBound, group[group.count - 1].piece.span.upperBound)
            // A place in brackets after a city keeps the bracket that closes it: "Hamburg (fully remote)" (#320)
            let text = document.text(of: span)
            if text.filter({ $0 == "(" }).count > text.filter({ $0 == ")" }).count,
               document.text(of: SourceSpan(span.upperBound, span.upperBound + 1)) == ")" {
                span = SourceSpan(span.lowerBound, span.upperBound + 1)
            }
            return Sourced(value: document.text(of: span), spans: [span], check: check)
        }
    }

    /// The runs of location segments that only a separator parts, in the order of the text.
    private static func locationRuns(_ segments: [Segment], in document: SourceDocument) -> [[Segment]] {
        var runs: [[Segment]] = []
        for segment in segments.sorted(by: { $0.piece.span < $1.piece.span }) {
            if let last = runs.last?.last, !hasContentBetween(last.piece, segment.piece, in: document) {
                runs[runs.count - 1].append(segment)
            } else {
                runs.append([segment])
            }
        }
        return runs
    }

    /// Whether a comma may cut the degree short: a comma comes between it and the next part, and that part is not,
    /// whole, the school, a date or a single place a list knows by name. "Physics and Chemistry" after "A-Levels in
    /// Mathematics" goes to the details, into the place a region or a country ends ("Physics and Chemistry, Ohio"), or
    /// into the school a connector joins ("Physics and Chemistry at Kingsway Sixth Form College").
    /// The safe way to fail: a grade or honours that read right after the comma are checked too ("Abitur, Note 1,3").
    private static func isCutByAComma(_ degree: Segment, in segments: [Segment], document: SourceDocument) -> Bool {
        guard let index = segments.firstIndex(where: { $0.piece.span == degree.piece.span }),
              segments.indices.contains(index + 1) else { return false }
        let next = segments[index + 1]
        let between = document.text(of: SourceSpan(degree.piece.span.upperBound, next.piece.span.lowerBound))
        // A number no part took between the two is the date or the duration the entry read
        guard between.contains(","), !between.contains(where: \.isNumber) else { return false }
        let isTheSchool = next.part == .secondary && namesTheSchoolWhole(next.piece)
        let isOnePlace = !next.piece.text.contains(",") && Places.isPlaceNameOnly(next.piece.text)
        return !isTheSchool && !isOnePlace
    }

    /// Whether a school's part names the school whole, in a shape that cannot hold subjects or a grade a comma cut off
    /// the degree (#763): its first school word, with the words of its level before it ("High School"), opens it,
    /// whatever follows ("Università di Bologna", "University of Texas at Austin"), or one or two words that may only
    /// name a school stand before them, with no mark or digit between (`EntryVocabulary.mayNameASchool`: "Stanford
    /// University", "Johns Hopkins University", "Lincoln High School"). A subject of study is one only as the school's
    /// own field, right before an English or German school word ("Theatre Academy", "Juilliard Drama School"): past a
    /// word of the name, or before a school word of the languages that write the field after it, it was cut off the
    /// degree ("Physics Lakewood University", "Fisica Università di Bologna", #773). No list of what may not stand
    /// there is ever whole ("Physics from", "PHYSICS @", "Mathematik zu"), so any other shape keeps the study's check,
    /// the safe way: a study read right may gain one ("Duke University", "London School of Economics", "Harvard
    /// Business School"), and a cut one does not lose it for a word no list holds.
    private static func namesTheSchoolWhole(_ school: Piece) -> Bool {
        let text = school.text
        let words = text.words
        guard var first = words.firstIndex(where: { EntryVocabulary.isSchool(String($0)) }) else { return false }
        let schoolWord = words[first]
        while first > words.startIndex, EntryVocabulary.isLevelOfASchool(words[first - 1]) { first -= 1 }
        let name = words[..<first]
        let field = EntryVocabulary.followsItsField(schoolWord)
            ? name.reversed().prefix(while: EntryVocabulary.mayNameTheFieldOfASchool).count : 0
        return name.count <= wordsOfANameBeforeTheSchoolWord
            && text[..<words[first].startIndex].allSatisfy { $0.isLetter || $0.isWhitespace }
            && name.dropLast(field).allSatisfy(EntryVocabulary.mayNameASchool)
    }

    /// The most words a school's name has before its school word in the shape that spares the study its check: "Johns
    /// Hopkins University". Subjects that a connector joins to a named school take three or more ("Physics from
    /// Lakewood University").
    private static let wordsOfANameBeforeTheSchoolWord = 2

    /// Whether a letter, a digit or a line break comes between two pieces.
    private static func hasContentBetween(_ first: Piece, _ second: Piece, in document: SourceDocument) -> Bool {
        document.text(of: SourceSpan(first.span.upperBound, second.span.lowerBound)).contains { $0.isLetter || $0.isNumber || $0 == "\n" || $0 == "\t" }
    }

    /// One quote from the start of `first` to the end of `last`, in one line.
    private static func covering(_ first: Piece, _ last: Piece, in document: SourceDocument, check: CheckReason? = nil) -> Sourced<String> {
        let span = SourceSpan(first.span.lowerBound, last.span.upperBound)
        return Sourced(value: document.text(of: span), spans: [span], check: check)
    }

    static func periodValue(_ piece: Piece, _ period: ImportedPeriod) -> Sourced<ImportedPeriod> {
        var check: CheckReason?
        if period.end == .unstated {
            check = .periodOpenEnd
        } else if !isReadable(period) {
            check = .periodUnreadable
        }
        return Sourced(value: period, spans: [piece.span], reading: .period, check: check)
    }

    /// Whether the CV's own period rule accepts the period (R6).
    static func isReadable(_ period: ImportedPeriod) -> Bool {
        guard let end = period.end else { return PartialDate(year: period.start.year, month: period.start.month) != nil }
        let start = (year: period.start.year, month: period.start.month)
        do {
            switch end {
            case .current: return try Period.make(start: start, end: nil, current: true) != nil
            case .date(let date): return try Period.make(start: start, end: (date.year, date.month), current: false) != nil
            case .unstated: return try Period.make(start: start, end: nil, current: false) != nil
            }
        } catch {
            return false
        }
    }

    // MARK: Labelled rows

    private static func readLabelled(_ lines: [Line], section: Section, kind: Kind, into findings: inout Findings) {
        // Nothing in the rows leaves text out: what a row's period leaves over is asked of the text left out before it
        let leftOut = SpanIndex(findings.leftOut.compactMap(\.span))
        var entries: [[(EntryVocabulary.EntryLabel?, [Piece])]] = []
        var current: [(EntryVocabulary.EntryLabel?, [Piece])] = []
        // The entries that hold a line that may be a heading the vocabulary does not know (#454), by their place
        var doubtful: Set<Int> = []
        var currentIsDoubtful = false
        var toCheck: Set<Int> = []
        var currentIsToCheck = false
        var pendingLabel: EntryVocabulary.EntryLabel?
        var pendingIsDoubtful = false
        for line in lines {
            var label = line.label
            var values = line.label == nil ? line.cells : line.labelValue
            let isDoubtful = section.doubtfulHeadings.contains(line.block.index)
            if label != nil && values.isEmpty {
                pendingLabel = label
                pendingIsDoubtful = isDoubtful
                continue
            }
            if label == nil, let pending = pendingLabel {
                label = pending
                values = line.cells
            }
            let rowIsDoubtful = isDoubtful || (pendingLabel != nil && pendingIsDoubtful)
            pendingLabel = nil
            pendingIsDoubtful = false
            let opensEntry = line.opensRow ?? (label == .period
                || (label == .employer && current.contains { $0.0 == .employer })
                || (label == .school && current.contains { $0.0 == .school }))
            if opensEntry && !current.isEmpty {
                if currentIsDoubtful { doubtful.insert(entries.count) }
                if currentIsToCheck { toCheck.insert(entries.count) }
                entries.append(current)
                current = []
                currentIsDoubtful = false
                currentIsToCheck = false
            }
            current.append((label, values))
            currentIsDoubtful = currentIsDoubtful || rowIsDoubtful
            currentIsToCheck = currentIsToCheck || line.isToCheck
        }
        if !current.isEmpty {
            if currentIsDoubtful { doubtful.insert(entries.count) }
            if currentIsToCheck { toCheck.insert(entries.count) }
            entries.append(current)
        }

        for (place, rows) in entries.enumerated() {
            var period: Sourced<ImportedPeriod>?
            var primary: Piece?
            var secondary: Piece?
            var location: Sourced<String>?
            var details: [Sourced<String>] = []
            // An entry has one value for each of its parts; any other value of a row is kept as a detail, and a second
            // place or period stays visible as text not imported
            func setLocation(_ value: Sourced<String>) {
                if location == nil { location = value } else { findings.unplace(value, in: section) }
            }
            for (label, values) in rows {
                switch label {
                case .period:
                    // The column names the cell a period, so a range after a software name ("Unity 9.10 – 9.12") is read
                    // as one, as a free line would be; the row bounds the entry, so no boundary is in doubt, and the name
                    // stays visible as text not imported
                    if period == nil, let value = values.first,
                       let match = DateReader.periods(in: value.text).first
                        ?? DateReader.periods(in: value.text, readsSoftwareRanges: true).first {
                        period = periodValue(value.sub(match.range), match.period)
                        for rest in value.removing([match.range]) where !leftOut.holds(rest.span) { findings.unplace(rest, in: section) }
                        for rest in values.dropFirst() { findings.unplace(rest, in: section) }
                    } else {
                        details += values.map { $0.quote(check: .periodUnreadable) }
                    }
                case .employer, .school:
                    guard secondary == nil, let first = values.first else {
                        details += values.map { $0.quote() }
                        continue
                    }
                    let parts = first.split(by: [", "])
                    secondary = parts.first
                    if parts.count > 1, let second = parts.dropFirst().first, let last = parts.last {
                        setLocation(covering(second, last, in: findings.document))
                    }
                    for rest in values.dropFirst() { findings.unplace(rest, in: section) }
                case .role, .qualification:
                    if primary == nil { primary = values.first } else { details += values.prefix(1).map { $0.quote() } }
                    details += values.dropFirst().map { $0.quote() }
                case .location:
                    if let first = values.first { setLocation(first.quote()) }
                    for rest in values.dropFirst() { findings.unplace(rest, in: section) }
                case .sector, .duties, .subjects, .level, nil:
                    details += values.map { $0.quote() }
                }
            }
            switch kind {
            case .experience:
                var entry = ImportedExperience()
                entry.role = primary?.quote()
                entry.employer = secondary?.quote()
                entry.location = location
                entry.period = period
                entry.details = details
                entry.heading = findings.heading(of: section)
                entry.check = doubtful.contains(place) ? .headingUnsure : (toCheck.contains(place) ? .roleOrEmployerByOrder : nil)
                findings.cv.experience.append(entry)
            case .education:
                var entry = ImportedEducation()
                entry.degree = primary?.quote()
                entry.school = secondary?.quote()
                entry.location = location
                entry.period = period
                entry.details = details
                entry.heading = findings.heading(of: section)
                entry.check = doubtful.contains(place) ? .headingUnsure : (toCheck.contains(place) ? .roleOrEmployerByOrder : nil)
                findings.cv.education.append(entry)
            }
        }
    }
}
