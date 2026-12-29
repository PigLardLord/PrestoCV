import Foundation
import Testing
import PrestoCVCoreTestSupport
import PrestoCVDomain

private let years = LineSlot.counted("years", one: "anno", other: "anni")

private func proposal(_ id: String, _ pieces: [ProposalPiece]) -> LineProposal {
    LineProposal(line: TradeLine(id: LineID(id)!, source: "prestocv")!,
                 form: FormHash(String(repeating: "a", count: 64))!, place: .summary, pieces: pieces,
                 label: .typicalOfTheTrade)!
}

private let experience = proposal("p1", [.answer(years, "5"), .text(" di esperienza nei magazzini.")])
private let orders = proposal("p2", [.text("Preparazione degli ordini e ricevimento merci.")])
private let ownWords = "Sono preciso, puntuale e mi piace lavorare in squadra."

private let italian = ProfileTexts(
    oneYear: "{years} anno di esperienza.", years: "{years} anni di esperienza.", yearWords: ["anno", "anni"],
    qualities: ["reliability": "affidabilità", "precision": "attenzione ai dettagli", "teamwork": "lavoro in squadra"],
    and: "e")

private let reliability = ProfileAnswers.Quality(label: "Affidabilità", token: "reliability")
private let precision = ProfileAnswers.Quality(label: "Precisione", token: "precision")
private let teamwork = ProfileAnswers.Quality(label: "Lavoro in squadra", token: "teamwork")

private func told(years: Int? = 5, _ qualities: [ProfileAnswers.Quality] = [reliability, precision],
                  aboutThem: String? = ownWords) -> ProfileAnswers {
    ProfileAnswers(years: years, yearsSlot: "years", qualities: qualities, aboutThem: aboutThem)
}

/// A CV with `summary`, the skills the coach wrote for the qualities, and `lines` ticked.
private func cv(_ summary: String = ownWords, ticking lines: [LineProposal] = [],
                skills: [String] = ["Affidabilità", "Precisione", "Lavoro in squadra"]) throws -> CV {
    var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: summary),
                sections: CVSections(skills: skills.map { Skill(name: $0) }))
    for line in lines {
        try cv.keep(line)
        try cv.confirm(line: line.line.id)
    }
    return cv
}

private func whole(_: String) -> Bool { false }

@Suite("#993 · the profile composed by code")
struct ComposedProfileTests {
    // MARK: What it joins

