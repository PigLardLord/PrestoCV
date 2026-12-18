import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
import PrestoCVCoreTestSupport

// MARK: Rows of the anchor table

private let engineer = Experience(role: "Engineer", company: "Analytical")
private let tutor = Experience(role: "Tutor", company: "Home")
private let lead = Experience(role: "Lead", company: "Next")                          // typed by the person, never imported

private func role(_ id: Int) -> ValuePlace { .entry(.experienceRole, EntryID(id)!) }
private func company(_ id: Int) -> ValuePlace { .entry(.experienceCompany, EntryID(id)!) }

/// A CV whose experiences are `rows`, numbered 1, 2…, with `marks` set as imported.
private func imported(_ rows: [Experience], marks: [ValuePlace]) throws -> CV {
    var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada"), sections: CVSections(experiences: rows))
    try cv.setDraft(DraftBlock(origins: Dictionary(uniqueKeysWithValues: marks.map { ($0, .imported) }), notPlaced: []))
    return cv
}

/// One row of the anchor table: the experiences before, one edit of them as the editor makes it (the stored rows,
/// with their ids, changed, moved, copied or dropped, and new rows with none), and the marks that must be left.
struct AnchorCase: Sendable, CustomTestStringConvertible {
    let name: String
    let before: [Experience], marks: [ValuePlace]
    let edit: @Sendable ([Experience]) -> [Experience]
    let left: [ValuePlace]
    var testDescription: String { name }
}

private func with(_ row: Experience, role: String? = nil, company: String? = nil) -> Experience {
    var row = row
    if let role { row.role = role }
    if let company { row.company = company }
    return row
}

/// `engineer` (1) has its role and company marked; `tutor` (2) only its role (the person typed its company).
let anchorTable: [AnchorCase] = [
    AnchorCase(name: "nothing changes", before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { $0 }, left: [role(1), company(1), role(2)]),
    AnchorCase(name: "one value of a row edited: only that value loses its mark; the row's other values keep theirs (#535)",
               before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { [with($0[0], role: "Senior Engineer"), $0[1]] }, left: [company(1), role(2)]),
    AnchorCase(name: "every marked value of a row edited: the row loses all its marks; the other rows keep theirs",
               before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { [with($0[0], role: "Senior Engineer", company: "Babbage"), $0[1]] }, left: [role(2)]),
    AnchorCase(name: "a value edited, then typed back as it was: the mark stays, since the value is the imported one",
               before: [engineer], marks: [role(1), company(1)],
               edit: { [with(with($0[0], role: "Senior Engineer"), role: "Engineer")] }, left: [role(1), company(1)]),
    AnchorCase(name: "the first row deleted: the second keeps its marks", before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { [$0[1]] }, left: [role(2)]),
    AnchorCase(name: "two rows swapped: each mark follows its row", before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { [$0[1], $0[0]] }, left: [role(1), company(1), role(2)]),
    AnchorCase(name: "two rows swapped and both edited: each keeps the marks of the values left alone",
               before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { [with($0[1], company: "School"), with($0[0], role: "Senior Engineer")] }, left: [company(1), role(2)]),
    AnchorCase(name: "a row inserted first: the others keep their marks, the new row has none",
               before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { [lead] + $0 }, left: [role(1), company(1), role(2)]),
    AnchorCase(name: "a row deleted and a new one typed with its values: the new row takes no mark of the old",
               before: [engineer, tutor], marks: [role(1), company(1), role(2)],
               edit: { [engineer, $0[1]] }, left: [role(2)]),
    AnchorCase(name: "two equal rows, one edited: the edited row loses the mark of that value, the other keeps its own",
               before: [engineer, engineer], marks: [role(1), company(1), role(2), company(2)],
               edit: { [with($0[0], role: "Senior Engineer"), $0[1]] }, left: [company(1), role(2), company(2)]),
    AnchorCase(name: "two equal rows, one deleted: the one left keeps its own marks", before: [engineer, engineer],
               marks: [role(1), company(1), role(2)], edit: { [$0[1]] }, left: [role(2)]),
    AnchorCase(name: "a row copied: the copy is a new row with no mark; the row copied keeps its own",
               before: [engineer], marks: [role(1), company(1)], edit: { [$0[0], $0[0]] }, left: [role(1), company(1)]),
]

@Suite("ADR 0009 · the draft block of a CV")
struct DraftTests {
    // MARK: Re-anchoring

    @Test("each mark stays with its entry through an edit of the entries, and never lands on another", arguments: anchorTable)
    func anchors(row: AnchorCase) throws {
        var cv = try imported(row.before, marks: row.marks)
        var sections = cv.sections
        sections.experiences = row.edit(cv.sections.experiences)
        cv.setSections(sections)
        let left = cv.draft?.origins ?? [:]
        #expect(left == Dictionary(uniqueKeysWithValues: row.left.map { ($0, .imported) }), "\(row.name): \(left.keys.sorted { "\($0)" < "\($1)" })")
    }

