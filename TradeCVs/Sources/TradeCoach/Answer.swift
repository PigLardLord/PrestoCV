// MARK: - An answer

/// What the person sends for a question. Numbers and years come as the digits typed: the core reads and checks them,
/// so no view holds that rule.
public enum Answer: Hashable, Sendable {
    /// The words of an open question, or the digits of a number or a year.
    case text(String)
    case yes
    case no
    /// One option of a pick.
    case choice(Choice)
    /// The person's own words for a pick that allows them, such as their role written as they want it.
    case ownWords(String)
    /// The options picked and the words written for a multiple pick, in the order given.
    case picks([Pick])
}

/// One item of a multiple pick.
public enum Pick: Hashable, Sendable {
    /// An option, with the words the view showed for it: the chat repeats them, and the CV says the same choice in its
    /// own language (`CoachResult.worded(by:)`).
    case option(Choice, label: String)
    case ownWords(String)

    /// The words of the item.
    public var text: String {
        switch self {
        case .option(_, let label): label
        case .ownWords(let words): words
        }
    }

    var trimmed: Pick {
        switch self {
        case .option(let choice, let label): .option(choice, label: label.trimmed)
        case .ownWords(let words): .ownWords(words.trimmed)
        }
    }
}

/// Why an answer is refused, as a code the view turns into the catalog's text (R13).
public enum AnswerProblem: Error, Hashable, Sendable {
    /// The answer is not of the question's kind, such as a yes to an open question.
    case wrongKind
    /// A pick that is not one of the question's options.
    case notAnOption
    /// Own words for a pick that takes only its options.
    case ownWordsNotAllowed
    /// An item of a multiple pick with no words.
    case blankPick
    /// The same option or the same words twice in a multiple pick, ignoring case and accents.
    case repeatedPick
    case tooManyPicks(max: Int)
    /// A number question answered with something other than digits.
    case notANumber
    case numberOutOfRange(ClosedRange<Int>)
    /// A year that is not four digits.
    case notAYear
    /// A year before 1900 or after the year it is.
    case yearOutOfRange(ClosedRange<Int>)
    /// An end year before its start year.
    case endBeforeStart
    /// Words the CV could not hold in one of its texts: over `AnswerLimits.maxCharacters` characters or
    /// `AnswerLimits.maxBytes` UTF-8 bytes.
    case tooLong
    /// Words that would bring the session's answers together over `AnswerLimits.maxAllWordsBytes`.
    case answersTooLong
    /// Words the CV does not take as an email address. The CV's own rule says it, where TradeCoach and the app's domain
    /// are both visible (`PendingCoachSession.applying(_:thisYear:at:)`): the session alone keeps them.
    case notAnEmail
    /// Words the CV does not take as a phone number, said in the same place.
    case notAPhone
}

/// The most an answer holds, so that a finished session always makes a CV the save rule takes (#874): one answer as one
/// text of the CV, all the answers together within a quarter of the CV's texts, and as many items in a pick as the
/// session's file keeps. TradeCoach does not see the CV's limits (`CVLimits`, in the app's domain): a test where both
/// are visible holds these numbers to them.
public enum AnswerLimits {
    /// The characters of one answer's words, or of one item of a pick: `CVLimits.maxTextCharacters`.
    public static let maxCharacters = 10_000
    /// The UTF-8 bytes of one answer's words, or of one item of a pick: `CVLimits.maxTextBytes`.
    public static let maxBytes = 16_384
    /// The UTF-8 bytes of the words of all the answers kept together: a quarter of `CVLimits.maxTotalTextBytes`. The
    /// role is written twice (the title and the latest job), an answer no field or proposal holds once beside the CV
    /// and in no field, and the rest is left to the trade's lines.
    public static let maxAllWordsBytes = 65_536
    /// The items of a multiple pick, whatever its own maximum: the picks the session's file keeps of one answer.
    public static let maxPicks = 100
}

// MARK: - Checking an answer against its question

extension Answer {
    /// The earliest year a year question takes, as the CV's dates (`PartialDate`).
    static let earliestYear = 1900

