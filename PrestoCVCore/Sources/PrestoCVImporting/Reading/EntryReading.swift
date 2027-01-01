/// An entry's parts as one reading of its lines takes them (ADR 0027): each part its words mark, then what no word
/// marked in the order the section's other entries use. What the entry keeps of the reading, and whether the person is
/// asked to check it, is not decided here.
struct EntryReading {
    typealias Draft = EntryReader.Draft
    typealias Segment = EntryParts.Segment

    /// The order in which the section's entries put their two main parts.
    struct Order: Equatable {
        let secondaryFirst: Bool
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

    /// Every segment of the lines, in their order, before any takes a part.
    let inTheirOrder: [Segment]
    private(set) var primary: Segment?
    private(set) var secondary: Segment?
    private(set) var locations: [Segment] = []
    private(set) var extra: [Segment] = []
    /// A main part was taken by its order: no word marked it.
    private var byOrder = false

    /// Whether the entry names both main parts and took one by its order, or by a split a weak connector guessed:
    /// the person checks the parts.
    var isReadByOrder: Bool {
        (byOrder || secondary?.isGuessedSplit == true) && primary != nil && secondary != nil
    }

    /// The parts of an entry's lines read by `lists`, with no other effect.
    init(of draft: Draft, kind: EntryReader.Kind, order: Order, by lists: EntryVocabulary.StudyWords,
         places: EntryParts.PlaceCut, shortPlace: ShortPlace) {
        inTheirOrder = EntryParts(kind: kind, by: lists).segments(of: draft.partLines, places: places)
        takeTheMarkedParts()
        if secondary == nil, let inherited = draft.inheritedEmployer, kind == .experience {
            secondary = Segment(piece: inherited, part: .secondary, isMarked: true)
        }
        fillTheEmptyParts(of: draft, order: order, shortPlace: shortPlace)
        // A place with words no list knows may hold the part the entry leaves empty
        if primary == nil || secondary == nil {
            for index in locations.indices where locations[index].mayHoldAMainPart {
                locations[index].isUnsure = true
            }
        }
    }

    private mutating func takeTheMarkedParts() {
        for segment in inTheirOrder where segment.isMarked {
            switch segment.part {
            case .primary where primary == nil: primary = segment
            case .secondary where secondary == nil: secondary = segment
            case .location, .address: locations.append(segment)
            default: extra.append(segment)
            }
        }
    }

    /// What no word marked fills the empty parts in the section's order; a short one after them is a place.
    private mutating func fillTheEmptyParts(of draft: Draft, order: Order, shortPlace: ShortPlace) {
        let slots: [EntryParts.Part] = order.secondaryFirst ? [.secondary, .primary] : [.primary, .secondary]
        for segment in inTheirOrder where !segment.isMarked {
            if let slot = slots.first(where: { ($0 == .primary ? primary : secondary) == nil }) {
                var filled = segment
                filled.part = slot
                if slot == .primary { primary = filled } else { secondary = filled }
                byOrder = true
            } else if segment.piece.words.count <= 4, locations.isEmpty,
                      segment.piece.text.first?.isUppercase == true,
                      let place = Self.place(segment, of: draft, beside: [primary, secondary], by: shortPlace) {
                locations.append(place)
            } else {
                extra.append(segment)
            }
        }
    }

    // MARK: A short part as the place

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
        draft.partLines.contains { line in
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

    /// The lowercase words that link the words of a place's name, besides those of an organisation's.
    private static let placeParticles = EntryVocabulary.linkingParticles.union([
        "am", "an", "im", "ob", "vor", "upon", "on", "sur", "sous", "lès", "les", "los", "las", "al", "sul", "nell'",
        "sull'",
    ])
}

extension EntryReading.Order {
    /// The order learned from the entries that mark both parts.
    init(of drafts: [EntryReader.Draft], by parts: EntryParts) {
        var primaryFirst = 0
        var secondaryFirst = 0
        for draft in drafts {
            let segments = parts.segments(of: draft.partLines)
            guard let primary = segments.firstIndex(where: { $0.part == .primary && $0.isMarked }),
                  let secondary = segments.firstIndex(where: { $0.part == .secondary && $0.isMarked }) else { continue }
            if primary < secondary { primaryFirst += 1 } else { secondaryFirst += 1 }
        }
        self.init(secondaryFirst: secondaryFirst > primaryFirst)
    }
}
