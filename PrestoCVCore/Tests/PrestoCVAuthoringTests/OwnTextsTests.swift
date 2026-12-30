import Foundation
import Testing
import PrestoCVDomain
import PrestoCVCoreTestSupport

private let hash = String(repeating: "0123456789abcdef", count: 4)

/// A stand-in for the rule of the corrections: a text cut off ends with "con" or a comma.
private func isCutOff(_ text: String) -> Bool { text.hasSuffix(" con") || text.hasSuffix(",") }

private func ticked(_ id: String, _ text: String, at place: ProposalPlace) throws -> LineProposal {
    let line = try #require(LineID(id).flatMap { TradeLine(id: $0, source: "prestocv") })
    let form = try #require(FormHash(hash))
    return try #require(LineProposal(line: line, form: form, place: place, pieces: [.text(text)],
                                     label: .typicalOfTheTrade))
}

/// Luca's CV as the coach leaves it: his texts are marked as answers.
private func lucasCV(summary: String = "sono preciso e puntuale",
                     work: String = "preparo gli ordini\nScaricavo i camion con",
                     marks: [ValueOrigin?] = [.answered, .answered]) throws -> CV {
    let id = CVID(try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000993")))
    var cv = CV(id: id, personal: PersonalDetails(fullName: "luca ferri", location: "piacenza", summary: summary),
                sections: CVSections(experiences: [Experience(role: "magaziniere", company: "logistica po",
                                                              description: work)],
                                     education: [Education(degree: "diploma", school: "valdarda",
                                                           description: "stage di tre mesi")],
                                     skills: [Skill(name: "muleto")], interests: ["calcio con"]))
    let job = try #require(cv.sections.experiences.first?.id)
    var origins: [ValuePlace: ValueOrigin] = [.personal(.fullName): .answered]
    origins[.personal(.summary)] = marks[0]
    origins[.entry(.experienceDescription, job)] = marks[1]
    try cv.setDraft(DraftBlock(origins: origins, notPlaced: []))
    return cv
}

private extension CV {
    var texts: [OwnText] { ownTexts(isCutOff: isCutOff) }
    var decisions: [TextDecision] { draft?.decisions ?? [] }
    var job: String { sections.experiences.first?.description ?? "" }
    @discardableResult
    mutating func answer(_ answer: TextAnswer, to text: OwnText) throws(TextAnswerError) -> AnswerChange? {
        try self.answer(answer, to: text, isCutOff: isCutOff)
    }
    func text(_ words: String) throws -> OwnText { try #require(texts.first { $0.text == words }) }
    var jobPlace: ValuePlace {
        get throws { .entry(.experienceDescription, try #require(sections.experiences.first?.id)) }
    }
}

private let proposal = "Preparo gli ordini."
private let written = "preparo gli ordini"
private let right = "Lavoro in città.", wrong = "Lavoro in citta."

@Suite("#993 · the texts a person wrote, and what they decide on them")
struct OwnTextsTests {
    // MARK: Which texts

    @Test("the texts are the lines of the summary and of the descriptions, in order: no name, place, skill or interest")
    func whichTexts() throws {
        let cv = try lucasCV()
        #expect(cv.texts.map(\.text)
            == ["sono preciso e puntuale", written, "Scaricavo i camion con", "stage di tre mesi"])
        #expect(cv.texts.map(\.line) == [0, 0, 1, 0])
        #expect(cv.texts.map(\.seemsCutOff) == [false, false, true, false])
    }

    @Test("a value from an import or a composed profile is not the person's text, and one they changed since is")
    func origins() throws {
        let cv = try lucasCV(marks: [.composed, .imported])
        #expect(cv.texts.map(\.text) == ["stage di tre mesi"])
        var changed = cv
        var details = cv.personal
        details.summary = "sono preciso"
        changed.setPersonalDetails(details)
        #expect(changed.texts.map(\.text) == ["sono preciso", "stage di tre mesi"])
    }

    @Test("a ticked line is no text of the person's until they change it")
    func tickedLine() throws {
        var cv = try lucasCV()
        let job = try #require(cv.sections.experiences.first?.id)
        let line = try ticked("d1", "Gestione delle scorte.", at: .experience(job))
        try cv.keep(line)
        try cv.confirm(line: line.line.id)
        #expect(!cv.texts.contains { $0.text == "Gestione delle scorte." })
        try cv.rewrite(line: line.line.id, as: "Gestione delle scorte e ordini")
        #expect(cv.texts.contains { $0.text == "Gestione delle scorte e ordini" })
    }

    @Test("a line of the person's equal to a ticked one is theirs, and a line that holds a ticked sentence is not")
    func equalToATickedLine() throws {
        var cv = try lucasCV(summary: "")
        try cv.keep(ticked("p1", "Cuoca.", at: .summary))
        try cv.confirm(line: try #require(LineID("p1")))
        func write(_ summary: String) {
            var details = cv.personal
            details.summary = summary
            cv.setPersonalDetails(details)
        }
        write("Cuoca.\nCuoca.")
        #expect(cv.texts.filter { $0.place == .personal(.summary) }.map(\.line) == [0])
        let profile = try #require(cv.composedProfile(
            from: ProfileAnswers(years: 5, yearsSlot: "years", qualities: [], aboutThem: nil),
            texts: ProfileTexts(oneYear: "", years: "{years} anni.", yearWords: ["anni"], ageBefore: [], ageAfter: [],
                                qualities: [:], and: "e"), isCutOff: isCutOff))
        cv.use(profile)
        #expect(cv.texts.filter { $0.place == .personal(.summary) }.isEmpty)
        write(cv.personal.summary + " sono puntuale")
        #expect(cv.draft?.records.count == 1)
        #expect(cv.texts.filter { $0.place == .personal(.summary) }.isEmpty)
    }

    @Test("the mark of a list is no part of a text, and stays where it is when the text changes")
    func listMark() throws {
        var cv = try lucasCV(work: "• preparo gli ordini \n\n- Scarico")
        #expect(cv.texts.map(\.text).contains(written))
        try cv.answer(.use(proposal: proposal), to: cv.text(written))
        #expect(cv.job == "• Preparo gli ordini. \n\n- Scarico")
    }

    @Test("a number at the start of a line stays in the CV when the text after it is corrected")
    func numberStays() throws {
        var cv = try lucasCV(work: "Lavoro qui dal\n1. mai 2019 come cuoco")
        let text = try #require(cv.texts.first { $0.text.contains("2019") })
        try cv.answer(.use(proposal: "Mai 2019 come cuoco."), to: text)
        #expect(cv.job == "Lavoro qui dal\n1. Mai 2019 come cuoco.")
    }

    @Test("a text that goes on in the next line in lower case is left out, and one that starts anew is not",
          arguments: [("Lavoro con\npersone anziane", []), ("Lavoro con\nScarico", ["Lavoro con", "Scarico"]),
                      ("Lavoro con\n- scarico", ["Lavoro con", "scarico"]),
                      ("preparo\nscarico", ["preparo", "scarico"])] as [(String, [String])])
    func brokenLine(work: String, texts: [String]) throws {
        let cv = try lucasCV(work: work), place = try cv.jobPlace
        #expect(cv.texts.filter { $0.place == place }.map(\.text) == texts)
    }

    @Test("a text is found again on its line, or where it moved if one alone reads the same, as an answer finds it",
          arguments: [("Scarico\nCarico", 1), ("Turni\nScarico\nCarico", 2), ("Carico\nScarico\nCarico", nil),
                      ("Carico\nCarico", 1), ("Scarico\nCarico merci", nil)] as [(String, Int?)])
    func foundAgain(work: String, line: Int?) throws {
        let text = try lucasCV(work: "Scarico\nCarico").text("Carico")
        var cv = try lucasCV(work: work)
        #expect(cv.current(text, isCutOff: isCutOff)?.line == line)
        let answered = Result { try cv.answer(.use(proposal: "Carico."), to: text) }
        #expect(try line == nil || answered.get()?.line == line)
        if line == nil { #expect(throws: TextAnswerError.textChanged) { try answered.get() } }
    }

    @Test("a sentence cut off that goes on in the next line now is no text to answer, nor is its twin in its place")
    func goesOnNow() throws {
        let text = try lucasCV(work: "Scarico con").text("Scarico con")
        for work in ["Scarico con\ni colleghi", "Turni\nScarico con\ni colleghi\nScarico con"] {
            var cv = try lucasCV(work: work)
            let before = cv
            #expect(cv.current(text, isCutOff: isCutOff) == nil, "\(work)")
            for answer in [TextAnswer.complete(words: "Scarico con cura."), .leaveAsItIs] {
                #expect(throws: TextAnswerError.textChanged) { try cv.answer(answer, to: text) }
            }
            #expect(cv == before)
        }
    }

    // MARK: Answers

    @Test("each answer puts its text in the CV with a decision that keeps the text as written", arguments: [
        (.use(proposal: proposal), proposal, .used),
        (.edit(proposal: proposal, words: " Preparo ordini.\n"), "Preparo ordini.", .edited),
        (.edit(proposal: proposal, words: proposal), proposal, .used),
        (.edit(proposal: proposal, words: written), written, .kept),
        (.keep(proposal: proposal), written, .kept), (.leaveAsItIs, written, .endMeant),
    ] as [(TextAnswer, String, TextDecision.Kind)])
    func answers(answer: TextAnswer, text: String, kind: TextDecision.Kind) throws {
        let cv = try lucasCV()
        var answered = cv
        let made = try answered.answer(answer, to: cv.text(written))
        let change = try #require(made)
        #expect(answered.job == text + "\nScaricavo i camion con")
        #expect(answered.decisions.map(\.kind) == [kind] && answered.decisions.map(\.written) == [written])
        #expect(answered.decisions.first?.proposal == (kind == .endMeant ? nil : proposal))
        let origin = try answered.draft?.origins[cv.jobPlace]
        #expect(origin == (text == written ? .answered : .corrected))
        #expect(answered.saveCheck() == .ok)
        let decided = try #require(answered.texts.first { $0.text == text })
        #expect(decided.decision?.kind == kind && !decided.seemsCutOff)
        let undone = answered.undo(change)
        #expect(undone && answered == cv)
    }

    /// The line, what the person types for its text, the line then, and the text read on it.
    private static let typedMarks: [(line: String, words: String, after: String, text: String)] = [
        ("platz", "3. Platz al concorso", "3. Platz al concorso", "3. Platz al concorso"),
        ("platz", "- - x", "- - x", "- - x"), ("platz", "• x", "• x", "• x"), ("platz", "1) x", "1) x", "1) x"),
        ("platz", "2. x", "2. x", "2. x"), ("platz", "a) x", "a) x", "a) x"), ("a) platz", "a) x", "a) x", "a) x"),
        // The line's own mark stays once
        ("- platz", "x", "- x", "x"), ("- platz", "- x", "- x", "x"), ("• platz ", "•x", "• x ", "x"),
        ("2. platz", "2. x", "2. x", "x"), ("- platz", "- - x", "- - x", "- x"),
        // Another mark is a part of the text, and so is one the text had already
        ("- platz", "3. Platz", "- 3. Platz", "3. Platz"), ("1. platz", "3. Platz", "1. 3. Platz", "3. Platz"),
        ("- platz", "+ 20% di ordini", "- + 20% di ordini", "+ 20% di ordini"),
        ("- - platz", "- x", "- - x", "- x"), ("••platz", "•x", "••x", "•x"),
    ]

    @Test("what the person types in place of a correction is kept whole, and the line's own mark stays once",
          arguments: typedMarks)
    func typedMark(line: String, words: String, after: String, text: String) throws {
        let cv = try lucasCV(work: line + "\nScarico"), place = try cv.jobPlace
        var edited = cv
        let own = try #require(cv.texts.first { $0.place == place })
        let made = try edited.answer(.edit(proposal: "Proposta", words: words), to: own), change = try #require(made)
        #expect(edited.job == after + "\nScarico")
        #expect(edited.decisions.map(\.text) == [text] && edited.saveCheck() == .ok)
        let read = try #require(edited.texts.first { $0.place == place })
        #expect(read.text == text && read.decision == edited.decisions.first)
        #expect(change.isHeld(by: edited) && change.leaves(read))
        var kept = edited
        try kept.answer(.keep(proposal: "Proposta"), to: read)
        #expect(kept.job == cv.job, "the text as written comes back with the mark it had")
        var moved = edited, sections = edited.sections
        sections.experiences[0].description = "Nuovo\n" + edited.job
        moved.setSections(sections)
        #expect(moved.texts.filter { $0.decision != nil }.map(\.line) == [1])
        let undoneLater = moved.undo(change)
        #expect(undoneLater && moved.job == "Nuovo\n" + cv.job && moved.decisions.isEmpty)
        let undone = edited.undo(change)
        #expect(undone && edited == cv)
    }

    @Test("the end the person types is kept whole too, and taken back with the mark it brought", arguments: typedMarks)
    func completedWithAMark(line: String, words: String, after: String, text: String) throws {
        let cv = try lucasCV(work: line + " con\nScarico"), place = try cv.jobPlace
        var done = cv
        let own = try #require(cv.texts.first { $0.place == place })
        let made = try done.answer(.complete(words: words), to: own), change = try #require(made)
        let whole = after.trimmingCharacters(in: .whitespaces)
        #expect(done.job == whole + "\nScarico" && done.decisions.isEmpty && change.after == text)
        let read = try #require(done.texts.first { $0.place == place })
        #expect(change.isHeld(by: done) && change.leaves(read) && done.job.contains(read.text))
        let undone = done.undo(change)
        #expect(undone && done == cv)
    }

    @Test("a decision on a text with a typed mark goes once the person changes the mark, and an undo is refused then")
    func typedMarkChangedSince() throws {
        let cv = try lucasCV(work: "platz con")
        func changed(_ answered: CV) -> CV {
            var changed = answered, sections = answered.sections
            sections.experiences[0].description = "4. Platz"
            changed.setSections(sections)
            return changed
        }
        for answer in [TextAnswer.edit(proposal: proposal, words: "3. Platz"), .complete(words: "3. Platz")] {
            var answered = cv
            let made = try answered.answer(answer, to: cv.text("platz con")), change = try #require(made)
            var later = changed(answered)
            #expect(later.decisions.isEmpty)
            let undone = later.undo(change)
            #expect(!undone && later.job == "4. Platz")
        }
    }

    @Test("a profile takes a text whose end is meant as one that ends, also with a mark typed at its start")
    func endMeantWithAMark() throws {
        var cv = try lucasCV(summary: "lavoro con")
        try cv.answer(.leaveAsItIs, to: cv.text("lavoro con"))
        try cv.answer(.edit(proposal: "Lavoro con", words: "3. Platz con"), to: cv.text("lavoro con"))
        let texts = ProfileTexts(oneYear: "", years: "{years} anni.", yearWords: ["anni"], ageBefore: [], ageAfter: [],
                                 qualities: [:], and: "e")
        let answers = ProfileAnswers(years: 5, yearsSlot: "years", qualities: [], aboutThem: nil)
        #expect(cv.composedProfile(from: answers, texts: texts, isCutOff: isCutOff)?.leftOut == [])
    }

    @Test("a cut-off text left as it is seems cut off no more, also once its correction is used")
    func leftAsItIs() throws {
        var cv = try lucasCV()
        let text = "Scaricavo i camion con"
        try cv.answer(.leaveAsItIs, to: cv.text(text))
        #expect(!cv.texts.contains { $0.seemsCutOff })
        try cv.answer(.use(proposal: "Scaricavo camion con"), to: cv.text(text))
        #expect(!cv.texts.contains { $0.seemsCutOff })
        #expect(cv.decisions.map(\.isEndMeant) == [true] && cv.decisions.map(\.kind) == [.used])
    }

    @Test("a completed text is a new one of the person's: no decision on it, and undone it is cut off again")
    func completed() throws {
        let cv = try lucasCV()
        var done = cv
        let text = try cv.text("Scaricavo i camion con")
        let made = try done.answer(.complete(words: "Scaricavo i camion con il muletto"), to: text)
        let change = try #require(made)
        #expect(done.job == written + "\nScaricavo i camion con il muletto" && done.decisions.isEmpty)
        #expect(try done.text("Scaricavo i camion con il muletto").seemsCutOff == false)
        let undone = done.undo(change)
        #expect(undone && done == cv)
        let same = try done.answer(.complete(words: text.text), to: text)
        #expect(same == nil && done == cv)
    }

    @Test("a decision reopened later can be turned round: the text as written comes back, then the correction again")
    func reopened() throws {
        var cv = try lucasCV()
        try cv.answer(.edit(proposal: proposal, words: "Ordini."), to: cv.text(written))
        try cv.answer(.keep(proposal: proposal), to: cv.text("Ordini."))
        #expect(cv.job.hasPrefix(written) && cv.decisions.map(\.kind) == [.kept])
        #expect(try cv.draft?.origins[cv.jobPlace] == nil)
        try cv.answer(.use(proposal: proposal), to: cv.text(written))
        #expect(cv.decisions.map(\.written) == [written] && cv.decisions.map(\.kind) == [.used])
        let again = try cv.answer(.use(proposal: proposal), to: cv.text(proposal))
        #expect(again == nil)
    }

    @Test("a decision goes once the person changes its text, and stays when they change another line or move the job")
    func editedSince() throws {
        var cv = try lucasCV()
        try cv.answer(.keep(proposal: proposal), to: cv.text(written))
        func write(_ work: String) {
            var sections = cv.sections
            sections.experiences[0].description = work
            sections.experiences.insert(Experience(role: "Cuoco", company: ""), at: 0)
            cv.setSections(sections)
            sections = cv.sections
            sections.experiences.removeFirst()
            cv.setSections(sections)
        }
        write("Nuovo.\n" + written)
        #expect(cv.decisions.count == 1 && cv.texts.first { $0.text == written }?.line == 1)
        write("Nuovo.\n" + written + " e scarico")
        #expect(cv.decisions.isEmpty && cv.draft?.decisions.isEmpty != false)
    }

    @Test("an answer to a text the person changed meanwhile, or blank words, are refused and change nothing")
    func refused() throws {
        var cv = try lucasCV()
        let old = try cv.text(written)
        var sections = cv.sections
        sections.experiences[0].description = "Preparo ordini e bolle"
        cv.setSections(sections)
        let before = cv
        #expect(throws: TextAnswerError.textChanged) { try cv.answer(.use(proposal: proposal), to: old) }
        let now = try cv.text("Preparo ordini e bolle")
        #expect(throws: TextAnswerError.emptyText) { try cv.answer(.complete(words: " \n"), to: now) }
        #expect(throws: TextAnswerError.emptyText) { try cv.answer(.edit(proposal: proposal, words: "- "), to: now) }
        #expect(cv == before)
    }

    @Test("an answer that would leave a CV too large to save is refused")
    func noRoom() throws {
        let line = String(repeating: "a", count: 9_990), text = "preparo gli ordini"
        var cv = try lucasCV(work: text)
        var sections = cv.sections
        sections.certifications = (0..<26).map { _ in Certification(name: "", issuer: "", description: line) }
        cv.setSections(sections)
        #expect(cv.saveCheck() == .ok)
        let before = cv, long = "Preparo " + String(repeating: "b", count: 2_000)
        #expect(throws: TextAnswerError.noRoom) { try cv.answer(.use(proposal: long), to: cv.text(text)) }
        #expect(cv == before)
    }

    @Test("an answer longer than a text can be is refused as too large, and not as a text that changed")
    func tooLong() throws {
        var cv = try lucasCV()
        let before = cv, long = String(repeating: "b", count: CVLimits.maxTextCharacters + 1)
        for answer in [TextAnswer.edit(proposal: proposal, words: long), .complete(words: long)] {
            #expect(throws: TextAnswerError.noRoom) { try cv.answer(answer, to: cv.text(written)) }
        }
        #expect(cv == before)
    }

    @Test("two equal lines are two texts: each is decided on its own, and a line removed takes one decision")
    func equalLines() throws {
        var cv = try lucasCV(work: written + "\n" + written)
        let place = try cv.jobPlace
        try cv.answer(.keep(proposal: proposal), to: cv.text(written))
        let open = cv.texts.filter { $0.place == place && $0.decision == nil }
        #expect(open.count == 1)
        try cv.answer(.keep(proposal: proposal), to: try #require(open.first))
        #expect(cv.decisions.count == 2 && cv.saveCheck() == .ok)
        var sections = cv.sections
        sections.experiences[0].description = written
        cv.setSections(sections)
        #expect(cv.decisions.count == 1 && cv.saveCheck() == .ok)
    }

    /// Two lines that a correction of the second made equal, the first with nothing decided on it.
    private func twins(before: String = "", after: String = "") throws -> CV {
        var cv = try lucasCV(work: before + right + "\n" + wrong + after)
        try cv.answer(.use(proposal: right), to: cv.text(wrong))
        return cv
    }

    @Test("a correction that makes a line equal to one above stays on its own line, also turned round and undone")
    func correctedIntoAnEqualLine() throws {
        let cv = try twins()
        func decided(_ cv: CV) -> [Int] { cv.texts.filter { $0.decision != nil }.map(\.line) }
        #expect(cv.job == right + "\n" + right && decided(cv) == [1])
        var kept = cv
        let made = try kept.answer(.keep(proposal: right), to: try #require(cv.texts.first { $0.decision != nil }))
        #expect(kept.job == right + "\n" + wrong && decided(kept) == [1])
        let undone = kept.undo(try #require(made))
        #expect(undone && kept == cv)
        #expect(cv.saveCheck() == .ok)
    }

    @Test("an edit beside equal lines moves the decision with its line, and one that could be of either line drops it",
          arguments: [
              ("Nuovo.\n{r}\n{r}\nFine.", 2), ("{r}\n{r}\nNuovo.\nFine.", 1), ("{r}\nNuovo.\n{r}\nFine.", 2),
              ("- {r}\n- {r}\nFine.", 1), ("{r}\n{r}\nAltro.", 1), ("{r}\nFine.\n{r}", 2),
              ("{r}\nFine.", nil), ("{r}\n{r}\n{r}\nFine.", nil), ("Fine.", nil),
          ] as [(String, Int?)])
    func editBesideEqualLines(work: String, line: Int?) throws {
        var cv = try twins(after: "\nFine.")
        var sections = cv.sections
        sections.experiences[0].description = work.replacingOccurrences(of: "{r}", with: right)
        cv.setSections(sections)
        #expect(cv.texts.filter { $0.decision != nil }.map(\.line) == [line].compactMap { $0 })
        #expect(cv.decisions.count == (line == nil ? 0 : 1) && cv.saveCheck() == .ok)
    }

    @Test("a sentence completed into the text of another line is taken back on its own line, and not once a line went")
    func completedIntoAnEqualLine() throws {
        let cv = try lucasCV(work: "Scarico con cura\nScarico con")
        var done = cv
        let made = try done.answer(.complete(words: "Scarico con cura"), to: cv.text("Scarico con"))
        let change = try #require(made)
        var shorter = done
        let undone = done.undo(change)
        #expect(undone && done == cv)
        var sections = shorter.sections
        sections.experiences[0].description = "Scarico con cura"
        shorter.setSections(sections)
        let before = shorter, undoneLater = shorter.undo(change)
        #expect(!undoneLater && shorter == before, "the line left can be the other one")
    }

    @Test("a corrected line keeps its decision when a ticked line with the same words is taken out")
    func equalToATickedLineTakenOut() throws {
        var cv = try lucasCV(summary: "")
        try cv.keep(ticked("p1", "Cuoca.", at: .summary))
        try cv.confirm(line: try #require(LineID("p1")))
        var details = cv.personal
        details.summary += "\ncuoca"
        cv.setPersonalDetails(details)
        try cv.answer(.use(proposal: "Cuoca."), to: cv.text("cuoca"))
        #expect(cv.texts.filter { $0.decision != nil }.map(\.line) == [1])
        try cv.unconfirm(line: try #require(LineID("p1")))
        #expect(cv.personal.summary == "Cuoca." && cv.decisions.map(\.written) == ["cuoca"])
        #expect(cv.saveCheck() == .ok)
    }

    @Test("an undo is refused once the text or its decision changed, and leaves the CV as it is")
    func undoTooLate() throws {
        var cv = try lucasCV()
        let first = try cv.answer(.keep(proposal: proposal), to: cv.text(written)), kept = try #require(first)
        let second = try cv.answer(.use(proposal: proposal), to: cv.text(written)), used = try #require(second)
        let before = cv
        let undoneKept = cv.undo(kept)
        #expect(!kept.isHeld(by: cv) && !undoneKept && cv == before)
        #expect(used.isHeld(by: cv))
        let undoneUsed = cv.undo(used)
        #expect(undoneUsed && kept.isHeld(by: cv))
    }

    @Test("an undo puts back the text that was answered, not the ticked line above it with the same words")
    func undoBesideATickedLine() throws {
        var cv = try lucasCV(summary: "")
        try cv.keep(ticked("p1", "Cuoca.", at: .summary))
        try cv.confirm(line: try #require(LineID("p1")))
        var details = cv.personal
        details.summary += "\ncuoca"
        cv.setPersonalDetails(details)
        let before = cv
        let made = try cv.answer(.use(proposal: "Cuoca."), to: cv.text("cuoca")), change = try #require(made)
        #expect(cv.personal.summary == "Cuoca.\nCuoca.")
        let undone = cv.undo(change)
        #expect(undone && cv == before)
    }

    @Test("an undo brings back the mark of the value only when nothing else changed there")
    func undoneMark() throws {
        var cv = try lucasCV()
        let made = try cv.answer(.use(proposal: proposal), to: cv.text(written)), first = try #require(made)
        try cv.answer(.complete(words: "Scaricavo i camion."), to: cv.text("Scaricavo i camion con"))
        #expect(try cv.draft?.origins[cv.jobPlace] == .corrected)
        let undone = cv.undo(first)
        #expect(undone)
        #expect(try cv.draft?.origins[cv.jobPlace] == nil)
        #expect(cv.job == written + "\nScaricavo i camion.")
    }

    // MARK: Beside the rest of the draft

    @Test("the editor's copy says what was decided, and the stored CV takes it with its texts")
    func editorsCopy() throws {
        let stored = try lucasCV()
        var copy = stored
        try copy.answer(.use(proposal: proposal), to: copy.text(written))
        #expect(stored.holding(contentOf: copy) == copy)
        #expect(copy.holding(contentOf: stored).decisions.isEmpty)
    }

    @Test("a composed profile takes the decisions on its texts with it, and its undo brings them back")
    func composedProfile() throws {
        var cv = try lucasCV(summary: "sono preciso\nlavoro con")
        try cv.answer(.keep(proposal: proposal), to: cv.text(written))
        try cv.answer(.use(proposal: "Sono preciso."), to: cv.text("sono preciso"))
        let answers = ProfileAnswers(years: 5, yearsSlot: "years", qualities: [], aboutThem: nil)
        let texts = ProfileTexts(oneYear: "", years: "{years} anni.", yearWords: ["anni"], ageBefore: [], ageAfter: [],
                                 qualities: [:], and: "e")
        #expect(cv.composedProfile(from: answers, texts: texts, isCutOff: isCutOff)?.leftOut == ["lavoro con"])
        try cv.answer(.leaveAsItIs, to: cv.text("lavoro con"))
        let profile = try #require(cv.composedProfile(from: answers, texts: texts, isCutOff: isCutOff))
        #expect(profile.leftOut.isEmpty && profile.text == "5 anni. Sono preciso. lavoro con.")
        let before = cv
        let used = cv.use(profile), change = try #require(used)
        #expect(cv.decisions.map(\.text) == [written] && cv.saveCheck() == .ok)
        #expect(cv.texts.map(\.place).contains(.personal(.summary)) == false)
        let undone = cv.undo(change)
        #expect(undone && cv == before)
    }
}
