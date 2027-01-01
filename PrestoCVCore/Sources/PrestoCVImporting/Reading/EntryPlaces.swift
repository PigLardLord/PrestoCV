/// The places of an entry as its parts give them: which parts are one place, and the quote of each.
struct EntryPlaces {
    typealias Segment = EntryParts.Segment

    let document: SourceDocument

    /// The places of an entry, in order: one quote for each run of location segments that only a separator parts, so
    /// "Leeds, United Kingdom" is one place and the same two on two lines are two. A place with an unsure part is to be
    /// checked.
    func quotes(of segments: [Segment]) -> [Sourced<String>] {
        runs(of: segments).map { group in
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
    func withTheRegion(of reading: EntryReading, by parts: EntryParts) -> (locations: [Segment], extra: [Segment]) {
        let unchanged = (reading.locations, reading.extra)
        guard let place = runs(of: reading.locations).first, let town = place.last else {
            return unchanged
        }
        var after: [Segment] = []
        var end = town.piece
        for segment in (reading.extra + reading.locations).sorted(by: { $0.piece.span < $1.piece.span })
        where segment.piece.span.lowerBound >= end.span.upperBound {
            guard isACommaAlone(between: end, and: segment.piece) else { break }
            after.append(segment)
            end = segment.piece
        }
        guard (1...2).contains(after.count),
              Places.isRegion(after[0].piece.text, of: town.piece.text, before: after.dropFirst().first?.piece.text),
              after.count == 1 || Places.isSovereignCountry(after[1].piece.text),
              parts.areOnePlace((place + after).flatMap { $0.piece.split(by: [", "]) }) else { return unchanged }
        let joined = after.filter { $0.part != .location }.map { segment in
            var location = segment
            location.part = .location
            return location
        }
        let locations = reading.locations + joined
        let grown = SourceSpan(place[0].piece.span.lowerBound, end.span.upperBound)
        guard quotes(of: locations).first?.spans == [grown] else { return unchanged }
        return (locations, reading.extra.filter { segment in !joined.contains { $0.piece.span == segment.piece.span } })
    }

    /// Whether only a comma, with spaces about it, parts two pieces of a line.
    private func isACommaAlone(between first: Piece, and second: Piece) -> Bool {
        document.text(of: SourceSpan(first.span.upperBound, second.span.lowerBound)).filter { $0 != " " } == ","
    }

    /// The runs of location segments that only a separator parts, in the order of the text.
    private func runs(of segments: [Segment]) -> [[Segment]] {
        var runs: [[Segment]] = []
        for segment in segments.sorted(by: { $0.piece.span < $1.piece.span }) {
            if let last = runs.last?.last, !hasContentBetween(last.piece, segment.piece) {
                runs[runs.count - 1].append(segment)
            } else {
                runs.append([segment])
            }
        }
        return runs
    }

    /// Whether a letter, a digit or a line break comes between two pieces.
    private func hasContentBetween(_ first: Piece, _ second: Piece) -> Bool {
        document.text(of: SourceSpan(first.span.upperBound, second.span.lowerBound))
            .contains { $0.isLetter || $0.isNumber || $0 == "\n" || $0 == "\t" }
    }
}
