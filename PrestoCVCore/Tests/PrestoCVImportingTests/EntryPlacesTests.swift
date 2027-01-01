import Testing
@testable import PrestoCVImporting

/// `EntryPlaces` alone: which parts are one place, what its quote holds, and which region joins its town. What the
/// whole import makes of a region is in `RegionAfterTheTownTests`.
@Suite("The places of an entry")
struct EntryPlacesTests {

    /// The quotes of the texts taken as places, `?` a place to check.
    private func quotes(of places: [String], unsure: String? = nil, in text: String) throws -> [String] {
        let sketch = try EntrySketch(text)
        let segments = try places.map { place in
            EntryParts.Segment(piece: try sketch.piece(place), part: .location, isMarked: true,
                               isUnsure: place == unsure)
        }
        return EntryPlaces(document: sketch.document).quotes(of: segments).map {
            #expect($0.check == nil || $0.check == .locationByPosition)
            return $0.value + ($0.check == nil ? "" : " ?")
        }
    }

    // MARK: One place, or two

    @Test("Only a mark between two parts makes them one place, in any order; words, a number, a line or a cell do not",
          arguments: [
            ("Leeds, England", ["Leeds", "England"], ["Leeds, England"]),
            ("Leeds, England", ["England", "Leeds"], ["Leeds, England"]),
            ("Leeds – England", ["Leeds", "England"], ["Leeds – England"]),
            ("Leeds\nEngland", ["Leeds", "England"], ["Leeds", "England"]),
            ("Leeds\tEngland", ["Leeds", "England"], ["Leeds", "England"]),
            ("Leeds and England", ["Leeds", "England"], ["Leeds", "England"]),
            ("Leeds, 2, England", ["Leeds", "England"], ["Leeds", "England"]), ("Leeds", [], []),
          ])
    func runs(text: String, parts: [String], places: [String]) throws {
        let found = try quotes(of: parts, in: text)
        #expect(found == places)
    }

    @Test("A place with one unsure part is checked, and the place beside it is not")
    func unsurePart() throws {
        let found = try quotes(of: ["Leeds", "England", "Bologna"], unsure: "England", in: "Leeds, England\nBologna")
        #expect(found == ["Leeds, England ?", "Bologna"])
    }

    @Test("A place keeps the bracket that closes the one it opens, and takes no other", arguments: [
        ("Hamburg (fully remote)", ["Hamburg", "fully remote"], ["Hamburg (fully remote)"]),
        ("Acme (Hamburg)", ["Hamburg"], ["Hamburg"]),
        ("Hamburg (remote, nights", ["Hamburg", "remote"], ["Hamburg (remote"]),
    ])
    func bracket(text: String, parts: [String], places: [String]) throws {
        let found = try quotes(of: parts, in: text)
        #expect(found == places)
    }

    // MARK: A region after its town

    /// The places and the details of a job's line once its region joined its town.
    private func joined(_ line: String) throws -> [String] {
        let sketch = try EntrySketch(line)
        let places = EntryPlaces(document: sketch.document)
        let (locations, extra) = places.withTheRegion(
            of: sketch.reading(), by: EntryParts(kind: .experience, by: .withSchoolLeaverTitles))
        return places.quotes(of: locations).map { "place: \($0.value)" } + extra.map { "extra: \($0.piece.text)" }
    }

    @Test("The region, or the region and its country, after the town's comma joins the town", arguments: [
        ("Nurse at Harbor Clinic, Akron, Ohio", "Akron, Ohio"),
        ("Nurse at Harbor Clinic, Akron, Ohio, USA", "Akron, Ohio, USA"),
        ("Nurse at Harbor Clinic, Boston, MA", "Boston, MA"),
    ])
    func region(line: String, place: String) throws {
        let found = try joined(line)
        #expect(found == ["place: \(place)"])
    }

    @Test("Any other run after the town stays where it was", arguments: [
        ("Nurse at Harbor Clinic, London, OR", ["place: London", "extra: OR"]),
        ("Nurse at Harbor Clinic, Akron, Ohio, Night shifts", ["place: Akron", "extra: Ohio", "extra: Night shifts"]),
        ("Nurse at Harbor Clinic, Akron, Ohio, USA, Night shifts",
         ["place: Akron", "place: USA", "extra: Ohio", "extra: Night shifts"]),
        ("Nurse at Harbor Clinic, Akron\nOhio", ["place: Akron", "extra: Ohio"]),
        ("Nurse at Harbor Clinic, Akron, Night shifts", ["place: Akron", "extra: Night shifts"]),
        ("Nurse at Harbor Clinic, Akron | Ohio", ["place: Akron", "extra: Ohio"]),
        ("Nurse at Harbor Clinic, Akron, Ohio | London", ["place: Akron", "place: London", "extra: Ohio"]),
        ("Nurse at Harbor Clinic, Boston, Texas, Ohio", ["place: Boston", "extra: Texas", "extra: Ohio"]),
        ("Nurse at Harbor Clinic, Akron, Ohio, USA, Canada", ["place: Akron", "place: USA, Canada", "extra: Ohio"]),
        ("Nurse at Harbor Clinic, Remote, Akron, Ohio", ["place: Remote, Akron", "extra: Ohio"]),
        ("Nurse at Harbor Clinic, Frankfurt am Main Höchst, Hessen",
         ["place: Frankfurt am Main Höchst", "extra: Hessen"]),
        ("Nurse at Harbor Clinic", []),
    ])
    func otherRuns(line: String, parts: [String]) throws {
        let found = try joined(line)
        #expect(found == parts)
    }
}