    @Test("an edit of one section leaves the marks of the others and of the person where they were")
    func otherSectionsUntouched() {
        var cv = FixtureCV.full()
        let before = cv.draft
        var sections = cv.sections
        sections.experiences.insert(lead, at: 0)
        cv.setSections(sections)
        #expect(cv.draft == before)
    }

    @Test("an interest keeps its mark while its text is there, wherever it moves; a deleted or changed one loses it")
    func interests() throws {
        var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada"), sections: CVSections(interests: ["Chess", "Running", "Organ"]))
        try cv.setDraft(DraftBlock(origins: [.interest("Running"): .imported, .interest("Organ"): .imported], notPlaced: []))
        var sections = cv.sections
        sections.setInterests(["Organ", "Running"])
        cv.setSections(sections)
        #expect(cv.draft?.origins == [.interest("Running"): .imported, .interest("Organ"): .imported])
        sections.setInterests(["Pipe organ", "Running"])
        cv.setSections(sections)
        #expect(cv.draft?.origins == [.interest("Running"): .imported])
    }

    @Test("when the last mark goes and nothing is left unplaced, the CV has no draft any more")
    func lastMarkGone() throws {
        var cv = try imported([engineer], marks: [role(1)])
        cv.setSections(CVSections())
        #expect(cv.draft == nil)
    }

    // MARK: Edited values

    @Test("an edited personal detail is no longer marked as imported; the details left as they were keep their marks")
    func editedPersonalDetail() {
        var cv = FixtureCV.full()
        var details = cv.personal
        details.fullName = "Ada King"
        details.email = nil
        cv.setPersonalDetails(details)
        #expect(cv.draft?.origins[.personal(.fullName)] == nil && cv.draft?.origins[.personal(.email)] == nil)
        #expect(cv.draft?.origins[.personal(.professionalTitle)] == .imported && cv.draft?.origins[.personal(.summary)] == .imported)
        #expect(cv.draft?.origins.count == FixtureCV.full().draft.map { $0.origins.count - 2 })
    }

    @Test("the same details set again keep every mark")
    func sameDetails() {
        var cv = FixtureCV.full()
        cv.setPersonalDetails(cv.personal)
        cv.setSections(cv.sections)
        #expect(cv.draft == FixtureCV.full().draft)
    }

    @Test("an edited entry value is no longer marked as imported; its other values and the other rows keep theirs")
    func editedEntryValue() {
        var cv = FixtureCV.full()
        var sections = cv.sections
        sections.skills[1].name = "Mercurial"
        cv.setSections(sections)
        #expect(cv.draft?.origins[sections.place(.skillName, at: 1)] == nil)
        #expect(cv.draft?.origins[sections.place(.skillName, at: 0)] == .imported)
    }

    // MARK: Carry

    @Test("holding the content of an editor's copy keeps this CV's draft, re-anchored to the new content")
    func holdingKeepsTheDraft() {
        let stored = FixtureCV.full()
        var details = stored.personal
        details.summary = "Builds careful software, and tests it."
        var edited = stored
        edited.setPersonalDetails(details)
        let held = stored.holding(contentOf: edited)
        var expected = stored.draft?.origins ?? [:]
        expected[.personal(.summary)] = nil
        #expect(held.draft?.origins == expected)
        #expect(held.draft?.notPlaced == stored.draft?.notPlaced)
    }

    @Test("holding the content of an editor's copy that has no draft keeps no mark")
    func holdingCopyWithoutDraft() {
        let stored = FixtureCV.full()
        let edited = CV(id: stored.id, title: stored.title, personal: stored.personal, sections: stored.sections)
        let held = stored.holding(contentOf: edited)
        #expect(held.draft?.origins.isEmpty == true)
        #expect(held.draft?.notPlaced == stored.draft?.notPlaced)
    }

    @Test("holding the content of a copy where a value was edited and then typed back as it was gives no mark back")
    func holdingEditedThenTypedBack() throws {
        let stored = try imported([engineer, tutor], marks: [role(1), company(1)])
        var edited = stored
        var sections = stored.sections
        sections.experiences[0].role = "Senior Engineer"
        edited.setSections(sections)
        sections.experiences[0].role = "Engineer"
        edited.setSections(sections)
        let held = stored.holding(contentOf: edited)
        #expect(held.draft?.origins == [company(1): .imported])
    }

    @Test("holding the content of an editor's copy keeps the ids it gives, its new entries' included, and the marks follow them")
    func holdingKeepsTheCopysIDs() throws {
        let stored = try imported([engineer, tutor], marks: [role(1), company(1)])
        var edited = stored
        var sections = stored.sections
        sections.experiences = [lead, sections.experiences[1], with(sections.experiences[0], role: "Senior Engineer")]
        edited.setSections(sections)
        let held = stored.holding(contentOf: edited)
        #expect(held.sections == edited.sections)
        #expect(held.sections.experiences.map(\.id?.number) == [3, 2, 1])
        #expect(held.draft?.origins == [company(1): .imported])
    }

