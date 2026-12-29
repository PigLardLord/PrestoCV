import PrestoCVWorkflowPorts
internal import TradeCVs
internal import TradeCoach

// MARK: - What the chat shows of a question

/// Words of the chat: a key of the app's catalog, which the view turns into text (R13), or words shown as they are.
public enum CoachText: Hashable, Sendable {
    case key(String)
    case words(String)
}

/// One question as the chat shows it.
public struct CoachQuestion: Hashable, Sendable, Identifiable {
    /// One identity per question of the interview.
    public let id: String
    /// The catalog's key of the question's words.
    public let key: String
    /// What the question's words name, such as the language whose level it asks; nil when they name nothing.
    public let subject: CoachText?
    public let input: CoachInput
}

/// How the chat takes the answer.
public enum CoachInput: Hashable, Sendable {
    /// Words or digits typed in the bar.
    case field(CoachField)
    /// Yes or no, on a tap.
    case yesNo
    /// One of the options, on a tap.
    case pick([CoachOption])
    /// Some of the options and the person's own words, sent together.
    case picks
}

/// What the bar's field takes, for its keyboard and what the system offers to fill in.
public enum CoachField: Hashable, Sendable {
    case words, name, jobTitle, company, city, phone, email, digits
}

/// An option of a pick, by its place among the question's.
public struct CoachOption: Hashable, Sendable, Identifiable {
    public let id: Int
    public let text: CoachText
}

/// A question the person answered or skipped.
public struct CoachTurn: Hashable, Sendable, Identifiable {
    public let question: CoachQuestion
    public let reply: CoachReply

    public var id: String { question.id }
}

public enum CoachReply: Hashable, Sendable {
    case skipped
    case yes
    case no
    /// What the person wrote or picked, one text for each item.
    case texts([CoachText])
}

/// Why an answer was not taken; the view says it in words under the answer, which stays as the person wrote it.
public enum CoachProblem: Hashable, Sendable {
    case notANumber
    case numberOutOfRange(from: Int, to: Int)
    case notAYear
    case yearOutOfRange(from: Int, to: Int)
    case endBeforeStart
    /// The answer, or all of them together, is longer than a CV holds.
    case tooLong
    case tooManyPicks(max: Int)
    case repeatedPick
    /// Any other answer the question does not take.
    case notTaken
}

// MARK: - From the core

extension CoachQuestion {
    init(_ question: Question, names: TradeNames?) {
        id = String(describing: question.id)
        key = CatalogKey.question(question)
        subject = if case .languageLevel(let language) = question.id { CoachText(language) } else { nil }
        input = switch question.kind {
        case .open: .field(CoachField(question.id))
        case .number, .year: .field(.digits)
        case .yesNo: .yesNo
        case .pick(let options, _): .pick(options.enumerated().map {
            CoachOption(id: $0.offset, text: CoachText($0.element, names: names))
        })
        case .multiPick: .picks
        }
    }
}

extension CoachField {
    init(_ id: QuestionID) {
        self = switch id {
        case .name: .name
        case .roleForm, .roleWithout, .earlierJob(_, .role): .jobTitle
        case .employer, .earlierJob(_, .company): .company
        case .jobCity, .homeCity, .earlierJob(_, .city): .city
        case .phone: .phone
        case .email: .email
        default: .words
        }
    }
}

extension CoachText {
    init(_ language: LanguageName) {
        self = switch language {
        case .code(let code): .key(CatalogKey.option(.language(code)) ?? code)
        case .written(let words): .words(words)
        }
    }

    /// The words of an option: its catalog key, or for one of the trade's names the trade's own words.
    init(_ choice: Choice, names: TradeNames?) {
        if let key = CatalogKey.option(choice) {
            self = .key(key)
            return
        }
        let gender: Gender? = switch choice {
        case .roleName(.masculine): .masculine
        case .roleName(.feminine): .feminine
        default: nil
        }
        self = .words(names?.title(for: gender) ?? "")
    }
}

extension CoachReply {
    init(_ outcome: Turn.Outcome, names: TradeNames?) {
        self = switch outcome {
        case .skipped: .skipped
        case .answered(.yes): .yes
        case .answered(.no): .no
        case .answered(.text(let words)), .answered(.ownWords(let words)): .texts([.words(words)])
        case .answered(.choice(let choice)): .texts([CoachText(choice, names: names)])
        case .answered(.picks(let picks)): .texts(picks.map { .words($0.text) })
        }
    }
}

extension CoachProblem {
    init(_ problem: AnswerProblem) {
        self = switch problem {
        case .notANumber: .notANumber
        case .numberOutOfRange(let range): .numberOutOfRange(from: range.lowerBound, to: range.upperBound)
        case .notAYear: .notAYear
        case .yearOutOfRange(let range): .yearOutOfRange(from: range.lowerBound, to: range.upperBound)
        case .endBeforeStart: .endBeforeStart
        case .tooLong, .answersTooLong: .tooLong
        case .tooManyPicks(let max): .tooManyPicks(max: max)
        case .repeatedPick: .repeatedPick
        case .wrongKind, .notAnOption, .ownWordsNotAllowed, .blankPick: .notTaken
        }
    }
}
