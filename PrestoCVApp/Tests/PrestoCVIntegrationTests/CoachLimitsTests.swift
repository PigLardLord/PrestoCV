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

/// The session `person` finishes over `form`: an answer the coach refuses (a year before its start, the answers over
/// their total) is skipped.
private func finished(over form: TradeForm?, by person: inout RandomPerson) throws -> CoachResult {
    let thisYear = 2026
    var session = CoachSession(script: form.map { Script(form: $0.cv) } ?? Script.withoutForm(searchedFor: ""))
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
            return result
        case .editing:
            throw CancellationError()
        }
    }
    Issue.record("the session did not end in 1,000 questions")
    throw CancellationError()
}

@Suite("A finished session always makes a CV the save rule takes (#874)")
struct CoachLimitsTests {
    static let sessionsPerForm = 40

    @Test("The coach's limits of an answer are the CV's, counted as the CV counts them")
    func limitsAreTheCVs() {
        #expect(AnswerLimits.maxCharacters == CVLimits.maxTextCharacters, "characters of one text")
        #expect(AnswerLimits.maxBytes == CVLimits.maxTextBytes, "UTF-8 bytes of one text")
        #expect(AnswerLimits.maxAllWordsBytes * 4 == CVLimits.maxTotalTextBytes, "a quarter of the CV's texts")
        // Every language picked is an entry or a text beside the CV, as are an address and the years a period cannot
        // hold: they stay within the entries of one section
        #expect(AnswerLimits.maxPicks + 2 + 2 * (Script.maxEarlierJobs + 1) <= CVLimits.maxEntriesPerSection)
    }

    @Test("Random answers within the limits make a CV the save rule takes, or one with nothing to save yet",
          arguments: try CoachedPerson.everyone())
    func randomAnswersMakeASavableCV(person: CoachedPerson) throws {
        for index in 0..<Self.sessionsPerForm {
            var answering = RandomPerson(seed: UInt64(index))
            let result = try finished(over: person.form, by: &answering)
            let cv = try CoachResultMapper().cv(from: result, form: person.form, seed: person.seed)
            let verdict = cv.saveCheck()
            #expect(verdict == .ok || verdict == .notEnoughContent,
                    "\(person.name), seed \(index), long: \(answering.writesLong): \(verdict)")
        }
    }

    @Test("The longest answers the total leaves, every pick list full and every language with no level make a CV")
    func everythingAtItsLimit() throws {
        let long = String(repeating: "😀", count: AnswerLimits.maxBytes / 4)
        for form in [try CoachForms.bricklayer(), nil] {
            var session = CoachSession(script: form.map { Script(form: $0.cv) } ?? Script.withoutForm(searchedFor: ""))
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
            #expect(cv.saveCheck() == .ok)
        }
    }
}
