/// Why the person is asked to check an entry: what about one reading of its lines is in doubt.
struct EntryCheck {
    typealias Segment = EntryParts.Segment

    let section: Section
    let kind: EntryReader.Kind
    let document: SourceDocument

    /// The check an entry's parts get when `reading` reads them: a job no heading marks, unsure bounds, a heading the
    /// entry may take, or parts read by their order.
    func reason(for reading: EntryReading, of draft: EntryReader.Draft, isReadByOrderBefore: Bool) -> CheckReason? {
        // Lines that may be another entry's come first, then a line that may be a heading: either may also be why the
        // parts were read by their order
        let takesADoubtfulHeading = draft.holdsALineThatMayBeAHeading(in: section)
            || (draft.inheritsADoubtfulHeading && reading.secondary?.piece == draft.inheritedEmployer)
        // A job no heading marks is checked as a whole: that doubt comes first
        return section.isUnderTheSummary ? .experienceWithoutHeading
            : draft.boundsUnsure ? .entryBoundsUnsure
            : takesADoubtfulHeading ? .headingUnsure
            : reading.isReadByOrder || isReadByOrderBefore || kind == .education && holdsMoreThanItsParts(reading)
                ? .roleOrEmployerByOrder : nil
    }

    /// A study read by its words is still unsure where its own lines hold more than its parts: a second school, or a
    /// second title a degree word opens, as when two studies without dates are read as one; a degree a comma may have
    /// cut, the subjects after "A-Levels in Mathematics" going to the details or the place; or a place taken by its
    /// order beside a part of a line no list reads, which a comma cut off and the details took, as a country no list
    /// knows (#299). The person checks it, as when its parts were read by their order.
    private func holdsMoreThanItsParts(_ study: EntryReading) -> Bool {
        guard let degree = study.primary, study.secondary != nil else { return false }
        let holdsASecondStudy = study.extra.contains { segment in
            let firstWord = segment.piece.words.first.map(String.init) ?? ""
            return segment.part == .secondary || segment.part == .primary && EntryVocabulary.isDegree(firstWord)
        }
        let leavesUnreadText = study.locations.contains { !$0.isMarked }
            && study.extra.contains { !$0.isMarked && $0.isCommaPart }
        return holdsASecondStudy || leavesUnreadText || isCutByAComma(degree, in: study.inTheirOrder)
    }

    /// Whether a comma may cut the degree short: a comma comes between it and the next part, and that part is not,
    /// whole, the school, a date or a single place a list knows by name. "Physics and Chemistry" after "A-Levels in
    /// Mathematics" goes to the details, into the place a region or a country ends ("Physics and Chemistry, Ohio"), or
    /// into the school a connector joins ("Physics and Chemistry at Kingsway Sixth Form College").
    /// The safe way to fail: a grade or honours that read right after the comma are checked too ("Abitur, Note 1,3").
    private func isCutByAComma(_ degree: Segment, in segments: [Segment]) -> Bool {
        guard let index = segments.firstIndex(where: { $0.piece.span == degree.piece.span }),
              segments.indices.contains(index + 1) else { return false }
        let next = segments[index + 1]
        let between = document.text(of: SourceSpan(degree.piece.span.upperBound, next.piece.span.lowerBound))
        // A number no part took between the two is the date or the duration the entry read
        guard between.contains(","), !between.contains(where: \.isNumber) else { return false }
        let isTheSchool = next.part == .secondary && Self.namesTheSchoolWhole(next.piece)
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
}

extension EntryReader.Draft {
    /// Whether one of the entry's lines may be a heading the vocabulary does not know, left in its section (#454).
    func holdsALineThatMayBeAHeading(in section: Section) -> Bool {
        (partLines + body).contains { section.doubtfulHeadings.contains($0.block.index) }
    }
}
