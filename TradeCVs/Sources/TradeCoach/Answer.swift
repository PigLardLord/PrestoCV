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
    /// An option, with the words the view showed for it: those words are the person's answer, and they go into the CV
    /// as shown (a quality or a language's name).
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
            return words.trimmed.isEmpty ? nil : .text(words.trimmed)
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
            return .ownWords(words.trimmed)
        case (.multiPick(let options, let max, let allowsOwn), .picks(let picks)):
            return try Self.picks(picks, options: options, max: max, allowsOwn: allowsOwn)
        default:
            throw .wrongKind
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
            guard words.insert(Folding.folded(pick.text)).inserted else { throw .repeatedPick }
            kept.append(pick)
        }
        if kept.isEmpty { return nil }
        if let max, kept.count > max { throw .tooManyPicks(max: max) }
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
