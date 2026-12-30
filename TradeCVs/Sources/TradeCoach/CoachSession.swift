// MARK: - The interview as a value

/// One interview of the coach, as a value (coach analysis 5.2): the script, the answers kept by question, the skipped
/// questions and the question being changed. The path is worked out from the answers each time it is read, so an answer
/// that leaves the path is hidden, not lost, and comes back when the path returns (2.5); hidden answers are dropped
/// only when the coach finishes. Closing and resuming are not events: the value is saved and loaded as it is.
public struct CoachSession: Sendable, Equatable {
    /// What the person does.
    public enum Event: Sendable, Equatable {
        /// Answers the question asked, or the one being changed. An empty answer counts as skipped.
        case answer(Answer)
        /// "Salta": the question asked, or the one being changed, is left empty.
        case skip
        /// Opens again a question of the path that was answered or skipped.
        case edit(QuestionID)
        /// "Annulla": leaves the question being changed as it was.
        case cancelEdit
        /// Ends the interview once no question is left: drops the hidden answers and refuses every later event.
        case finish
    }

    /// Where the interview is.
    public enum State: Sendable, Equatable {
        /// The first question of the path not answered yet, its place on the path from 1, and the path's length now.
        case asking(Question, position: Int, total: Int)
        case editing(Question)
        /// No question of the path is left, and this is what the answers give.
        case finished(CoachResult)
    }

    public let script: Script
    private var book = AnswerBook()
    private var editing: QuestionID?
    private var ended = false

    public init(script: Script) {
        self.script = script
    }

    // MARK: Reading

    /// The questions asked with the answers given so far, in order.
    public var path: [Question] { script.path(book) }

    public var state: State {
        let path = self.path
        if let editing, let question = path.first(where: { $0.id == editing }) {
            return .editing(question)
        }
        if let index = path.firstIndex(where: { !book.settles($0.id) }) {
            return .asking(path[index], position: index + 1, total: path.count)
        }
        return .finished(CoachResult(script: script, book: book, path: path))
    }

    /// The questions of the path answered or skipped, in order: the turns of the chat.
    public var history: [Turn] {
        path.compactMap { question in
            guard book.settles(question.id) else { return nil }
            return Turn(question: question, outcome: book.answers[question.id].map(Turn.Outcome.answered) ?? .skipped)
        }
    }

    /// The texts of the person's own that belong to a language, by question of the path and in the order given, so that
    /// a CV in another language needs them written again (#968): what they said of their work and studies, a role in
    /// their own words, a quality or a language they added. A tap, a number, a contact and the name of a person, of a
    /// company, of a school or of a town are the same in every language.
    public var wordsOfALanguage: [QuestionID: [String]] {
        var found: [QuestionID: [String]] = [:]
        for turn in history {
            guard case .answered(let answer) = turn.outcome else { continue }
            let words: [String] = switch answer {
            case .text(let words): turn.question.kind == .open && !turn.question.id.asksForAName ? [words] : []
            case .ownWords(let words): [words]
            case .picks(let picks): picks.compactMap { if case .ownWords(let words) = $0 { words } else { nil } }
            case .yes, .no, .choice: []
            }
            if !words.isEmpty { found[turn.question.id] = words }
        }
        return found
    }

    /// The answer kept for a question, on the path or hidden.
    public func answer(for id: QuestionID) -> Answer? {
        book.answers[id]
    }

    /// What the question's field starts from: the answer kept for it, or, for the role with no trade, what the search
    /// had typed (coach analysis 2.8).
    public func prefill(for id: QuestionID) -> Answer? {
        if let answer = book.answers[id] { return answer }
        guard id == .roleForm, script.trade == nil, !script.searchedFor.isEmpty else { return nil }
        return .text(script.searchedFor)
    }

    // MARK: Keeping and resuming

    /// The answers kept, by question: with `skipped`, all that a session closed halfway keeps (#874).
    public var answers: [QuestionID: Answer] { book.answers }

    /// The questions the person skipped.
    public var skipped: Set<QuestionID> { book.skipped }

