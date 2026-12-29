// MARK: - Sections

/// A section of the CV: its heading, if any, and its blocks in reading order.
struct Section: Equatable {
    var kind: SectionKind
    var heading: SourceBlock?
    var blocks: [SourceBlock]
    /// The languages whose vocabulary the heading is from.
    var languages: Set<CVLanguage>
    /// The heading is one of the first level in the shape of a name that closed the head: it could have been the name
    /// (#301), so the name the head gives is to be checked.
    var headingCouldBeTheName = false
    /// The indices of the blocks that may be a heading the vocabulary does not know, left in the section (#454): the
    /// entry that takes one is to be checked.
    var doubtfulHeadings: Set<Int> = []

    /// Which neighbour a line of dates alone belongs to, by the index of its block, where the section was split into runs by
    /// `StudiesAndCertifications` (#461): the reader of a run follows that choice instead of deciding again. Empty for a
    /// section that was not split.
    var dateOwners: [Int: DateOwner] = [:]

    /// The entry a line of dates alone dates: the one above it or the one below it.
    enum DateOwner: Equatable { case above, below }

    /// The kinds the heading joins ("Education & Certifications"), when it joins two or more; empty otherwise.
    var parts: Set<SectionKind> = []

    /// The section is the jobs a summary held after its own sentences, in a CV whose heading over its jobs is missing
    /// (#688): no heading marks them, and each is to be checked.
    var isUnderTheSummary = false

    /// The indices of the lines in the shape of a name that the section, a list, kept as its items where the rule for
    /// LinkedIn's sidebar alone would open a head (#777): a value of a list that such a head would take is to be
    /// checked (`KeptHeadLines`).
    var keptHeadLines: Set<Int> = []

    /// What the heading is in the text: its block, or, when a row of cells opens the section, its first cell.
    var headingSpan: SourceSpan? {
        guard let heading else { return nil }
        return heading.cells.count > 1 && blocks.first?.index == heading.index ? heading.cells[0] : heading.span
    }

    /// The heading as the CV writes it, without the values a heading row also holds; nil when the section has none.
    func headingText(in document: SourceDocument) -> String? {
        headingSpan.map { document.text(of: $0) }
    }

    /// The cells of a block of the section: a heading row that also holds the section's first value, as the formato
    /// europeo's "CAPACITÀ E COMPETENZE TECNICHE | …", gives only its value.
    func cells(of block: SourceBlock, in document: SourceDocument) -> [Piece] {
        let cells = Piece.cells(of: block, in: document)
        return block.index == heading?.index ? Array(cells.dropFirst()) : cells
    }
}

/// Splits the document into sections at its headings (ADR 0027).
enum SectionSegmenter {

    /// - Throws: `LimitReached` with its steps when looking again at the head for each heading that could be the name, or
    ///   at the lines of a summary for jobs without a heading, would pass the budget of `work`, and `CancellationError`
    ///   once the task is cancelled.
    static func sections(of document: SourceDocument, work: inout AnalysisWork) throws -> [Section] {
        try sections(of: document, keepingListItems: true, work: &work)
    }

