import Testing
import Foundation
import PrestoCVDomain
import PrestoCVCoreTestSupport

/// The ids of every entry of `sections`, section by section.
private func ids(_ sections: CVSections) -> [[Int?]] {
    [sections.experiences.map(\.id?.number), sections.education.map(\.id?.number), sections.skills.map(\.id?.number),
     sections.languages.map(\.id?.number), sections.certifications.map(\.id?.number), sections.profiles.map(\.id?.number)]
}

private let link = WebLink("https://example.org")!

/// One entry in each section, none with an id.
private let oneOfEach = CVSections(
    experiences: [Experience(role: "Engineer", company: "Analytical")],
    education: [Education(degree: "Maths", school: "Home")],
    skills: [Skill(name: "Swift"), Skill(name: "Git")],
    languages: [LanguageSkill(language: "Italian", proficiency: .native)],
    certifications: [Certification(name: "First Aid", issuer: "")],
    profiles: [ProfileLink(platform: "GitHub", link: link)],
    interests: ["Chess"]
)

@Suite("ADR 0045 · every entry of a CV has an id of its own")
struct EntryIdentityTests {
    @Test("a CV made from entries with no id numbers them from 1, section by section in order")
    func numbersNewEntries() {
        let cv = CV(id: id1, sections: oneOfEach)
        #expect(ids(cv.sections) == [[1], [2], [3, 4], [5], [6], [7]])
    }

    @Test("an entry keeps its id through an edit of its values and a move")
    func keepsItsIDThroughEdits() {
        var cv = CV(id: id1, sections: CVSections(skills: [Skill(name: "Swift"), Skill(name: "Git")]))
        var sections = cv.sections
        sections.skills[0].name = "Swift 6"
        sections.skills.swapAt(0, 1)
        cv.setSections(sections)
        #expect(cv.sections.skills.map(\.name) == ["Git", "Swift 6"])
        #expect(cv.sections.skills.map(\.id?.number) == [2, 1])
    }

    @Test("a new entry gets an id that no entry had before the edit, not the id of an entry deleted in it")
    func newEntryNeverTakesADeletedID() {
        var cv = CV(id: id1, sections: CVSections(skills: [Skill(name: "Swift"), Skill(name: "Git")]))
        var sections = cv.sections
        sections.skills.removeLast()
        sections.skills.append(Skill(name: "Git"))
        cv.setSections(sections)
        #expect(cv.sections.skills.map(\.id?.number) == [1, 3])
    }

    @Test("a copy of an entry gets an id of its own; the entry before it keeps the id")
    func copyGetsANewID() {
        var cv = CV(id: id1, sections: CVSections(experiences: [Experience(role: "Engineer", company: "Analytical")],
                                                  skills: [Skill(name: "Swift")]))
        var sections = cv.sections
        sections.experiences.append(sections.experiences[0])
        sections.skills.append(sections.skills[0])
        cv.setSections(sections)
        #expect(ids(cv.sections) == [[1, 3], [], [2, 4], [], [], []])
    }

    @Test("an entry that takes the id of an entry of another section is a copy too: ids are unique in the whole CV")
    func idsAreUniqueAcrossSections() {
        var cv = CV(id: id1, sections: CVSections(experiences: [Experience(role: "Engineer", company: "Analytical")]))
        var sections = cv.sections
        sections.skills = [Skill(id: cv.sections.experiences[0].id, name: "Swift")]
        cv.setSections(sections)
        #expect(ids(cv.sections) == [[1], [], [2], [], [], []])
    }

    @Test("the same sections set again change no id")
    func sameSectionsSameIDs() {
        var cv = CV(id: id1, sections: oneOfEach)
        let before = cv.sections
        cv.setSections(before)
        #expect(cv.sections == before)
    }

    @Test("two entries with the same values and different ids are different entries")
    func idIsPartOfTheEntry() {
        let cv = CV(id: id1, sections: CVSections(skills: [Skill(name: "Swift"), Skill(name: "Swift")]))
        #expect(cv.sections.skills[0] != cv.sections.skills[1])
        #expect(Skill(name: "Swift") == Skill(name: "Swift"))
    }

    @Test("a duplicate keeps the ids of the entries it copies, after a deletion and a move, and the marks under them")
    func duplicateKeepsIDs() throws {
        var cv = CV(id: id1, sections: CVSections(experiences: [Experience(role: "A", company: ""),
                                                               Experience(role: "B", company: ""),
                                                               Experience(role: "C", company: "")]))
        var sections = cv.sections
        sections.experiences = [sections.experiences[2], sections.experiences[1]]
        cv.setSections(sections)
        try cv.setDraft(DraftBlock(origins: [cv.sections.place(.experienceRole, at: 0): .imported], notPlaced: []))

        let copy = cv.duplicated(as: CVID(UUID(uuidString: "22222222-2222-2222-2222-222222222222")!), title: "Copy")

        #expect(copy.sections.experiences.map(\.id?.number) == [3, 2])
        #expect(copy.draft?.origins == [.entry(.experienceRole, try #require(EntryID(3))): .imported])
    }

    @Test("an id lies between 1 and the largest number the file keeps")
    func idBounds() {
        #expect(EntryID(0) == nil && EntryID(-1) == nil && EntryID(EntryID.maxNumber + 1) == nil)
        #expect(EntryID(1)?.number == 1 && EntryID(EntryID.maxNumber)?.number == EntryID.maxNumber)
    }

    @Test("the maker never gives an id it has seen; past the largest number it gives the lowest it has not seen")
    func makerNeverRepeats() throws {
        var ids = EntryIDs()
        #expect(ids.make().number == 1 && ids.make().number == 2)
        ids.see(EntryID(7))
        #expect(ids.make().number == 8)
        var full = EntryIDs()
        full.see(EntryID(EntryID.maxNumber))
        full.see(EntryID(1))
        #expect(full.make().number == 2 && full.make().number == 3)
    }

    @Test("the interests have no ids")
    func interestsHaveNone() {
        let cv = CV(id: id1, sections: oneOfEach)
        #expect(cv.sections.interests == ["Chess"])
        #expect(cv.sections.ids(of: .interests).isEmpty)
    }
}