    /// A session resumed from the answers and skips a session kept, over `script`, which may differ from the one they
    /// were given in: an app update can change a trade's form, or stop bundling it (#874). Each question of the path
    /// takes its saved answer, else its skip, in the order of the path, so that a condition sees the answers before it,
    /// and an answer goes through the checks it went through when given (`handle(_:thisYear:)`). An answer its question
    /// no longer takes, and one to a question the script does not ask, are dropped as if never given: a question on the
    /// path is then asked again. Only the answers on the path are taken: one that a changed answer hid (the end year
    /// once "Ci lavori ancora?" turned to yes), which a live session keeps until it finishes, is dropped, and its
    /// question is asked again if the path brings it back. The session is not editing, and its result shows once every
    /// question is settled.
    public init(script: Script, answers: [QuestionID: Answer], skipped: Set<QuestionID>, thisYear: Int) {
        self.script = script
        var tried: Set<QuestionID> = []
        // Each pass settles at most one question of the path, which may change the path; each question is tried once
        while let question = script.path(book).first(where: { !tried.contains($0.id) && !book.settles($0.id) }) {
            tried.insert(question.id)
            if let saved = answers[question.id] {
                do throws(AnswerProblem) {
                    let kept = try saved.checked(for: question.kind, thisYear: thisYear)
                    if let kept, book.problem(of: kept, for: question.id) != nil { continue }
                    try book.keepWithinLimits(kept, for: question.id)
                } catch {
                    continue
                }
            } else if skipped.contains(question.id) {
                book.keep(nil, for: question.id)
            }
        }
    }

    /// The session over another script, when the person changes the trade they picked or the language of the CV (#968).
    /// Over another trade the answers on what the job is called go, whatever they are, since they were picked or
    /// written for the trade before; over the same one they stay, and a name picked is the one the new script has for
    /// it: the trade's only name where that language has no form for a man and one for a woman ("Nurse" for
    /// "Infermiera"). Every other answer the new script asks for stays, such as a qualification both trades ask, and
    /// one it does not ask is dropped (`init(script:answers:skipped:thisYear:)`).
    public func changed(to script: Script, thisYear: Int) -> CoachSession {
        let ofTheTrade: Set<QuestionID> = script.isOfTheSameTrade(as: self.script) ? [] : [.roleForm, .roleWithout]
        var kept = answers.filter { !ofTheTrade.contains($0.key) }
        for id in [QuestionID.roleForm, .roleWithout] {
            if case .choice(.roleName) = kept[id], let names = script.names(for: id),
               Script.offered(names).gendered == nil {
                kept[id] = .choice(.roleName(.shown))
            }
        }
        return CoachSession(
            script: script, answers: kept,
            skipped: skipped.subtracting(ofTheTrade), thisYear: thisYear)
    }

    // MARK: Events

    /// Applies an event. `thisYear` is the year it is, read by the caller from the app's clock: a year answer may not
    /// come after it, and the core reads no clock (R2).
    public mutating func handle(_ event: Event, thisYear: Int) throws(SessionRefusal) {
        guard !ended else { throw .ended }
        switch event {
        case .answer(let answer):
            let question = try answering()
            let kept: Answer?
            do throws(AnswerProblem) {
                kept = try answer.checked(for: question.kind, thisYear: thisYear)
            } catch {
                throw .invalid(error)
            }
            if let kept, let problem = book.problem(of: kept, for: question.id) { throw .invalid(problem) }
            do throws(AnswerProblem) {
                try book.keepWithinLimits(kept, for: question.id)
            } catch {
                throw .invalid(error)
            }
            editing = nil
        case .skip:
            book.keep(nil, for: try answering().id)
            editing = nil
        case .edit(let id):
            guard path.contains(where: { $0.id == id }) else { throw .notOnPath(id) }
            guard book.answers[id] != nil || book.skipped.contains(id) else { throw .notAnswered(id) }
            editing = id
        case .cancelEdit:
            guard editing != nil else { throw .notEditing }
            editing = nil
        case .finish:
            guard editing == nil else { throw .stillEditing }
            let path = self.path
            guard path.allSatisfy({ book.settles($0.id) }) else { throw .questionsLeft }
            book.keepOnly(Set(path.map(\.id)))
            ended = true
        }
    }

    /// The question an answer or a skip goes to: the one being changed, or the one asked.
    private func answering() throws(SessionRefusal) -> Question {
        switch state {
        case .editing(let question), .asking(let question, _, _): question
        case .finished: throw .nothingAsked
        }
    }
}

