import Foundation
import PrestoCVDomain
import PrestoCVCoreTestSupport

/// Every field of a CV populated with a value of its own, so that a value found in the document can only come from its
/// field. No two values of the whole CV are equal (`MirrorCompletenessTests` checks it) and no integer is 1, the document's
/// schema version. The free text carries white space around it, which the mapper trims. The draft block marks two values
/// as imported, keeps one text the import could not place and two of the coach's lines, one open under the first job with
/// a gap and one removed from the summary with an answer: none of it is printed, nor is the project (#851). A record of a
/// confirmed line is the content's own line, printed from there (`ProposalsExportTests`).
enum Fixtures {
    static let id = CVID(UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)

    static func date(_ year: Int, _ month: Int? = nil) -> PartialDate {
        guard let date = PartialDate(year: year, month: month) else { preconditionFailure("fixture date") }
        return date
    }

    static func period(_ start: PartialDate, _ end: PeriodEnd) -> Period {
        guard let period = Period(start: start, end: end) else { preconditionFailure("fixture period") }
        return period
    }

    /// A value with white space around it, as typed.
    static func padded(_ value: String) -> String { " \(value) " }

    /// The hash of a form, every digit `digit`.
    static func form(_ digit: Character) -> FormHash {
        guard let hash = FormHash(String(repeating: digit, count: 64)) else { preconditionFailure("fixture form") }
        return hash
    }

    static func link(_ raw: String) -> WebLink {
        guard let link = WebLink(raw) else { preconditionFailure("fixture link") }
        return link
    }

    static func fullCV() -> CV {
        guard let email = EmailAddress("ada@example.com"), let phone = PhoneNumber("+44 20 7946 0958"),
              let level4 = SkillLevel(4), let level2 = SkillLevel(2),
              let design = DesignChoice(design: "clean", palette: "navy", fonts: "serif"),
              let language = DocumentLanguage("it") else { preconditionFailure("fixture values") }
        let personal = PersonalDetails(fullName: padded("Ada Lovelace"), professionalTitle: padded("Analytical Engineer"), email: email, phone: phone,
                                       location: padded("London"), website: link("https://ada.example"),
                                       summary: padded("Wrote the first program for the Analytical Engine."))
        let sections = CVSections(
            experiences: [
                Experience(role: padded("Analyst"), company: padded("Babbage & Co"), location: "Cambridge", period: period(date(2019, 3), .current),
                           description: padded("Programmed the Engine")),
                Experience(role: "Clerk", company: "Old Firm", location: "Bath", period: period(date(2015), .unknown), description: "Kept ledgers"),
                Experience(role: "Tutor", company: "Home", location: "Oxford", period: period(date(2012, 5), .date(date(2014, 8))),
                           description: "Taught mathematics"),
            ],
            education: [Education(degree: padded("Mathematics"), school: padded("University"), period: period(date(2008, 9), .date(date(2011, 6))), description: "Honours")],
            skills: [Skill(name: padded("Swift"), level: level4), Skill(name: padded("Git"), level: level2)],
            languages: [LanguageSkill(language: padded("English"), proficiency: .native), LanguageSkill(language: "Italiano", proficiency: .b2)],
            certifications: [Certification(name: padded("Swift Certified"), issuer: padded("Apple"), issued: date(2021, 11), link: link("https://cert.example/one"),
                                           description: "Concurrency")],
            profiles: [ProfileLink(platform: padded("GitHub"), link: link("https://github.com/ada"))],
            projects: [Project(name: padded("Engine Simulator"), link: link("https://example.org/engine"),
                               period: period(date(2016, 10), .date(date(2017, 12))), description: "Runs the tables",
                               technologies: ["Lisp", "Fortran"])],
            interests: ["Poetry", "Chess"]
        )
        var cv = CV(id: id, title: "My private list name", personal: personal, sections: sections, design: design, language: language)
        guard let unplaced = NotPlacedText(text: "Sang in the cathedral choir", heading: "Elsewhere"),
              let job = cv.sections.experiences.first?.id,
              let engine = LineID("r5").flatMap({ TradeLine(id: $0, source: "https://www.onetonline.org/link/summary/15-2021.00") }),
              let letters = LineID("sj3").flatMap({ TradeLine(id: $0, source: "model") }),
              let open = LineProposal(line: engine, form: form("a"), place: .experience(job),
                                      pieces: [.text("Ran the Difference Engine for "), .gap(.counted("tenure", one: "season", other: "seasons"))],
                                      label: .typicalOfTheTrade),
              let removed = LineProposal(line: letters, form: form("b"), place: .summary,
                                         pieces: [.text("Corresponded with "), .answer(.plain("mentor"), "Mary Somerville")],
                                         label: .fromAnswers, state: .removed)
        else { preconditionFailure("fixture draft") }
        do {
            try cv.setDraft(DraftBlock(origins: [.personal(.fullName): .imported, cv.sections.place(.skillName, at: 1): .imported],
                                       notPlaced: [unplaced], proposals: [open, removed]))
        } catch {
            preconditionFailure("fixture draft: \(error)")
        }
        return cv
    }
}
