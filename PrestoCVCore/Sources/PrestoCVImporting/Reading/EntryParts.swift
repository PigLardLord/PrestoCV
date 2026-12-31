/// Splits the lines of one entry into its parts and tells what each part is by its words (ADR 0027): the role and the
/// employer (or the degree and the school), the place, an address, or a part no word marks. Which marked part the entry
/// takes, and what fills the parts no word marks, is not decided here.
struct EntryParts {
    typealias Line = EntryReader.Line

    enum Part: Equatable { case primary, secondary, location, unknown, address }

    struct Segment {
        let piece: Piece
        var part: Part
        /// The part came from a connector or a word, not from the order.
        var isMarked: Bool
        /// A place whose start no rule tells: the person checks it.
        var isUnsure = false
        /// A weak connector split the entry before words with no legal form ("for Systems and Services"): the split
        /// keeps every word, and the person checks which part is the role.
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

    /// Whether the entry is a job or a study.
    private let kind: EntryReader.Kind
    /// The words that name a school or a degree.
    private let lists: EntryVocabulary.StudyWords

    init(kind: EntryReader.Kind, by lists: EntryVocabulary.StudyWords) {
        self.kind = kind
        self.lists = lists
    }

    /// The segments of an entry's lines without its dates and durations, each with the part it reads as and each place
    /// cut as `places` says. By evidence, each piece's place is cut knowing which main parts the entry's other pieces
    /// name by their words.
    func segments(of lines: [Line], places: PlaceCut = .byTheLists) -> [Segment] {
        let pieces = lines.flatMap { linePieces($0) }
        let segments = pieces.enumerated().flatMap { index, piece in
            let others = pieces.enumerated().filter { $0.offset != index }.map(\.element)
            var cut = places
            if case .byEvidence = places {
                let elsewhere = others.flatMap { split($0, readsWeakConnectors: false, places: .byTheLists) }
                cut = .byEvidence(namesPrimary: elsewhere.contains { $0.part == .primary },
                                  namesSecondary: elsewhere.contains { $0.part == .secondary }, codeFollows: false)
            }
            return split(piece, readsWeakConnectors: !otherPartHoldsEmployer(piece, others: others), places: cut)
        }
        return kind == .education && lists == .withSchoolLeaverTitles ? levelsBesideANamedSchool(segments) : segments
    }

    /// Whether the parts of a line, from the first to the last, are one place that ends with a country or a region.
    func areOnePlace(_ parts: [Piece]) -> Bool {
        placeStart(in: parts)?.start == 0
    }

    /// A school named only by its kind or level ("High School", "Oberschule") reads as the school only where no
    /// other piece names one: beside "Lincoln High School" it is the level the person reached, so the degree, or a
    /// detail when a qualification is named too.
    private func levelsBesideANamedSchool(_ segments: [Segment]) -> [Segment] {
        let levels = segments.indices.filter { EntryVocabulary.namesOnlyAKindOfSchool(segments[$0].piece.text) }
        let namesASchool = segments.indices.contains { segments[$0].part == .secondary && !levels.contains($0) }
        guard namesASchool else { return segments }
        let namesADegree = segments.contains { $0.part == .primary }
        var result = segments
        for index in levels { result[index].part = namesADegree ? .unknown : .primary }
        return result
    }

    // MARK: Splitting a line

    /// The pieces of a line without its dates and durations, cut at the strong separators.
    private func linePieces(_ line: Line) -> [Piece] {
        var removed = line.durations
        if let period = line.period?.piece { removed.append(period) }
        return line.cells.flatMap { cell -> [Piece] in
            let ranges = removed.filter { cell.span.contains($0.span) }.map { cell.range(of: $0.span) }
            return cell.removing(ranges).flatMap { $0.split(by: Separators.strong + [" - "]) }
        }
    }

    /// A piece split at the place in brackets that ends it, at a role's connector ("Developer at Acme"), or at its
    /// commas, each part classified.
    private func split(_ piece: Piece, readsWeakConnectors: Bool, places: PlaceCut) -> [Segment] {
        splitAtItsBracket(piece, readsWeakConnectors: readsWeakConnectors, places: places)
            ?? splitAtAConnector(piece, readsWeakConnectors: readsWeakConnectors, places: places)
            ?? splitAtItsCommas(piece, places: places)
    }