    /// The sections. A line in the shape of a name under a list, a few lines before the profile's heading, after a head
    /// that holds the name, stays one of the list's items when `keepingListItems` (#777); otherwise it opens a head, as
    /// the rule for LinkedIn's sidebar alone reads it: the head such kept lines would make (`KeptHeadLines`).
    static func sections(
        of document: SourceDocument, keepingListItems: Bool, work: inout AnalysisWork
    ) throws -> [Section] {
        var sections: [Section] = [Section(kind: .header, heading: nil, blocks: [], languages: [])]
        var column = document.blocks.first?.column
        var readings = HeaderReader.HeadReadings()
        let look = try HeadingLook(of: document, work: &work)
        for (position, block) in document.blocks.enumerated() {
            // A second column starts with its own head: a sidebar that opens with the contacts
            if block.column != column {
                column = block.column
                sections.append(Section(kind: .header, heading: nil, blocks: [], languages: []))
            }
            let firstCell = document.text(ofCell: 0, in: block)
            // LinkedIn's PDF copied as text gives its sidebar first: the profile starts at the name, a few lines before
            // its summary or experience. The name is told by its shape, whatever its words: the head weighs it (#301).
            // A heading of the first level, after a name of the head that its contacts follow, opens a section instead,
            // as in the head ("Anna Weber / ## Contact / person@example.com / # University Projects / ## Experience").
            // Under a list after the person's name, the line is the list's (#777), and what the head it could start
            // would take of the lists is to be checked.
            if sidebarKinds.contains(sections[sections.count - 1].kind), block.cells.count == 1, HeaderReader.hasNameShape(firstCell),
               let profile = profileHeading(after: position, in: document) {
                if try !keepingListItems || opensAHead(
                    at: position, before: profile, under: sections, in: document, readings: &readings, work: &work
                ) {
                    if case .heading(1) = block.kind,
                       try contactsAfterAName(
                        in: sections.filter { headKinds.contains($0.kind) }, column: block.column, document: document,
                        readings: &readings, work: &work
                       ) {
                        sections.append(Section(
                            kind: .unknown, heading: block, blocks: [], languages: [], headingCouldBeTheName: true
                        ))
                    } else {
                        sections.append(Section(kind: .header, heading: nil, blocks: [block], languages: []))
                    }
                    continue
                }
                sections[sections.count - 1].keptHeadLines.insert(block.index)
            }
            if SectionVocabulary.isLanguageLabel(firstCell) {
                // A Europass row such as "Madrelingua | Italiano" opens the languages and stays in them
                if sections[sections.count - 1].kind != .languages {
                    sections.append(Section(kind: .languages, heading: nil, blocks: [], languages: []))
                }
                sections[sections.count - 1].blocks.append(block)
                continue
            }
            if block.cells.count > 1, block.kind != .listItem, block.kind != .tableHeader,
               let match = SectionVocabulary.kind(ofHeading: firstCell), firstCell.words.count <= SectionVocabulary.maximumWords {
                // A heading in the first cell of a row, its section's first value in the others
                sections.append(Section(kind: match.kind, heading: block, blocks: [block], languages: match.languages, parts: match.parts))
                continue
            }
            // The person's title in capitals, between the name and the contacts: a line of the head (#983)
            if try sections.count == 1 && TitleInCapitals.stands(
                at: position, under: sections[0], in: document, readings: &readings, work: &work
            ) {
                sections[0].blocks.append(block)
                continue
            }
            if let opening = try heading(
                block, in: document, isFirst: sections.count == 1 && sections[0].blocks.isEmpty,
                headIn: headKinds.contains(sections[sections.count - 1].kind) ? sections : nil, readings: &readings, work: &work
            ) {
                sections.append(Section(
                    kind: opening.match.kind, heading: block, blocks: [], languages: opening.match.languages,
                    headingCouldBeTheName: opening.couldBeTheName, parts: opening.match.parts
                ))
                continue
            }
            // A group's label ("Qualities", "Trade skills") with no language in it, after a group called "Languages" that
            // came inside the skills: the languages end there (#305)
            if sections[sections.count - 1].kind == .languages, sections.count >= 2, sections[sections.count - 2].kind == .skills, block.kind != .listItem, block.cells.count == 1,
               SkillGroups.reopensSkills(
                firstCell, following: document.blocks.dropFirst(position + 1).first.map { document.text(of: $0.span) }
               ) {
                sections.append(Section(kind: .skills, heading: block, blocks: [], languages: []))
                continue
            }
            // A heading the vocabulary does not know, drawn as the ones it knows: its lines stay visible (#454). One that
            // may as well be the employer of a job stays in the jobs and the studies, where its entry is to be checked; one
            // with a word of an entry opens nothing elsewhere either, as no other section reads roles or employers (#466)
            let current = sections[sections.count - 1]
            if !headKinds.contains(current.kind) {
                switch try look.reading(block, at: position, after: current, in: document, work: &work) {
                case .heading:
                    sections.append(Section(kind: .unknown, heading: block, blocks: [], languages: []))
                    continue
                case .doubtful where entryKinds.contains(current.kind), .wordOfAnEntry where entryKinds.contains(current.kind):
                    sections[sections.count - 1].doubtfulHeadings.insert(block.index)
                case .doubtful:
                    sections.append(Section(kind: .unknown, heading: block, blocks: [], languages: []))
                    continue
                case .wordOfAnEntry, .partOfTheSection:
                    break
                }
            }
            sections[sections.count - 1].blocks.append(block)
        }
        return try JobsUnderTheSummary.split(sections.filter { $0.heading != nil || !$0.blocks.isEmpty }, in: document, work: &work)
    }

