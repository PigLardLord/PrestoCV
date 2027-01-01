/// Builds the entry of a job or a study from its lines and adds it to the CV (ADR 0027): the values of one reading of
/// the lines, with the checks of every reading that raises a doubt.
struct EntryBuilder {
    typealias Draft = EntryReader.Draft
    typealias Segment = EntryParts.Segment

    let section: Section
    let kind: EntryReader.Kind
    let order: EntryReading.Order

    /// Adds the entry of the draft to the CV. A draft with no main part and no period is no entry: its text stays
    /// visible as text not imported, and so does every place after the entry's first.
    func append(_ draft: Draft, into findings: inout Findings) {
        let parts = parts(of: draft, in: findings.document)
        guard parts.primary != nil || parts.secondary != nil || parts.period != nil else {
            return unplace(parts.details + parts.places, into: &findings)
        }
        let heading = findings.heading(of: section)
        switch kind {
        case .experience:
            findings.cv.experience.append(ImportedExperience(
                role: parts.primary, employer: parts.secondary, location: parts.places.first,
                period: parts.period, details: parts.details, check: parts.check, heading: heading
            ))
        case .education:
            findings.cv.education.append(ImportedEducation(
                degree: parts.primary, school: parts.secondary, location: parts.places.first,
                period: parts.period, details: parts.details, check: parts.check, heading: heading
            ))
        }
        unplace(parts.places.dropFirst(), into: &findings)
    }

    private func unplace(_ values: some Sequence<Sourced<String>>, into findings: inout Findings) {
        for value in values { findings.unplace(value, in: section) }
    }

    // MARK: The parts of an entry

    private struct Parts {
        /// The role or the degree.
        let primary: Sourced<String>?
        /// The employer or the school.
        let secondary: Sourced<String>?
        /// The entry has one place, the first.
        let places: [Sourced<String>]
        let period: Sourced<ImportedPeriod>?
        let details: [Sourced<String>]
        let check: CheckReason?
    }

    private func parts(of draft: Draft, in document: SourceDocument) -> Parts {
        let byEvidence = EntryParts.PlaceCut.byEvidence(namesPrimary: false, namesSecondary: false, codeFollows: false)
        // An entry with a line that may be a heading is read as before #312: which of its lines is the heading decides
        // its other parts, and it is checked for that line anyway (#454)
        let shortPlace: EntryReading.ShortPlace = draft.holdsALineThatMayBeAHeading(in: section)
            ? .byItsShape : .byItsLine
        let reading = read(draft, places: byEvidence, shortPlace: shortPlace)
        // The values come from the place cut by evidence and the short place read by its line; every check the reading
        // by the shape alone gives the same lines (#312), and the cut by the lists alone (#320), stays, on the place or
        // on the entry: a doubt those readings raised is never hidden
        let byItsShape = read(draft, places: byEvidence, shortPlace: .byItsShape)
        let byTheLists = read(draft, places: .byTheLists, shortPlace: .byItsShape)
        // A study keeps the check the reading before the school-leaving titles gives its lines: the new words never
        // hide a doubt that reading raised (#299). The order decides which empty part a piece fills, not whether one
        // is filled, so the section's order serves both readings.
        let isReadByOrderBefore = kind == .education
            && read(draft, by: .beforeSchoolLeaverTitles, places: .byTheLists, shortPlace: .byItsShape).isReadByOrder
        // An entry has one place: the first; any other place line stays visible. A region after its town joins it
        // (#771).
        let entryPlaces = EntryPlaces(document: document)
        let (locations, extra) = entryPlaces.withTheRegion(
            of: reading, by: EntryParts(kind: kind, by: .withSchoolLeaverTitles))
        var places = entryPlaces.quotes(of: locations)
        let placeByTheLists = entryPlaces.quotes(of: byTheLists.locations).first
        // A place the reading by the shape alone takes and this one drops is a part no word marks, which that reading
        // never checks; where it takes no place, this one takes none either. So the place keeps the check the cut by
        // the lists gives, as before, and the entry keeps the checks of both readings before #312.
        let entryCheck = EntryCheck(section: section, kind: kind, document: document)
        let reason = { (reading: EntryReading) in
            entryCheck.reason(for: reading, of: draft, isReadByOrderBefore: isReadByOrderBefore)
        }
        if places.first?.check == nil, !places.isEmpty { places[0].check = placeByTheLists?.check }
        return Parts(
            primary: reading.primary?.piece.quote(), secondary: reading.secondary?.piece.quote(), places: places,
            period: draft.anchor?.period.map { $0.value.quoted(from: $0.piece) },
            details: lines(of: extra, in: document) + draft.body.flatMap(\.cells).map { $0.quote() },
            check: reason(reading) ?? reason(byItsShape) ?? reason(byTheLists)
                ?? (places.isEmpty ? placeByTheLists?.check : nil)
        )
    }

    private func read(_ draft: Draft, by lists: EntryVocabulary.StudyWords = .withSchoolLeaverTitles,
                      places: EntryParts.PlaceCut, shortPlace: EntryReading.ShortPlace) -> EntryReading {
        EntryReading(of: draft, kind: kind, order: order, by: lists, places: places, shortPlace: shortPlace)
    }

    /// One quote for each line of the leftover segments: the two sides of a connector are one detail, the connector
    /// kept.
    private func lines(of segments: [Segment], in document: SourceDocument) -> [Sourced<String>] {
        var runs: [(first: Piece, last: Piece)] = []
        for segment in segments {
            if let before = segment.followsConnectorOf, let index = runs.lastIndex(where: { $0.last.span == before }) {
                runs[index].last = segment.piece
            } else {
                runs.append((segment.piece, segment.piece))
            }
        }
        return runs.map { first, last in
            first.span == last.span ? first.quote() : first.quote(through: last, in: document)
        }
    }
}