    /// A place in brackets at the end, "Tienda Ejemplo S.L. (Madrid)", is a part of its own. Nil where the piece ends
    /// with none.
    private func splitAtItsBracket(_ piece: Piece, readsWeakConnectors: Bool, places: PlaceCut) -> [Segment]? {
        let text = piece.text
        guard text.hasSuffix(")"), let open = text.lastIndex(of: "("), open > text.startIndex else { return nil }
        let inside = piece.sub(text.index(after: open)..<text.index(before: text.endIndex)).trimmed()
        let before = piece.sub(text.startIndex..<open).trimmed()
        let looksLikePlace = (1...3).contains(inside.words.count) && inside.text.first?.isUppercase == true
            && !inside.text.contains(where: \.isNumber) && EntryVocabulary.isOrganisation(before.text)
        guard !before.isEmpty,
              Places.isKnownPlace(inside.text) || Places.isCountryOrRegion(inside.text) || looksLikePlace else {
            return nil
        }
        var cut = places
        if case .byEvidence(let namesPrimary, let namesSecondary, _) = places {
            // Two capitals in brackets are the code of a province or a state: "Imola (BO)", "Medford (NY)"
            let isCode = inside.text.count == 2 && inside.text.allSatisfy(\.isUppercase)
            cut = .byEvidence(namesPrimary: namesPrimary, namesSecondary: namesSecondary, codeFollows: isCode)
        }
        // "Harbor Clinic (London, OR)": a code the place does not vouch for leaves it to be checked (#781)
        let isUnsure = !namesTheRegionsOfItsTowns(inside.split(by: [", "])[...])
        return split(before, readsWeakConnectors: readsWeakConnectors, places: cut)
            + [Segment(piece: inside, part: .location, isMarked: true, isUnsure: isUnsure)]
    }

    /// The role before a job's connector and the employer after it, up to its first comma, then the other parts. Nil
    /// where no connector parts the two.
    private func splitAtAConnector(_ piece: Piece, readsWeakConnectors: Bool, places: PlaceCut) -> [Segment]? {
        guard kind == .experience else { return nil }
        for connector in EntryVocabulary.roleEmployerConnectors {
            let isWeak = EntryVocabulary.weakConnectors.contains(connector)
            guard readsWeakConnectors || !isWeak, let range = piece.text.firstRange(of: connector) else { continue }
            let role = piece.sub(piece.text.startIndex..<range.lowerBound).trimmed()
            let afterIt = piece.sub(range.upperBound..<piece.text.endIndex)
            let employer = afterIt.trimmed()
            // A weak connector splits only before an organisation ("Developer for Acme Ltd"); "for Special Needs" is a
            // title.
            if isWeak, !namesAnOrganisation(employerHead(employer)) { continue }
            guard !role.isEmpty, !employer.isEmpty,
                  EntryVocabulary.isRole(role.text) || EntryVocabulary.isOrganisation(employer.text)
                    || role.words.count <= 4 && employer.words.count <= 5 else { continue }
            let guessed = isWeak && !hasLegalForm(employerHead(employer))
            let parts = afterIt.split(by: [", "])
            let named = [Segment(piece: role, part: .primary, isMarked: true)]
                + parts.prefix(1).map {
                    Segment(piece: $0, part: .secondary, isMarked: true, isGuessedSplit: guessed,
                            followsConnectorOf: role.span)
                }
            // The role and the employer the connector names leave the town before a code to the place
            let rest = Array(parts.dropFirst())
            guard case .byEvidence(_, _, true) = places, let town = rest.last, hasPlaceShape(town) else {
                return named + rest.map { classify($0) }
            }
            return named + rest.dropLast().map { classify($0) }
                + [Segment(piece: town, part: .location, isMarked: true)]
        }
        return nil
    }

    /// The parts between the commas, the place at the end in one part: in "Leeds, United Kingdom" short capitalised
    /// parts that end with a known country or region are one place.
    private func splitAtItsCommas(_ piece: Piece, places: PlaceCut) -> [Segment] {
        let parts = piece.split(by: [", "])
        if let place = placeStart(in: parts, places: places) {
            return placed(parts, from: place, in: piece)
        }
        return parts.map { part in
            var segment = classify(part)
            segment.isCommaPart = parts.count > 1
            return segment
        }
    }

    /// The parts of a line before its place, each classified, then the place from `place.start` to the line's end.
    private func placed(_ parts: [Piece], from place: (start: Int, isUnsure: Bool, mayHoldAMainPart: Bool),
                        in piece: Piece) -> [Segment] {
        guard let last = parts.last else { return [] }
        let lower = piece.range(of: parts[place.start].span).lowerBound
        let upper = piece.range(of: last.span).upperBound
        var location = Segment(piece: piece.sub(lower..<upper), part: .location, isMarked: true,
                               isUnsure: place.isUnsure)
        location.mayHoldAMainPart = place.mayHoldAMainPart
        return parts[..<place.start].map { classify($0) } + [location]
    }

    // MARK: The employer after a weak connector

