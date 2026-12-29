import Foundation
import PrestoCVCoreTestSupport
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// A person who answers the coach at random within its limits (`AnswerLimits`): short words or words up to the limits,
/// in letters, accents, emoji and ideograms, any number of earlier jobs and picks, and some questions skipped.
private struct RandomPerson {
    var random: SeededRandom
    /// Whether this person writes long: words up to the limit of one answer, or a few characters.
    let writesLong: Bool
    /// The pieces words are made of: one to four UTF-8 bytes each.
    static let pieces: [String] = ["a", "Z", "è", "ß", "😀", "漢", " ", "-", "'", "\n"]

    init(seed: UInt64) {
        random = SeededRandom(seed)
        writesLong = random.chance(50)
    }

    /// Words within the limits of one answer, never blank, starting with `start`.
    mutating func words(startingWith start: String = "W") -> String {
        let length = writesLong ? Int.random(in: 1...AnswerLimits.maxCharacters, using: &random)
            : Int.random(in: 1...30, using: &random)
        var text = start, characters = start.count, bytes = start.utf8.count
        while characters < length {
            let piece = random.pick(Self.pieces)
            guard bytes + piece.utf8.count <= AnswerLimits.maxBytes else { break }
            text += piece
            characters += 1
            bytes += piece.utf8.count
        }
        return text
    }

    mutating func reply(to question: Question, thisYear: Int) -> Answer? {
        if random.chance(15) { return nil }
        switch question.kind {
        case .open: return .text(words())
        case .number(let range): return .text(String(Int.random(in: range, using: &random)))
        case .year: return .text(String(Int.random(in: 1900...thisYear, using: &random)))
        case .yesNo:
            // Earlier jobs often go on, so that some people fill every block
            let likely = if case .anotherJob = question.id { 80 } else { 50 }
            return random.chance(likely) ? .yes : .no
        case .pick(let options, let allowsOwn):
            if allowsOwn, options.isEmpty || random.chance(30) { return .ownWords(words()) }
            return options.isEmpty ? nil : .choice(random.pick(options))
        case .multiPick(let options, let max, let allowsOwn):
            let most = min(max ?? AnswerLimits.maxPicks, AnswerLimits.maxPicks)
            let count = random.chance(10) ? most : Int.random(in: 1...min(most, 4), using: &random)
            return .picks((0..<count).map { index in
                if index < options.count, !allowsOwn || random.chance(50) {
                    return .option(options[index], label: words(startingWith: "\(index) "))
                }
                return .ownWords(words(startingWith: "\(index) "))
            })
        }
    }
}

/// The session `person` finishes over `script`: an answer the coach refuses (a year before its start, the answers over
/// their total) is skipped.
private func finished(over script: Script, by person: inout RandomPerson) throws -> (CoachResult, CoachSession) {
    let thisYear = 2026
    var session = CoachSession(script: script)
    for _ in 0..<1_000 {
        switch session.state {
        case .asking(let question, _, _):
            guard let answer = person.reply(to: question, thisYear: thisYear) else {
                try session.handle(.skip, thisYear: thisYear)
                continue
            }
            do throws(SessionRefusal) {
                try session.handle(.answer(answer), thisYear: thisYear)
            } catch {
                #expect(error != .invalid(.tooLong), "an answer within the limits is refused as too long")
                try session.handle(.skip, thisYear: thisYear)
            }
        case .finished(let result):
            return (result, session)
        case .editing:
            throw CancellationError()
        }
    }
    Issue.record("the session did not end in 1,000 questions")
    throw CancellationError()
}

/// The words of every answer on the session's path, as the coach kept them: the texts and own words, the words of each
/// pick, and the numbers and years as digits.
private func words(of session: CoachSession) -> [String] {
    session.path.compactMap { session.answers[$0.id] }.flatMap { answer -> [String] in
        switch answer {
        case .text(let words), .ownWords(let words): [words]
        case .picks(let picks): picks.map(\.text)
        case .yes, .no, .choice: []
        }
    }
}

/// Every text the CV keeps of the person, each as one line of the CV reads it (`TextRules.singleLine`): the texts of
/// its content and the years of its periods, the answers in its open proposals, and the texts beside it.
private func held(in cv: CV) -> Set<String> {
    let personal = cv.personal, sections = cv.sections
    func years(_ period: Period?) -> [String] {
        guard let period else { return [] }
        let end: [String] = if case .date(let date) = period.end { [String(date.year)] } else { [] }
        return [String(period.start.year)] + end
    }
    var texts = [personal.fullName, personal.professionalTitle, personal.location, personal.summary]
        + [personal.email?.value, personal.phone?.value].compactMap { $0 }
    texts += sections.experiences.flatMap { [$0.role, $0.company, $0.location, $0.description] + years($0.period) }
    texts += sections.education.flatMap { [$0.degree, $0.school, $0.description] + years($0.period) }
    texts += sections.languages.map(\.language) + sections.skills.map(\.name)
    let open = (cv.draft?.proposals ?? []).filter { $0.state == .open }
    texts += open.flatMap(\.pieces).compactMap { piece -> String? in
        if case .answer(_, let value) = piece { value } else { nil }
    }
    texts += (cv.draft?.notPlaced ?? []).map(\.text)
    return Set(texts.map(TextRules.singleLine))
}

/// Records each word of `session` that `cv` does not keep, by the first characters of the word.
private func expectEveryWordKept(of session: CoachSession, in cv: CV, _ who: String) {
    let kept = held(in: cv)
    // A job's description holds several answers, each on lines of its own
    let descriptions = cv.sections.experiences.map { " " + TextRules.singleLine($0.description) + " " }
    for word in words(of: session).map(TextRules.singleLine) where !kept.contains(word) {
        if descriptions.contains(where: { $0.contains(" " + word + " ") }) { continue }
        Issue.record("\(who): the answer '\(word.prefix(40))' is nowhere in the CV, its proposals or beside it")
    }
}

