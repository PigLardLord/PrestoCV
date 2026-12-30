import Testing
import TradeCVs
import TradeCoach

/// The year the tests' clock says it is.
let thisYear = 2026

/// A plain answer to each kind of question: a short text, 5 years, the year 2015, No, the first option.
func plainReply(_ question: Question) -> Answer {
    switch question.kind {
    case .open: .text("Testo")
    case .number: .text("5")
    case .year: .text("2015")
    case .yesNo: .no
    case .pick(let options, _): options.first.map(Answer.choice) ?? .ownWords("Testo")
    case .multiPick(let options, _, _): .picks(options.prefix(1).map { .option($0, label: "Etichetta") })
    }
}

extension CoachSession {
    /// A new session of the script.
    init(_ form: TradeCV?) {
        self.init(script: form.map { Script(form: $0, languages: CoachFixtures.languages) }
            ?? .withoutForm(searchedFor: "", languages: CoachFixtures.languages))
    }

    /// The question asked now, or nil when none is asked.
    var asked: Question? {
        if case .asking(let question, _, _) = state { question } else { nil }
    }

    /// The position and total of the question asked now.
    var progress: (position: Int, total: Int)? {
        if case .asking(_, let position, let total) = state { (position, total) } else { nil }
    }

    /// The result, once no question is left.
    var result: CoachResult? {
        if case .finished(let result) = state { result } else { nil }
    }

    mutating func answer(_ answer: Answer) throws {
        try handle(.answer(answer), thisYear: thisYear)
    }

    mutating func skip() throws {
        try handle(.skip, thisYear: thisYear)
    }

    /// Answers the question asked now with `reply` (nil skips it) until the asked question is `stop`, or none is left;
    /// the ids of the questions asked, in order.
    @discardableResult
    mutating func walk(until stop: QuestionID? = nil, _ reply: (Question) -> Answer? = plainReply) throws -> [QuestionID] {
        var asked: [QuestionID] = []
        for _ in 0..<200 {
            guard let question = self.asked, question.id != stop else { return asked }
            asked.append(question.id)
            if let answer = reply(question) { try self.answer(answer) } else { try skip() }
        }
        Issue.record("the walk did not end in 200 questions")
        return asked
    }

    /// Answers the questions up to `id` with `reply`, then answers `id` with `answer`.
    mutating func reach(_ id: QuestionID, answering answer: Answer, _ reply: (Question) -> Answer? = plainReply) throws {
        try walk(until: id, reply)
        try #require(asked?.id == id, "the walk reaches \(id)")
        try self.answer(answer)
    }
}