    /// Whether something besides the weak connector can name the employer: another piece, or a part after a comma of
    /// the piece itself, that reads as an organisation or is no recognised place, by the lists or by its shape (four
    /// unknown words are a name, not a city). Then the weak connector stays in the title: "Teacher for Special Needs,
    /// Acme Ltd, Leeds", a title above "Acme Ltd" and "Leiter für Logistik" above "Beispiel Nord Süd West" keep it. A
    /// short name no list knows ("Acme") has the shape of a place and is no evidence either way.
    private func otherPartHoldsEmployer(_ piece: Piece, others: [Piece]) -> Bool {
        let byEveryList = EntryParts(kind: kind, by: .withSchoolLeaverTitles)
        let afterComma = piece.split(by: [", "]).dropFirst().map { byEveryList.classify($0) }
        let inOthers = others.flatMap { byEveryList.split($0, readsWeakConnectors: false, places: .byTheLists) }
        let ownEmployerIsNamed = namesAnEmployer(after: piece)
        return (afterComma + inOthers).contains {
            byEveryList.canHoldEmployer($0, shortNameCounts: !ownEmployerIsNamed)
        }
    }

    /// Whether what follows a weak connector in the piece is a name on its own: a legal form or two capitalised words
    /// ("for Acme Ltd", "für Klinikum Beispiel"). One word ("for Systems", "für Logistik") may be the end of a title.
    private func namesAnEmployer(after piece: Piece) -> Bool {
        for connector in EntryVocabulary.weakConnectors {
            guard let range = piece.text.firstRange(of: connector) else { continue }
            let head = employerHead(piece.sub(range.upperBound..<piece.text.endIndex).trimmed())
            let isAName = hasLegalForm(head) || head.words.count >= 2 && EntryVocabulary.isCapitalisedName(head)
            if isAName, namesAnOrganisation(head, asCompetingEmployer: true) { return true }
        }
        return false
    }

    /// Whether a name reads as an organisation: by the lists, or a school-word name of three or more capitalised words
    /// ("Institut für Informatik"); a school word alone ("für Grundschule") is a title's tail.
    private func namesAnOrganisation(_ name: String, asCompetingEmployer: Bool = false) -> Bool {
        // A tail that reads as a name only through its particle and holds nothing but generic vocabulary ("Systems and
        // Integration") is a title's tail: it never displaces the employer beside it. With no employer beside it, it
        // still splits (flagged), because a real employer without a legal form must not be hidden inside the title.
        if asCompetingEmployer, EntryVocabulary.hasLinkingParticle(name),
           !EntryVocabulary.isOrganisationBeyondGenericWords(name), !EntryVocabulary.isSchool(name) { return false }
        return EntryVocabulary.isOrganisation(name)
            || EntryVocabulary.isSchool(name) && name.words.count >= 3 && EntryVocabulary.isCapitalisedName(name)
    }

    /// A short name no list knows ("Acme") fills the employer slot when the weak connector's own employer is no name by
    /// itself; beside a named employer it is read as a place ("Developer for Acme Ltd | Leeds").
    private func canHoldEmployer(_ segment: Segment, shortNameCounts: Bool) -> Bool {
        switch segment.part {
        case .secondary: true
        case .unknown: shortNameCounts || !hasPlaceShape(segment.piece)
        case .primary, .address, .location: false
        }
    }

    /// The text of an employer up to its first comma: what follows ("Leeds") is a place, not a part of the name.
    private func employerHead(_ employer: Piece) -> String {
        employer.split(by: [", "]).first?.text ?? employer.text
    }

    // MARK: Where a line's place starts

    /// Where the place starts in the parts of a line, cut as `places` says (#320). By evidence, a town before the code
    /// of its province or state, "CEFLA Società Cooperativa, Imola (BO)", is the place where the entry names both
    /// its main parts by their words, on its other pieces or before the town. Otherwise the lists cut the place, and a
    /// place that opens with a part no list knows may hold a main part ("Larkin Hardware, Ohio, USA"): the entry checks
    /// it where it names no other. A part no list knows before a known town stays in the details, whatever the entry
    /// names: it may be a district or a department, "Prenzlauer Berg, Berlin" or "Team Payments, Berlin".
    private func placeStart(in parts: [Piece],
                            places: PlaceCut) -> (start: Int, isUnsure: Bool, mayHoldAMainPart: Bool)? {
        guard case .byEvidence(let namesPrimary, let namesSecondary, let codeFollows) = places else {
            return placeStart(in: parts).map { ($0.start, $0.isUnsure, false) }
        }
        if codeFollows, let town = parts.last, hasPlaceShape(town) {
            let before = parts.dropLast().map { classify($0) }
            if namesPrimary || before.contains(where: { $0.part == .primary }),
               namesSecondary || before.contains(where: { $0.part == .secondary }) {
                return (parts.count - 1, false, false)
            }
        }
        guard let place = placeStart(in: parts) else { return nil }
        return (place.start, place.isUnsure, !isNamedByTheLists(parts[place.start].text))
    }