/// How many texts a question can take: one for words, a number or a year, one for each item of a multiple pick.
private func texts(takenBy kind: QuestionKind) -> Int {
    switch kind {
    case .open, .number, .year: 1
    case .pick(_, let allowsOwn): allowsOwn ? 1 : 0
    case .multiPick(_, let max, _): min(max ?? AnswerLimits.maxPicks, AnswerLimits.maxPicks)
    case .yesNo: 0
    }
}

/// The longest path of `script`: every gate opens its questions, the end year of the latest job is asked, and each
/// multiple pick takes as many items as it can.
private func longestPath(of script: Script) throws -> [Question] {
    var session = CoachSession(script: script)
    for _ in 0..<1_000 {
        guard case .asking(let question, _, _) = session.state else { return session.path }
        let answer: Answer? = switch question.kind {
        case .yesNo: question.id == .stillThere ? .no : .yes
        case .multiPick(_, let max, _):
            .picks((0..<min(max ?? AnswerLimits.maxPicks, AnswerLimits.maxPicks)).map { .ownWords("L\($0)") })
        default: nil
        }
        try session.handle(answer.map(CoachSession.Event.answer) ?? .skip, thisYear: 2026)
    }
    Issue.record("the session did not end in 1,000 questions")
    return session.path
}

@Suite("A finished session always makes a CV the save rule takes (#874)")
struct CoachLimitsTests {
    static let sessionsPerForm = 40

    @Test("The coach's limits of an answer are the CV's, counted as the CV counts them")
    func limitsAreTheCVs() {
        #expect(AnswerLimits.maxCharacters == CVLimits.maxTextCharacters, "characters of one text")
        #expect(AnswerLimits.maxBytes == CVLimits.maxTextBytes, "UTF-8 bytes of one text")
        #expect(AnswerLimits.maxAllWordsBytes * 4 == CVLimits.maxTotalTextBytes, "a quarter of the CV's texts")
    }

    @Test("Every text the longest session can take may be kept beside the CV, within the entries of one section",
          arguments: try CoachedPerson.everyone())
    func textsBesideWithinASection(person: CoachedPerson) throws {
        let path = try longestPath(of: person.script)
        let ids = path.map(\.id)
        #expect(ids.contains(.earlierJob(Script.maxEarlierJobs, .role)) && ids.contains(.endYear), "the longest path")
        let most = path.reduce(0) { $0 + texts(takenBy: $1.kind) }
        #expect(most <= CVLimits.maxEntriesPerSection, "\(person.name): \(most) texts")
    }

    @Test("Random answers within the limits are all kept, in a CV the save rule takes or one with nothing to save yet",
          arguments: try CoachedPerson.everyone())
    func randomAnswersMakeASavableCV(person: CoachedPerson) throws {
        for index in 0..<Self.sessionsPerForm {
            var answering = RandomPerson(seed: UInt64(index))
            let (result, session) = try finished(over: person.script, by: &answering)
            let cv = try CoachResultMapper().cv(from: result, form: person.form, seed: person.seed)
            let verdict = cv.saveCheck()
            #expect(verdict == .ok || verdict == .notEnoughContent,
                    "\(person.name), seed \(index), long: \(answering.writesLong): \(verdict)")
            expectEveryWordKept(of: session, in: cv, "\(person.name), seed \(index)")
        }
    }

    @Test("The longest answers the total leaves, every pick list full and every language with no level make a CV")
    func everythingAtItsLimit() throws {
        let long = String(repeating: "😀", count: AnswerLimits.maxBytes / 4)
        for person in [try CoachedPerson.bricklayer(), CoachedPerson.noTrade(), try CoachedPerson.stonemason()] {
            let form = person.form
            var session = CoachSession(script: person.script)
            var turns = 0, given = 0
            // As many answers as long as one text as the total takes, leaving room for the picks and the years
            func words() -> String {
                guard given + AnswerLimits.maxBytes + 2_000 <= AnswerLimits.maxAllWordsBytes else { return "a" }
                given += AnswerLimits.maxBytes
                return long
            }
            while case .asking(let question, _, _) = session.state, turns < 1_000 {
                turns += 1
                let answer: Answer? = switch question.kind {
                case .open: .text(words())
                case .pick(_, true): .ownWords(words())
                case .multiPick(_, let max, _):
                    .picks((0..<min(max ?? AnswerLimits.maxPicks, AnswerLimits.maxPicks)).map { .ownWords("L\($0)") })
                case .yesNo: .yes
                case .year: if case .earlierJob(_, .to) = question.id { .text("2020") } else { nil }
                default: nil
                }
                do {
                    try session.handle(answer.map(CoachSession.Event.answer) ?? .skip, thisYear: 2026)
                } catch {
                    try session.handle(.skip, thisYear: 2026)
                }
            }
            guard case .finished(let result) = session.state else {
                Issue.record("the session did not finish")
                return
            }
            #expect(result.facts.earlierJobs.count == Script.maxEarlierJobs)
            #expect(result.facts.languages.count == AnswerLimits.maxPicks)
            let seed = CVID(UUID(uuidString: "C0AC4000-0000-4000-8000-000000000999") ?? UUID())
            let cv = try CoachResultMapper().cv(from: result, form: form, seed: seed)
            #expect(cv.saveCheck() == .ok, "\(person.name)")
            expectEveryWordKept(of: session, in: cv, person.name)
        }
    }
}