    private static let sidebarKinds: Set<SectionKind> = [.personal, .skills, .languages, .certifications]

    /// The sections the head of the CV is read from.
    private static let headKinds: Set<SectionKind> = [.header, .personal]

    /// The sections read as entries with an employer or a school, where a line in capitals may be either.
    private static let entryKinds: Set<SectionKind> = [.experience, .education]

    /// Whether the contacts of the head follow a name, read from the head's `sections`: the head is read again for each
    /// heading of the first level that has the shape of a name, which the head grows by when it is no section's. A block of
    /// the head is read once (`readings`), and each look at the head counts a few steps for each of its blocks, whatever
    /// they are (R8).
    private static func contactsAfterAName(
        in headSections: [Section], column: Int?, document: SourceDocument,
        readings: inout HeaderReader.HeadReadings, work: inout AnalysisWork
    ) throws -> Bool {
        try work.count(headSections.count)
        let head = headSections.flatMap(\.blocks).filter { $0.column == column }
        return try follows(head, in: document, readings: &readings, work: &work)
    }

    private static func follows(
        _ head: [SourceBlock], in document: SourceDocument, readings: inout HeaderReader.HeadReadings, work: inout AnalysisWork
    ) throws -> Bool {
        try work.count(head.count * HeaderReader.HeadReadings.stepsToLook)
        try readings.read(head, in: document, work: &work)
        return HeaderReader.contactsAfterAName(head, in: document, readings: &readings) != nil
    }

    /// The blocks of the head that a block of `column` closes, in order: the head's sections at the end, in that column.
    private static func headBlocks(of sections: [Section], in column: Int?) -> [SourceBlock] {
        let head = sections.reversed().prefix { headKinds.contains($0.kind) }.reversed()
        return head.flatMap(\.blocks).filter { $0.column == column }
    }

    /// The position of a summary or an experience heading within the four blocks after `position`, if one follows.
    private static func profileHeading(after position: Int, in document: SourceDocument) -> Int? {
        document.blocks.indices.dropFirst(position + 1).prefix(4).first { index in
            let block = document.blocks[index]
            guard block.cells.count == 1, let kind = SectionVocabulary.kind(ofHeading: document.text(of: block.span))?.kind else { return false }
            return kind == .summary || kind == .experience
        }
    }

    /// The lists of short items, one a line, where a line in the shape of a name is an item like the others.
    private static let listKinds: Set<SectionKind> = [.skills, .languages, .certifications]

    /// Whether the line at `position`, in the shape of a name under a section of the sidebar and a few lines before the
    /// profile's heading at `profile`, opens a head of its own (#777). Under the contacts it does, and under a list
    /// while the head holds no name: LinkedIn's text gives its sidebar first and the person's name after it. Under a
    /// list after a head that holds the person's name, the line is one of the list's ("Anna Weber /
    /// person@example.com / Skills / Project Management / Data Analysis / Experience"), unless a line from it to the
    /// profile's heading holds a contact or a labelled personal detail: the head of a second person, which opens a head
    /// as before. A line the text marks as a heading keeps that reading (#301). The blocks of the head and the lines up
    /// to the heading are read once (`readings`), and each look counts a few steps for each of them (R8).
    private static func opensAHead(
        at position: Int, before profile: Int, under sections: [Section], in document: SourceDocument,
        readings: inout HeaderReader.HeadReadings, work: inout AnalysisWork
    ) throws -> Bool {
        guard let list = sections.last, listKinds.contains(list.kind) else { return true }
        if case .heading = document.blocks[position].kind { return true }
        let head = sections.filter { headKinds.contains($0.kind) }.flatMap(\.blocks)
        let ahead = Array(document.blocks[position..<profile])
        try work.count((head.count + ahead.count) * HeaderReader.HeadReadings.stepsToLook)
        try readings.read(head + ahead, in: document, work: &work)
        guard HeaderReader.holdsAName(head, in: document, readings: &readings) else { return true }
        return HeaderReader.holdsAPersonalDetail(ahead, in: document, readings: &readings)
    }