    /// Whether the lists name a part of a place by its names alone: known cities and areas, a country or a region, or
    /// a postal code or a mode of work beside them. Anything else may be an employer's or a school's name: a part no
    /// list knows ("Larkin Hardware"), a known name beside other words ("Roma Capitale", "Sciences Po Paris"), or an
    /// area by its form, which is also how an administration is named ("Provincia di Siena", "Regione Veneto") (#296).
    private func isNamedByTheLists(_ text: String) -> Bool {
        Places.isPlaceOnly(text) || Places.isCountryOrRegion(text)
    }

    /// Where the place starts in the parts of a line that ends with a country or a region: the city before it, and the
    /// regions before that, as in "Springfield, Illinois, United States". What comes before the city, "Harbor Law Firm,
    /// Medford, Ohio", is no part of the place. The lists cut the place from what comes before it only where they tell
    /// the city: a known city, or a part before an area by its form or before a region that is no country. Before a
    /// country a part no list knows may be the city or the employer ("Curitiba, Paraná, Brasil"), so the run of short
    /// capitalised parts back to an organisation, a role, a school or a degree is the place, unsure, and no part of it
    /// moves to the employer (ADR 0027, #301). A region's code with no evidence that it names the town's region leaves
    /// the place unsure too: "London, OR" may name an operating room (#781).
    private func placeStart(in parts: [Piece]) -> (start: Int, isUnsure: Bool)? {
        guard parts.count >= 2, let last = parts.last, Places.isCountryOrRegion(last.text) else { return nil }
        var start = parts.count - 2
        while start > 0, Places.isCountryOrRegion(parts[start].text) { start -= 1 }
        // A city before an area the rules do not know: "Leeds, West Yorkshire, United Kingdom". An area by its form, or
        // a known city before a part that is none, belongs to the place; "Harbor Law Firm, Medford, Ohio" keeps its
        // employer.
        if start > 0, Places.isArea(parts[start].text)
            || (!Places.isPlaceOnly(parts[start].text) && Places.isPlaceOnly(parts[start - 1].text)) {
            start -= 1
        }
        guard parts[start...].allSatisfy({ hasPlaceShape($0) }) else { return nil }
        let cut = start
        if start > 0, !isCityByTheLists(parts[start], before: parts[start + 1]) {
            while start > 0, hasPlaceShape(parts[start - 1]) { start -= 1 }
        }
        return (start, start < cut || !namesTheRegionsOfItsTowns(parts[cut...]))
    }

    /// Whether each country or region after a place's town, its first part, names the town's region, as a place after a
    /// connector needs (`Places.isRegion`, #771): a region named in full or a country does, a code only before its own
    /// country or after a town the lists know in its region ("Akron, OH", "Akron, Summit County, OH"). "OR" in "London,
    /// OR" may name an operating room, and nothing tells which, so the place stays as it is read and the person checks
    /// it (#781).
    private func namesTheRegionsOfItsTowns(_ parts: ArraySlice<Piece>) -> Bool {
        parts.indices.dropFirst().allSatisfy { index in
            let next = parts.indices.contains(index + 1) ? parts[index + 1].text : nil
            return !Places.isCountryOrRegion(parts[index].text)
                || Places.isRegion(parts[index].text, of: parts[parts.startIndex].text, before: next)
        }
    }

    /// A part that can be a part of a place: up to three words, capitalised, that name no organisation, role, school or
    /// degree.
    private func hasPlaceShape(_ part: Piece) -> Bool {
        part.words.count <= 3 && part.text.first?.isUppercase == true && !EntryVocabulary.isOrganisation(part.text)
            && !EntryVocabulary.isRole(part.text) && !EntryVocabulary.isSchool(part.text, by: lists)
            && !EntryVocabulary.isDegree(part.text, by: lists)
    }

    /// Whether the lists tell `part` as the city that starts a place: a city they know, or a part before an area by its
    /// form ("Leeds, West Yorkshire") or before a region that is no country ("Medford, Ohio").
    private func isCityByTheLists(_ part: Piece, before next: Piece) -> Bool {
        (Places.isPlaceOnly(part.text) && !Places.isCountryOrRegion(part.text)) || Places.isArea(next.text)
            || (Places.isCountryOrRegion(next.text) && !Places.isCountry(next.text))
    }

    // MARK: What a part is

    /// A piece with the part its words name.
    private func classify(_ piece: Piece) -> Segment {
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

    private func hasLegalForm(_ text: String) -> Bool {
        let words = Set(text.words.map { $0.folded })
        return ["gmbh", "ag", "spa", "srl", "ltd", "inc", "llc", "sa", "sl", "sarl", "lda", "kg"]
            .contains(where: words.contains)
            || ["s.p.a", "s.r.l", "s.a.", "e.v"].contains { text.folded.contains($0) }
    }
}