/// An event the session does not take.
public enum SessionRefusal: Error, Equatable, Sendable {
    /// The answer was refused, for this reason.
    case invalid(AnswerProblem)
    /// No question is asked: every question of the path is answered.
    case nothingAsked
    /// The question is not on the path, so it cannot be changed.
    case notOnPath(QuestionID)
    /// The question was neither answered nor skipped yet.
    case notAnswered(QuestionID)
    /// "Annulla" with no question being changed.
    case notEditing
    /// The interview cannot finish while a question is being changed.
    case stillEditing
    /// The interview cannot finish while a question of the path is open.
    case questionsLeft
    /// The interview has finished.
    case ended
}

/// A question of the chat with what the person did with it.
public struct Turn: Sendable, Equatable {
    public enum Outcome: Sendable, Equatable {
        case answered(Answer)
        case skipped
    }

    public let question: Question
    public let outcome: Outcome
}

// MARK: - The answers kept

/// The answers kept by question and the skipped questions; a question is in one of the two at most.
struct AnswerBook: Sendable, Equatable {
    private(set) var answers: [QuestionID: Answer] = [:]
    private(set) var skipped: Set<QuestionID> = []

    /// Keeps an answer, or marks the question skipped when there is none.
    mutating func keep(_ answer: Answer?, for id: QuestionID) {
        answers[id] = answer
        if answer == nil { skipped.insert(id) } else { skipped.remove(id) }
    }

    /// Keeps an answer in place of the one kept for its question, unless the words of all the answers, those off the
    /// path included, would then be over `AnswerLimits.maxAllWordsBytes`.
    mutating func keepWithinLimits(_ answer: Answer?, for id: QuestionID) throws(AnswerProblem) {
        let others = answers.reduce(0) { $0 + ($1.key == id ? 0 : $1.value.wordBytes) }
        guard others + (answer?.wordBytes ?? 0) <= AnswerLimits.maxAllWordsBytes else { throw .answersTooLong }
        keep(answer, for: id)
    }

    /// Drops what belongs to no question of `ids`.
    mutating func keepOnly(_ ids: Set<QuestionID>) {
        answers = answers.filter { ids.contains($0.key) }
        skipped = skipped.filter { ids.contains($0) }
    }

    /// Whether the question needs no answer now: it was skipped, or its answer still agrees with the others. An end
    /// year left before a start year that was changed after it is asked again.
    func settles(_ id: QuestionID) -> Bool {
        if skipped.contains(id) { return true }
        guard let answer = answers[id] else { return false }
        return problem(of: answer, for: id) == nil
    }

    /// The problem of an answer with the other answers: an end year before its start year.
    func problem(of answer: Answer, for id: QuestionID) -> AnswerProblem? {
        let start: QuestionID
        switch id {
        case .endYear: start = .startYear
        case .earlierJob(let block, .to): start = .earlierJob(block, .from)
        default: return nil
        }
        guard let end = answer.number, let from = answers[start]?.number, end < from else { return nil }
        return .endBeforeStart
    }

    /// Whether the answers meet a condition, reading only the questions already on the path.
    func meets(_ condition: Condition, onPath ids: Set<QuestionID>) -> Bool {
        switch condition {
        case .always:
            return true
        case .yes(let id):
            return ids.contains(id) && answers[id] == .yes
        case .no(let id):
            return ids.contains(id) && (answers[id] == .no || skipped.contains(id))
        case .ownWords(let id):
            guard ids.contains(id), case .ownWords = answers[id] else { return false }
            return true
        case .notHeld(let needed):
            return needed.contains { meets(.no(.flag($0)), onPath: ids) }
        case .pickedNotHeld(let needed):
            guard ids.contains(.roleForm), case .choice(.roleName) = answers[.roleForm] else { return false }
            return meets(.notHeld(needed), onPath: ids)
        case .languagePicked(let language):
            return ids.contains(.languages) && languages.contains(language)
        }
    }

    /// The languages the person picked or wrote, in order.
    var languages: [LanguageName] {
        guard case .picks(let picks) = answers[.languages] else { return [] }
        return picks.compactMap(\.language)
    }
}

extension Pick {
    /// The language this item names, when it is an option of a language or words of the person's own.
    var language: LanguageName? {
        switch self {
        case .option(.language(let code), _): .code(code)
        case .option: nil
        case .ownWords(let words): .written(words)
        }
    }
}