    /// The section a block opens, if it is a heading: a heading of the vocabulary, alone in its block; or one the
    /// vocabulary does not know but the text marks as a heading. In the head, given as the sections so far when the
    /// block comes in it, a heading of the first level with the shape of a name is the name, whatever its words
    /// ("# Thomas Kiel" after the contacts), unless the head already holds a line in the shape of a name that its
    /// contacts follow: the shape tells a name from a heading no better than the words, so the heading then opens a
    /// section ("Anna Weber / person@example.com / # University Projects", #301). Such a heading could still have been
    /// the name ("Greater Wexby / person@example.com / # Anna Weber"), and the section says so. After the head it is a
    /// heading.
    private static func heading(
        _ block: SourceBlock, in document: SourceDocument, isFirst: Bool, headIn sections: [Section]?,
        readings: inout HeaderReader.HeadReadings, work: inout AnalysisWork
    ) throws -> (match: SectionVocabulary.Match, couldBeTheName: Bool)? {
        guard block.kind != .listItem, block.kind != .tableHeader else { return nil }
        let cells = block.cells.map { document.text(of: $0) }
        let nonEmpty = cells.filter { !$0.isEmpty }
        guard nonEmpty.count == 1, let text = nonEmpty.first else { return nil }
        if text.words.count <= SectionVocabulary.maximumWords, let match = SectionVocabulary.kind(ofHeading: text) {
            return (match, false)
        }
        guard !isFirst, isMarkedAsHeading(block, text: text) else { return nil }
        // The name at the top of a chat answer, after its opening sentence, the contacts or the document's title
        var couldBeTheName = false
        if case .heading(1) = block.kind, let sections, HeaderReader.hasNameShape(text) {
            // The head is gathered and read again only here, for a heading that could be the name
            let head = headBlocks(of: sections, in: block.column)
            guard try follows(head, in: document, readings: &readings, work: &work) else { return nil }
            couldBeTheName = true
        }
        return (SectionVocabulary.Match(kind: .unknown, languages: []), couldBeTheName)
    }

    /// A heading the vocabulary does not know: a Markdown heading of level 1 or 2 that is not the name at the top, or
    /// a short line in capitals that the PDF draws bold or large.
    private static func isMarkedAsHeading(_ block: SourceBlock, text: String) -> Bool {
        if case .heading(let level) = block.kind, level <= 2 { return true }
        return block.isEmphasized && block.frame != nil && HeadingLook.isCapitals(text) && text.words.count <= 4
            && !text.contains(where: \.isNumber)
            && DateReader.periods(in: text).isEmpty
    }

    // MARK: Language

    /// The language the CV is written in, from the vocabulary of its headings, and from its common words when the
    /// headings leave it open. Nil when nothing tells.
    static func language(of sections: [Section], in document: SourceDocument) -> CVLanguage? {
        var scores: [CVLanguage: Double] = [:]
        for section in sections where !section.languages.isEmpty {
            for language in section.languages { scores[language, default: 0] += 1 / Double(section.languages.count) }
        }
        var words: [CVLanguage: Double] = [:]
        for word in document.text.words.map({ $0.folded }) {
            for (language, common) in SectionVocabulary.commonWords where common.contains(word) { words[language, default: 0] += 1 }
        }
        let total = words.values.reduce(0, +)
        if total > 0 {
            for (language, count) in words { scores[language, default: 0] += count / total }
        }
        let ranked = scores.sorted { $0.value > $1.value }
        guard let best = ranked.first, best.value > 0 else { return nil }
        if ranked.count > 1, ranked[1].value == best.value { return nil }
        return best.key
    }
}