    /// The answer as it is kept, its words trimmed, or nil when it is empty: an empty send counts as skipped (coach
    /// analysis 2.5). Throws the code of the first problem found.
    func checked(for kind: QuestionKind, thisYear: Int) throws(AnswerProblem) -> Answer? {
        switch (kind, self) {
        case (.open, .text(let words)):
            return try Self.fitting(words.trimmed).map(Answer.text)
        case (.number(let range), .text(let digits)):
            return try Self.number(digits.trimmed, in: range).map { .text(String($0)) }
        case (.year, .text(let digits)):
            return try Self.year(digits.trimmed, thisYear: thisYear).map { .text(String($0)) }
        case (.yesNo, .yes), (.yesNo, .no):
            return self
        case (.pick(let options, _), .choice(let choice)):
            guard options.contains(choice) else { throw .notAnOption }
            return self
        case (.pick(_, let allowsOwn), .ownWords(let words)):
            if words.trimmed.isEmpty { return nil }
            guard allowsOwn else { throw .ownWordsNotAllowed }
            return try Self.fitting(words.trimmed).map(Answer.ownWords)
        case (.multiPick(let options, let max, let allowsOwn), .picks(let picks)):
            return try Self.picks(picks, options: options, max: max, allowsOwn: allowsOwn)
        default:
            throw .wrongKind
        }
    }

    /// The words, nil when there are none; throws when the CV could not hold them in one text.
    private static func fitting(_ words: String) throws(AnswerProblem) -> String? {
        if words.isEmpty { return nil }
        guard fits(words) else { throw .tooLong }
        return words
    }

    /// Whether words fit one text of the CV: as many characters and UTF-8 bytes as `AnswerLimits` allows.
    static func fits(_ words: String) -> Bool {
        words.utf8.count <= AnswerLimits.maxBytes && words.count <= AnswerLimits.maxCharacters
    }

    /// The UTF-8 bytes of the answer's words: its text, its own words or the words of its picks.
    var wordBytes: Int {
        switch self {
        case .text(let words), .ownWords(let words): words.utf8.count
        case .picks(let picks): picks.reduce(0) { $0 + $1.text.utf8.count }
        case .yes, .no, .choice: 0
        }
    }

    /// The years a year question takes when it is `thisYear`.
    static func years(until thisYear: Int) -> ClosedRange<Int> {
        earliestYear...max(earliestYear, thisYear)
    }

    private static func number(_ digits: String, in range: ClosedRange<Int>) throws(AnswerProblem) -> Int? {
        if digits.isEmpty { return nil }
        guard digits.allSatisfy(\.isASCIIDigit) else { throw .notANumber }
        guard let value = Int(digits), range.contains(value) else { throw .numberOutOfRange(range) }
        return value
    }

    private static func year(_ digits: String, thisYear: Int) throws(AnswerProblem) -> Int? {
        if digits.isEmpty { return nil }
        guard digits.count == 4, digits.allSatisfy(\.isASCIIDigit), let year = Int(digits) else { throw .notAYear }
        let range = years(until: thisYear)
        guard range.contains(year) else { throw .yearOutOfRange(range) }
        return year
    }

    private static func picks(
        _ picks: [Pick], options: [Choice], max: Int?, allowsOwn: Bool
    ) throws(AnswerProblem) -> Answer? {
        var kept: [Pick] = []
        var words: Set<String> = []
        var choices: Set<Choice> = []
        for pick in picks.map(\.trimmed) {
            switch pick {
            case .option(let choice, _):
                guard options.contains(choice) else { throw .notAnOption }
                guard choices.insert(choice).inserted else { throw .repeatedPick }
            case .ownWords:
                guard allowsOwn else { throw .ownWordsNotAllowed }
            }
            guard !pick.text.isEmpty else { throw .blankPick }
            guard fits(pick.text) else { throw .tooLong }
            guard words.insert(Folding.folded(pick.text)).inserted else { throw .repeatedPick }
            kept.append(pick)
        }
        if kept.isEmpty { return nil }
        let most = min(max ?? AnswerLimits.maxPicks, AnswerLimits.maxPicks)
        if kept.count > most { throw .tooManyPicks(max: most) }
        return .picks(kept)
    }

    /// The whole number of a kept number or year answer.
    var number: Int? {
        if case .text(let digits) = self { Int(digits) } else { nil }
    }

    /// The words of a kept answer: an open answer's or the person's own.
    var words: String? {
        switch self {
        case .text(let words), .ownWords(let words): words
        case .yes, .no, .choice, .picks: nil
        }
    }
}

extension Character {
    var isASCIIDigit: Bool { isASCII && isWholeNumber }
}

extension String {
    /// The text without the spaces and line breaks around it, read with `Character.isWhitespace`: Foundation's
    /// `trimmingCharacters(in:)` needs the full Foundation (R18).
    var trimmed: String {
        guard let first = firstIndex(where: { !$0.isWhitespace }), let last = lastIndex(where: { !$0.isWhitespace }) else {
            return ""
        }
        return String(self[first...last])
    }
}
