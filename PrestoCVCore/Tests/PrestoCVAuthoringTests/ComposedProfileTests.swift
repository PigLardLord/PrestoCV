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
/// A line with no full stop, which the profile gives it.
private let forklift = proposal("p4", [.text("Uso del muletto")])
private let ownWords = "Sono preciso, puntuale e mi piace lavorare in squadra."

private let italian = ProfileTexts(
    oneYear: "{years} anno di esperienza.", years: "{years} anni di esperienza.", yearWords: ["anno", "anni"],
    ageBefore: ["ho", "età"], ageAfter: ["età"],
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

    @Test("the person's age is not their experience: the years are said",
          arguments: ["Ho 45 anni.", "Ho 45 anni e vivo a Roma.", "Ho quarantacinque anni, sono preciso.",
                      "Età: 45 anni", "Cuoco, 45 anni di età."])
    func age(words: String) throws {
        let profile = try #require(try cv(words).composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(profile.sentences.map(\.source) == [.years, .qualities, .text])
    }

    @Test("years of experience said with the words of an age still count",
          arguments: ["Ho 5 anni di esperienza.", "Ho lavorato 5 anni.", "Ho 45 anni, di cui 20 anni in cucina."])
    func experienceWithTheWordsOfAnAge(words: String) throws {
        let profile = try #require(try cv(words).composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(profile.sentences.map(\.source) == [.qualities, .text])
    }

    @Test("years and qualities said only in a sentence left out are said")
    func saidOnlyInACutOffSentence() throws {
        let profile = try #require(try cv("Affidabilità provata da 7 anni e").composedProfile(
            from: told([reliability]), texts: italian) { $0.hasSuffix(" e") })
        #expect(profile.text == "5 anni di esperienza. Affidabilità.")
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

    @Test("a quality of the person's own is not taken for a part of another word, and its stop goes in the list")
    func ownQualities() throws {
        func said(_ labels: [String], beside words: String) throws -> [String] {
            let qualities = labels.map { ProfileAnswers.Quality(label: $0, token: nil) }
            let profile = try cv(words, skills: labels)
                .composedProfile(from: told(years: nil, qualities), texts: italian, isCutOff: whole)
            return profile?.sentences.filter { $0.source == .qualities }.map(\.text) ?? []
        }
        for words in ["Lavoro in sicurezza.", "Lavoro in procura.", "Lavoro curato."] {
            #expect(try said(["Cura"], beside: words) == ["Cura."])
        }
        #expect(try said(["Cura"], beside: "Lavoro con cura, sempre.") == [])
        #expect(try said(["Sono puntuale.", "paziente"], beside: "") == ["Sono puntuale, paziente."])
        #expect(try said(["- puntuale", "Puntuale"], beside: "") == ["Puntuale."])
        #expect(try said(["Sempre puntuale!"], beside: "") == ["Sempre puntuale!"])
    }

    @Test("a quality of the person's own that a fixed text says is said once")
    func ownQualityLikeAFixedOne() throws {
        let own = ProfileAnswers.Quality(label: "affidabilità", token: nil)
        let profile = try cv("", skills: ["Affidabilità", "affidabilità"])
            .composedProfile(from: told([reliability, own], aboutThem: nil), texts: italian, isCutOff: whole)
        #expect(profile?.text == "5 anni di esperienza. Affidabilità.")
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

    // MARK: Line breaks and lists

    /// The sentences composed of `words` alone, with one quality so that there is a proposal. A text that ends with
    /// "e" or "in una" is cut off.
    private func sentences(of words: String) throws -> (own: [String], leftOut: [String]) {
        let profile = try #require(try cv(words, skills: ["Precisione"])
            .composedProfile(from: told(years: nil), texts: italian) { $0.hasSuffix(" e") || $0.hasSuffix(" in una") })
        return (profile.sentences.filter { $0.source != .qualities }.map(\.text), profile.leftOut)
    }

    @Test("a word after which a sentence goes on joins the next line, and leaves nothing out at the end", arguments: [
        ("Ich suche eine\nStelle im Lager", ["Ich suche eine Stelle im Lager."]),
        ("Ich mag Kuchen und backe EINEN\nNun suche ich", ["Ich mag Kuchen und backe EINEN Nun suche ich."]),
        ("Ich suche eine", ["Ich suche eine."]), ("Ich suche eine.\nStelle", ["Ich suche eine.", "Stelle."]),
        ("Ich mag Vereine\nStelle gesucht", ["Ich mag Vereine.", "Stelle gesucht."]),
    ])
    func goesOnAfter(words: String, expected: [String]) throws {
        let german = ProfileTexts(
            oneYear: "{years} Jahr.", years: "{years} Jahre.", yearWords: ["jahre"], ageBefore: [], ageAfter: [],
            qualities: [:], and: "und", goesOnAfter: ["eine", "einen"])
        let profile = try #require(try cv(words).composedProfile(from: told(aboutThem: nil), texts: german,
                                                                 isCutOff: whole))
        #expect(profile.sentences.filter { $0.source == .text }.map(\.text) == expected && profile.leftOut.isEmpty)
    }

    @Test("a line break inside a sentence ends nothing: the lines are joined, with no word or stop of the app",
          arguments: [("Cerco lavoro in una cucina\ndove poter crescere.",
                       ["Cerco lavoro in una cucina dove poter crescere."]),
                      ("Cerco lavoro in una\nTrattoria", ["Cerco lavoro in una Trattoria."]),
                      ("Sono preciso,\nPuntuale", ["Sono preciso, Puntuale."]),
                      ("Cerco lavoro\n(anche di notte)", ["Cerco lavoro (anche di notte)."]),
                      ("Sono preciso\nHo la patente B", ["Sono preciso.", "Ho la patente B."]),
                      ("Sono preciso.\nho la patente B", ["Sono preciso.", "ho la patente B."]),
                      ("Sono preciso\n\nho la patente B", ["Sono preciso.", "ho la patente B."])])
    func wrapped(words: String, expected: [String]) throws {
        #expect(try sentences(of: words).own == expected)
    }

    @Test("the marks of a list stay out of the paragraph",
          arguments: [("- Uso del muletto\n- Inventario", ["Uso del muletto.", "Inventario."]),
                      ("•Uso del muletto\n• Inventario.", ["Uso del muletto.", "Inventario."]),
                      ("1. Uso del muletto\n2) Inventario", ["Uso del muletto.", "Inventario."]),
                      ("Cerco:\n– un posto fisso\n– turni", ["Cerco: un posto fisso, turni."]),
                      ("* uso del muletto;\n* inventario", ["uso del muletto; inventario."]),
                      ("- Uso del\nmuletto\n-\n- Inventario", ["Uso del muletto.", "Inventario."]),
                      ("2010. Un buon anno", ["2010. Un buon anno."]), ("2010 e poi", ["2010 e poi."]),
                      ("-5 gradi in cella", ["-5 gradi in cella."])])
    func listMarks(words: String, expected: [String]) throws {
        #expect(try sentences(of: words).own == expected)
    }

    @Test("a number at the start of a line is the mark of a list only in a list of numbers, else the person's own",
          arguments: [("Cerco lavoro in una\n1. Classe come cuoco", ["Cerco lavoro in una 1. Classe come cuoco."]),
                      ("Lavoro qui dal\n1. Mai 2019 come cuoco.", ["Lavoro qui dal 1. Mai 2019 come cuoco."]),
                      ("Sono cuoco,\n1. Mai 2019\n2. Giugno", ["Sono cuoco, 1. Mai 2019 2. Giugno."]),
                      ("Sono cuoco.\n1. Mai 2019 ho iniziato", ["Sono cuoco.", "1. Mai 2019 ho iniziato."]),
                      ("3. Platz al concorso", ["3. Platz al concorso."]),
                      ("Le mie doti:\n1. Preciso\n2. Puntuale", ["Le mie doti:", "Preciso.", "Puntuale."]),
                      ("1. Preciso\n\n2. Uso del\nmuletto\n3) Puntuale",
                       ["Preciso.", "Uso del muletto.", "Puntuale."])])
    func numbers(words: String, expected: [String]) throws {
        #expect(try sentences(of: words).own == expected)
    }

    @Test("the entries of a list of numbers are read whatever ends the line before", arguments: [
        ("1. precisione,\n2. puntualità,\n3. ordine.", ["precisione, puntualità, ordine."]),
        ("1. precisione;\n2. puntualità;\n3. ordine.", ["precisione; puntualità; ordine."]),
        ("1. precisione\n2. puntualità\n3. ordine", ["precisione, puntualità, ordine."]),
        ("1) precisione,\n2) puntualità,\n3) ordine", ["precisione, puntualità, ordine."]),
        ("1. Lavoro in una\n2. Uso del muletto", ["Uso del muletto."]),
        ("1. precisione,\nanche fine,\n2. ordine", ["precisione, anche fine, ordine."]),
    ])
    func entries(words: String, expected: [String]) throws {
        let own = try sentences(of: words).own
        #expect(own == expected)
    }

    @Test("a German date broken after its article keeps its day")
    func dateAcrossLines() throws {
        let german = ProfileTexts(
            oneYear: "{years} Jahr.", years: "{years} Jahre.", yearWords: ["jahre"], ageBefore: [], ageAfter: [],
            qualities: [:], and: "und", goesOnAfter: ["dem"])
        let words = "Ich arbeite hier seit dem\n1. Mai 2019 als Koch."
        let profile = try cv(words).composedProfile(from: told(aboutThem: nil), texts: german, isCutOff: whole)
        #expect(profile?.sentences.last?.text == "Ich arbeite hier seit dem 1. Mai 2019 als Koch.")
    }

    @Test("a number in a quality of the person's own stays")
    func numberInAQuality() throws {
        let own = ProfileAnswers.Quality(label: "3. Platz al concorso", token: nil)
        let profile = try cv("", skills: [own.label])
            .composedProfile(from: told([own], aboutThem: nil), texts: italian, isCutOff: whole)
        #expect(profile?.sentences.last?.text == "3. Platz al concorso.")
    }

    @Test("a text with a number that the person said ends there is not left out")
    func endMeantWithANumber() throws {
        func isCutOff(_ text: String) -> Bool { text.hasSuffix(" con") }
        var cv = try cv("1. Lavoro con")
        let text = try #require(cv.ownTexts(isCutOff: isCutOff).first)
        try cv.answer(.leaveAsItIs, to: text, isCutOff: isCutOff)
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: isCutOff))
        #expect(profile.leftOut.isEmpty && profile.sentences.last?.text == "1. Lavoro con.")
    }

    @Test("only a sentence whose last line seems cut off is left out, whole")
    func cutOffAcrossLines() throws {
        let read = try sentences(of: "Lavoro bene.\nCerco lavoro in una cucina\ngrande e")
        #expect(read.own == ["Lavoro bene."] && read.leftOut == ["Cerco lavoro in una cucina grande e"])
    }

    @Test("a sentence written twice is said once, with or without its full stop")
    func duplicates() throws {
        #expect(try sentences(of: "Sono preciso\nLavoro bene.\nSono preciso.").own == ["Sono preciso.", "Lavoro bene."])
    }

    @Test("a sentence that ends with a mark inside its brackets or quotes gets no second one",
          arguments: ["Cerco lavoro (anche part-time.)", "Dico sempre «si può fare!»"])
    func endedInside(words: String) throws {
        #expect(try sentences(of: words).own == [words])
    }

    @Test("a name that ends with a sign still gets its full stop")
    func signIsNoStop() throws {
        #expect(try sentences(of: "Programmo in C#").own == ["Programmo in C#."])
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

    /// A CV with `words` that uses the profile composed with `lines` ticked.
    private func using(_ lines: [LineProposal], _ words: String = ownWords) throws -> CV {
        var cv = try cv(words, ticking: lines)
        cv.use(try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole)))
        return cv
    }

    /// Takes the line back as the list does.
    private func untick(_ line: LineProposal, in cv: inout CV) throws -> LineChange {
        let change = try cv.changeLine(line.line.id, offered: line) { cv throws(ProposalError) in
            try cv.unconfirm(line: line.line.id)
        }
        return try #require(change)
    }

    @Test("the lines in the profile stay ticked, and a second tick writes none twice")
    func linesStayTicked() throws {
        var cv = try using([experience, orders])
        let used = cv
        #expect(cv.readyLines(offered: [experience, orders]).map(\.standing)
            == [.taken("5 anni di esperienza nei magazzini."),
                .taken("Preparazione degli ordini e ricevimento merci.")])
        try cv.confirm(line: orders.line.id)
        #expect(cv == used)
    }

    @Test("a line unticked leaves the profile with every other word as it was, and undone, all is back",
          arguments: [
              (experience, "Preparazione degli ordini e ricevimento merci. Uso del muletto. Affidabilità e attenzione "
                  + "ai dettagli. " + ownWords),
              (orders, "5 anni di esperienza nei magazzini. Uso del muletto. Affidabilità e attenzione ai dettagli. "
                  + ownWords),
              (forklift, "5 anni di esperienza nei magazzini. Preparazione degli ordini e ricevimento merci. "
                  + "Affidabilità e attenzione ai dettagli. " + ownWords)])
    func untickInside(line: LineProposal, left: String) throws {
        var cv = try using([experience, orders, forklift])
        let used = cv
        let change = try untick(line, in: &cv)
        #expect(cv.personal.summary == left)
        let others = [experience, orders, forklift].filter { $0 != line }.map(\.line.id)
        #expect(cv.draft?.records.map(\.line.id) == others && cv.draft?.handled == [])
        #expect(cv.readyLines(offered: [line]).first?.standing == .offered)
        #expect(cv.saveCheck() == .ok)
        try cv.undo(change)
        #expect(cv == used)
    }

    @Test("the last line of a profile, or the only one, leaves no space behind")
    func untickAtTheEnd() throws {
        var last = try cv("", ticking: [orders, forklift])
        last.use(try #require(last.composedProfile(from: told(years: nil, [], aboutThem: nil), texts: italian,
                                                   isCutOff: whole)))
        let used = last
        let first = try untick(forklift, in: &last)
        #expect(last.personal.summary == "Preparazione degli ordini e ricevimento merci.")
        let second = try untick(orders, in: &last)
        #expect(last.personal.summary.isEmpty)
        try last.undo(second)
        try last.undo(first)
        #expect(last == used)
    }

    @Test("after the person changed another sentence a line is still ticked, and comes out alone")
    func untickAfterAnEdit() throws {
        var cv = try using([experience, orders])
        var details = cv.personal
        details.summary = "Magazziniere\n"
            + details.summary.replacingOccurrences(of: "Sono preciso", with: "Sono ordinato") + "\nLibero."
        cv.setPersonalDetails(details)
        #expect(cv.draft?.origins[.personal(.summary)] == nil)
        #expect(cv.draft?.records.map(\.line.id) == [experience.line.id, orders.line.id])
        _ = try untick(orders, in: &cv)
        #expect(cv.personal.summary == details.summary
            .replacingOccurrences(of: "Preparazione degli ordini e ricevimento merci. ", with: ""))
    }

    @Test("a sentence the person moved to a line of its own takes the line with it",
          arguments: ["Uso del muletto.\nLibero.", "Libero.\nUso del muletto.", "Libero.\n Uso del muletto. "])
    func untickAloneOnItsLine(summary: String) throws {
        var cv = try using([orders, forklift])
        var details = cv.personal
        details.summary = summary
        cv.setPersonalDetails(details)
        _ = try untick(forklift, in: &cv)
        #expect(cv.personal.summary == "Libero.")
    }

    @Test("a line the person changed in the profile stays as theirs", arguments: [
        ("ricevimento merci.", "ricevimento merci pesanti."), ("Preparazione degli", "Ottima Preparazione degli"),
        ("ricevimento merci.", "ricevimento merci..."), ("Preparazione degli", "\"Preparazione degli"),
    ])
    func changedInside(old: String, new: String) throws {
        var cv = try using([experience, orders])
        var details = cv.personal
        details.summary = details.summary.replacingOccurrences(of: old, with: new)
        cv.setPersonalDetails(details)
        #expect(cv.draft?.records.map(\.line.id) == [experience.line.id])
        #expect(cv.draft?.handled == [orders.line.id])
        #expect(cv.readyLines(offered: [orders]).first?.standing == .offered)
        try cv.letGo(line: orders.line.id)
        #expect(cv.personal.summary == details.summary)
    }

    @Test("a sentence the person had written before the tick stays when the line is unticked")
    func ownSentenceStays() throws {
        var cv = try cv("Uso del muletto.\n" + ownWords)
        try cv.keep(forklift)
        try cv.confirm(line: forklift.line.id)
        #expect(cv.personal.summary == "Uso del muletto.\n" + ownWords, "the line has no stop, and is there")
        cv.use(try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole)))
        let used = cv.personal.summary
        #expect(cv.readyLines(offered: [forklift]).first?.standing == .taken("Uso del muletto"))
        try cv.letGo(line: forklift.line.id)
        #expect(cv.personal.summary == used && used.contains("Uso del muletto."))
    }

    @Test("a line the person also wrote themselves is theirs in the profile")
    func writtenAfterTheTick() throws {
        var cv = try cv("", ticking: [forklift])
        var details = cv.personal
        details.summary += "\nUso del muletto."
        cv.setPersonalDetails(details)
        let profile = try #require(cv.composedProfile(from: told(aboutThem: nil), texts: italian, isCutOff: whole))
        #expect(profile.text == "5 anni di esperienza. Affidabilità e attenzione ai dettagli. Uso del muletto.")
        #expect(profile.sentences.last?.source == .text)
        cv.use(profile)
        #expect(cv.draft?.records == [] && cv.draft?.handled == [forklift.line.id])
    }

    @Test("a profile composed again keeps the ticks of the one before it")
    func usedTwice() throws {
        var cv = try using([orders])
        try cv.keep(forklift)
        try cv.confirm(line: forklift.line.id)
        let before = cv
        let change = cv.use(try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole)))
        #expect(cv.draft?.records.map(\.line.id) == [orders.line.id, forklift.line.id] && cv.draft?.handled == [])
        let used = cv
        _ = try untick(orders, in: &cv)
        #expect(!cv.personal.summary.contains("Preparazione") && cv.personal.summary.contains("Uso del muletto."))
        cv = used
        let undone = cv.undo(try #require(change))
        #expect(undone && cv == before)
    }

    @Test("the undo of a tick takes the line out of a profile used since")
    func undoTheTickAfterUse() throws {
        var cv = try cv(ticking: [orders])
        let change = try cv.changeLine(forklift.line.id, offered: forklift) { cv throws(ProposalError) in
            try cv.confirm(line: forklift.line.id)
        }
        cv.use(try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole)))
        let used = cv.personal.summary
        try cv.undo(try #require(change))
        #expect(cv.personal.summary == used.replacingOccurrences(of: "Uso del muletto. ", with: ""))
        #expect(cv.draft?.records.map(\.line.id) == [orders.line.id])
    }

    @Test("a ticked line the person goes on writing after is theirs, as where no profile was composed")
    func extendedLine() throws {
        var cv = try cv("", ticking: [orders])
        var details = cv.personal
        details.summary += " Anche di notte."
        cv.setPersonalDetails(details)
        #expect(cv.draft?.records == [] && cv.draft?.handled == [orders.line.id])
    }

    @Test("the person's words for a line of the profile take its place there as a sentence, and can be undone",
          arguments: [orders, forklift])
    func rewriteInside(line: LineProposal) throws {
        var cv = try using([experience, orders, forklift])
        let used = cv
        let id = line.line.id
        let change = try cv.changeLine(id, offered: line) { cv throws(ProposalError) in
            try cv.rewrite(line: id, offered: line, as: "Guido il muletto")
        }
        let words = line == orders ? "Preparazione degli ordini e ricevimento merci." : "Uso del muletto."
        #expect(cv.personal.summary == used.personal.summary.replacingOccurrences(of: words, with: "Guido il muletto."))
        #expect(cv.draft?.handled == [id])
        try cv.undo(try #require(change))
        #expect(cv == used)
    }

    @Test("the person's own words over a profile are theirs, keep the ticks of the lines left, and can be undone")
    func useAsEdited() throws {
        var cv = try cv(ticking: [experience, orders])
        let before = cv
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        let words = profile.text.replacingOccurrences(of: "ricevimento merci", with: "carico merci")
            .replacingOccurrences(of: "dettagli. ", with: "dettagli.\n")
        let change = try cv.use(profile, as: "  " + words + "\n")
        #expect(cv.personal.summary == words && change.isHeld(by: cv))
        #expect(cv.draft?.origins[.personal(.summary)] == nil)
        #expect(cv.draft?.records.map(\.line.id) == [experience.line.id])
        #expect(cv.saveCheck() == .ok)
        let undone = cv.undo(change)
        #expect(undone && cv == before)
    }

    @Test("the words of the profile itself, given as the person's, are the profile used")
    func useAsItIs() throws {
        var one = try cv(ticking: [orders]), other = one
        let profile = try #require(one.composedProfile(from: told(), texts: italian, isCutOff: whole))
        let change = one.use(profile)
        #expect(try other.use(profile, as: profile.text) == change && one == other)
    }

    @Test("blank words, too many, or another text in the CV are refused, and the CV stays as it is")
    func useRefused() throws {
        var cv = try cv(ticking: [orders])
        let before = cv
        let profile = try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole))
        #expect(throws: TextAnswerError.emptyText) { try cv.use(profile, as: " \n ") }
        let long = String(repeating: "a", count: CVLimits.maxTextCharacters + 1)
        #expect(throws: TextAnswerError.noRoom) { try cv.use(profile, as: long) }
        #expect(cv == before)
        var details = cv.personal
        details.summary = "Un altro testo."
        cv.setPersonalDetails(details)
        let edited = cv
        #expect(throws: TextAnswerError.textChanged) { try cv.use(profile, as: "Mie parole.") }
        #expect(cv == edited)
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

    @Test("only the two texts known, the text of before comes back with its ticks, and can be left again")
    func takeBack() throws {
        var cv = try cv(ticking: [experience, orders])
        let before = cv
        cv.use(try #require(cv.composedProfile(from: told(), texts: italian, isCutOff: whole)))
        let used = cv
        let change = try cv.takeBack(used.personal.summary, to: before.personal.summary)
        #expect(cv == before)
        let undone = cv.undo(change)
        #expect(undone && cv == used)
        try cv.takeBack(used.personal.summary, to: "")
        #expect(cv.personal.summary.isEmpty && cv.draft?.records.contains { $0.place == .summary } != true)
    }

    @Test("a text of before does not come back over another text, or when a CV cannot hold it")
    func takeBackRefused() throws {
        var cv = try cv(ticking: [orders])
        let before = cv
        #expect(throws: TextAnswerError.textChanged) { try cv.takeBack("Un altro testo.", to: "Prima.") }
        #expect(throws: TextAnswerError.noRoom) {
            try cv.takeBack(before.personal.summary, to: String(repeating: "a", count: CVLimits.maxTextCharacters + 1))
        }
        #expect(cv == before)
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