    @Test("holding the content of an editor's copy where a row was deleted and a new one typed with its values moves no mark")
    func holdingReplacedRow() throws {
        let stored = try imported([engineer, tutor], marks: [company(1)])
        var edited = stored
        var sections = stored.sections
        sections.experiences = [engineer, sections.experiences[1]]
        edited.setSections(sections)
        #expect(stored.holding(contentOf: edited).draft == nil)
    }

    @Test("a duplicate keeps the draft with the content")
    func duplicateKeepsTheDraft() {
        let cv = FixtureCV.full()
        let copy = cv.duplicated(as: CVID(UUID(uuidString: "22222222-2222-2222-2222-222222222222")!), title: "Copy")
        #expect(copy.draft == cv.draft && copy.draft != nil)
    }

    // MARK: Invariants

    @Test("a mark must point inside the CV's sections; otherwise the draft is refused and the CV keeps the one it had",
          arguments: [role(2), .entry(.skillName, EntryID(1)!), .interest("Chess")])
    func placeOutsideTheSections(place: ValuePlace) {
        var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada"), sections: CVSections(experiences: [engineer]))
        #expect(throws: DraftError.placeOutsideSections) { try cv.setDraft(DraftBlock(origins: [place: .imported], notPlaced: [])) }
        #expect(cv.draft == nil)
    }

    @Test("an empty block is no draft at all")
    func emptyBlock() throws {
        var cv = FixtureCV.full()
        try cv.setDraft(DraftBlock(origins: [:], notPlaced: []))
        #expect(cv.draft == nil)
    }

    @Test("the draft is not content: a CV with a draft and nothing else cannot be saved")
    func notContent() throws {
        var cv = CV(id: id1)
        try cv.setDraft(DraftBlock(origins: [.personal(.fullName): .imported], notPlaced: [NotPlacedText(text: "Hobbies: chess", heading: nil)].compactMap { $0 }))
        #expect(cv.draft != nil)
        #expect(cv.saveCheck() == .notEnoughContent && !cv.canBeSaved)
    }

    // MARK: Not-placed text

    @Test("a not-placed text follows the text rule of a multi-line field, its heading that of a single-line one")
    func notPlacedTextRule() {
        let text = NotPlacedText(text: "One\r\ntwo\u{0}", heading: "Other\nnotes")
        #expect(text?.text == "One\ntwo" && text?.heading == "Other notes")
    }

    @Test("a not-placed text of white space only is nothing to keep; a blank heading is no heading")
    func blankNotPlacedText() {
        #expect(NotPlacedText(text: " \n\t ", heading: "Other") == nil)
        #expect(NotPlacedText(text: "Chess", heading: "  ")?.heading == nil)
        #expect(NotPlacedText(text: "Chess", heading: nil)?.heading == nil)
    }

    // MARK: Sizes

    @Test("the not-placed texts count in the size limits: one too long, too many, or too much together makes the CV too large",
          arguments: [
            [String(repeating: "a", count: CVLimits.maxTextCharacters + 1)],
            [String(repeating: "é", count: CVLimits.maxTextBytes / 2 + 1)],
            (0...CVLimits.maxEntriesPerSection).map { "Line \($0)" },
            Array(repeating: String(repeating: "a", count: CVLimits.maxTextCharacters), count: CVLimits.maxTotalTextBytes / CVLimits.maxTextCharacters + 1),
          ])
    func notPlacedSizes(texts: [String]) throws {
        var cv = named("Ada")
        try cv.setDraft(DraftBlock(origins: [:], notPlaced: texts.compactMap { NotPlacedText(text: $0, heading: nil) }))
        #expect(cv.saveCheck() == .cvTooLarge)
    }

    @Test("a heading over the text limit makes the CV too large")
    func longHeading() throws {
        var cv = named("Ada")
        let heading = String(repeating: "a", count: CVLimits.maxTextCharacters + 1)
        try cv.setDraft(DraftBlock(origins: [:], notPlaced: [NotPlacedText(text: "Chess", heading: heading)].compactMap { $0 }))
        #expect(cv.saveCheck() == .cvTooLarge)
    }

    @Test("a draft within the limits leaves the CV savable")
    func withinLimits() throws {
        var cv = named("Ada")
        let texts = (0..<CVLimits.maxEntriesPerSection).compactMap { NotPlacedText(text: "Line \($0)", heading: "Other") }
        try cv.setDraft(DraftBlock(origins: [.personal(.fullName): .imported], notPlaced: texts))
        #expect(cv.saveCheck() == .ok)
    }

    @Test("SaveCV refuses a CV whose draft is too large, and writes nothing")
    func saveRefusesALargeDraft() async throws {
        var cv = named("Ada")
        try cv.setDraft(DraftBlock(origins: [:], notPlaced: [NotPlacedText(text: String(repeating: "a", count: 10_001), heading: nil)].compactMap { $0 }))
        let repository = InMemoryCVRepository()
        await #expect(throws: AuthoringError.cvTooLarge) { _ = try await SaveCV(repository: repository)(cv) }
        #expect(try await repository.list().cvs.isEmpty)
    }
}