    @Test("the lines ticked, the qualities and the answer are joined in that order, each with where it comes from")
    func inOrder() throws {
        let cv = try cv(ticking: [experience, orders])
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(profile.text == "5 anni di esperienza nei magazzini. Preparazione degli ordini e ricevimento merci. "
            + "Affidabilità e attenzione ai dettagli. Sono preciso, puntuale e mi piace lavorare in squadra.")
        #expect(profile.sentences.map(\.source)
            == [.line(experience.line.id), .line(orders.line.id), .qualities, .answer])
        #expect(profile.leftOut.isEmpty)
    }

    @Test("with no line ticked the years are said in the app's words, before the qualities")
    func noLine() throws {
        let profile = try #require(try cv().composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(profile.text == "5 anni di esperienza. Affidabilità e attenzione ai dettagli. " + ownWords)
        #expect(profile.sentences.map(\.source) == [.years, .qualities, .answer])
    }

    @Test("the years are said once: not again when a line or the person's words say them",
          arguments: ["Magazziniere da cinque anni.", "Lavoro qui da 7 ANNI.", "Un anno in cantiere."])
    func yearsOnce(words: String) throws {
        let own = try #require(try cv(words).composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(own.sentences.map(\.source) == [.qualities, .text])
        let line = proposal("p3", [.text("Magazziniere: "), .answer(.plain("years"), "cinque"), .text(".")])
        let ticked = try #require(
            try cv(ticking: [line]).composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(ticked.sentences.map(\.source) == [.line(line.line.id), .qualities, .answer])
    }

    @Test("another number does not hide the years", arguments: ["Patente B dal 2010.", "Annotazioni precise."])
    func anotherNumber(words: String) throws {
        let profile = try #require(try cv(words).composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(profile.sentences.map(\.source) == [.years, .qualities, .text])
    }

    @Test("no years and 0 years say nothing, and one year is in the singular",
          arguments: [(nil, nil), (0, nil), (1, "1 anno di esperienza."), (2, "2 anni di esperienza.")]
              as [(Int?, String?)])
    func countedYears(count: Int?, sentence: String?) throws {
        let profile = try #require(
            try cv().composedProfile(from: told(years: count), texts: italian, isCutOff: whole))
        #expect(profile.sentences.first { $0.source == .years }?.text == sentence)
    }

    @Test("no answer about themselves leaves the lines and the qualities")
    func noAnswer() throws {
        let cv = try cv("", ticking: [orders])
        let profile = try #require(
            cv.composedProfile(from: told(years: nil, aboutThem: nil), texts: italian, isCutOff: whole))
        #expect(profile.text
            == "Preparazione degli ordini e ricevimento merci. Affidabilità e attenzione ai dettagli.")
    }

    @Test("one, two and three qualities read as a list, and those in the person's own words stand apart")
    func qualities() throws {
        func said(_ qualities: [ProfileAnswers.Quality]) throws -> [String] {
            let skills = qualities.map(\.label)
            let profile = try cv("", skills: skills).composedProfile(
                from: told(years: nil, qualities, aboutThem: nil), texts: italian, isCutOff: whole)
            return try #require(profile).sentences.map(\.text)
        }
        let patient = ProfileAnswers.Quality(label: "paziente", token: nil)
        let punctual = ProfileAnswers.Quality(label: "puntuale", token: nil)
        #expect(try said([precision]) == ["Attenzione ai dettagli."])
        #expect(try said([teamwork, reliability, precision])
            == ["Lavoro in squadra, affidabilità e attenzione ai dettagli."])
        #expect(try said([reliability, patient, punctual]) == ["Affidabilità.", "Paziente, puntuale."])
    }

    @Test("a quality the person took out of the CV is not said, nor is one the profile says already")
    func qualitiesInTheCV() throws {
        let one = try #require(try cv(skills: ["Precisione"])
            .composedProfile(from: told(years: nil), texts: italian, isCutOff: whole))
        #expect(one.sentences.map(\.text) == ["Attenzione ai dettagli.", ownWords])
        let said = "Lavoro con Attenzione ai dettagli."
        let other = try #require(try cv(said).composedProfile(from: told(years: nil), texts: italian, isCutOff: whole))
        #expect(other.sentences.map(\.text) == ["Affidabilità.", said])
    }

    @Test("in a language with no fixed texts only what the person has is joined")
    func noTexts() throws {
        let cv = try cv(ticking: [orders])
        let profile = try #require(cv.composedProfile(from: told(), texts: nil, isCutOff: whole))
        #expect(profile.sentences.map(\.source) == [.line(orders.line.id), .answer])
    }

    @Test("a sentence with no full stop gets one, and nothing else of it changes",
          arguments: [("Cerco un posto fisso", "Cerco un posto fisso."), ("Cerco un posto!", "Cerco un posto!"),
                      ("Cerco un posto (fisso)", "Cerco un posto (fisso)."), ("  Due  spazi. ", "Due  spazi.")])
    func fullStop(words: String, sentence: String) throws {
        let profile = try #require(try cv(words).composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(profile.sentences.last?.text == sentence)
    }

    // MARK: When there is a proposal

    @Test("nothing is proposed when the CV has nothing to join: no text, one sentence, or one line ticked")
    func nothingToJoin() throws {
        let nothing = told(years: nil, [])
        #expect(try cv("").composedProfile(from: nothing, texts: italian, isCutOff: whole) == nil)
        #expect(try cv("Cerco un posto").composedProfile(from: nothing, texts: italian, isCutOff: whole) == nil)
        #expect(try cv("", ticking: [orders]).composedProfile(from: nothing, texts: italian, isCutOff: whole) == nil)
    }

    @Test("a sentence that seems cut off stays out, and is named")
    func cutOff() throws {
        let cv = try cv("Sono preciso e", ticking: [orders])
        let profile = try #require(
            cv.composedProfile(from: told(years: nil), texts: italian) { $0.hasSuffix(" e") })
        #expect(profile.sentences.map(\.source) == [.line(orders.line.id), .qualities])
        #expect(profile.leftOut == ["Sono preciso e"])
    }

    @Test("a text the CV could not hold is not proposed")
    func tooLong() throws {
        let long = String(repeating: "a", count: CVLimits.maxTextCharacters)
        #expect(try cv(long).composedProfile(from: told(), texts: italian, isCutOff: whole) == nil)
    }

    @Test("the proposal follows the text the CV has now, line by line")
    func followsTheText() throws {
        var cv = try cv(ticking: [orders])
        var details = cv.personal
        details.summary = "Preparazione degli ordini.\nSono preciso."
        cv.setPersonalDetails(details)
        let profile = try #require(cv.composedProfile(from: told(years: nil, []), texts: italian, isCutOff: whole))
        #expect(profile.sentences.map(\.text) == ["Preparazione degli ordini.", "Sono preciso."])
        #expect(profile.sentences.map(\.source) == [.text, .text])
    }

    // MARK: Using it

    @Test("used, it is the CV's profile with its own origin, and nothing is proposed again")
    func use() throws {
        var cv = try cv(ticking: [experience, orders])
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        let change = cv.use(profile)
        #expect(change != nil)
        #expect(cv.personal.summary == profile.text)
        #expect(cv.draft?.origins[.personal(.summary)] == .composed)
        #expect(cv.saveCheck() == .ok)
        #expect(cv.composedProfile(from: told([teamwork]), texts: italian, isCutOff: whole) == nil)
    }

    @Test("an edit makes the profile the person's own, and says nothing twice")
    func editedAfterwards() throws {
        var cv = try cv(ticking: [experience])
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        cv.use(profile)
        var details = cv.personal
        details.summary += " Disponibile su turni."
        cv.setPersonalDetails(details)
        #expect(cv.draft?.origins[.personal(.summary)] == nil)
        #expect(cv.composedProfile(from: told(), texts: italian, isCutOff: whole) == nil)
    }

    @Test("the lines in the profile are still in the CV for the list, and a tick writes none twice")
    func linesStayTaken() throws {
        var cv = try cv(ticking: [experience, orders])
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        cv.use(profile)
        #expect(cv.readyLines(offered: [experience, orders]).map(\.standing)
            == [.taken("5 anni di esperienza nei magazzini."),
                .taken("Preparazione degli ordini e ricevimento merci.")])
        try cv.letGo(line: orders.line.id)
        try cv.keep(orders)
        try cv.confirm(line: orders.line.id)
        #expect(cv.personal.summary == profile.text)
    }

    @Test("the person's words for a line of the profile take its place there, and can be undone")
    func rewriteInside() throws {
        var cv = try cv(ticking: [experience, orders])
        cv.use(try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole)))
        let used = cv.personal.summary
        let id = orders.line.id
        let change = try cv.changeLine(id, offered: orders) { cv throws(ProposalError) in
            try cv.rewrite(line: id, offered: orders, as: "Uso del muletto.")
        }
        #expect(cv.personal.summary == used.replacingOccurrences(
            of: "Preparazione degli ordini e ricevimento merci.", with: "Uso del muletto."))
        try cv.undo(try #require(change))
        #expect(cv.personal.summary == used)
    }

    @Test("undone, the text, the ticks and the marks are as they were")
    func undo() throws {
        var cv = try cv(ticking: [experience, orders])
        let before = cv
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        let used = cv.use(profile)
        let change = try #require(used)
        let undone = cv.undo(change)
        #expect(undone && cv == before)
    }

    @Test("a profile is not used on another text, nor undone once the text changed")
    func otherText() throws {
        var cv = try cv(ticking: [orders])
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        var other = cv
        var details = other.personal
        details.summary = "Un altro testo."
        other.setPersonalDetails(details)
        let untouched = other
        let refused = other.use(profile)
        #expect(refused == nil && other == untouched)
        let used = cv.use(profile)
        let change = try #require(used)
        cv.setPersonalDetails(details)
        let edited = cv
        let undone = cv.undo(change)
        #expect(!undone && cv == edited)
    }

    @Test("the origin reaches the stored CV with the editor's text, and goes when the text does")
    func heldByTheStoredCV() throws {
        let stored = try cv(ticking: [orders])
        var shown = stored
        shown.use(try #require(shown.composedProfile(from: told(), texts: italian, isCutOff: whole)))
        let held = stored.holding(contentOf: shown)
        #expect(held.draft?.origins[.personal(.summary)] == .composed)
        #expect(held.holding(contentOf: stored).draft?.origins[.personal(.summary)] == nil)
    }
}
