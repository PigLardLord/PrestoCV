import PrestoCVPresentation
import SwiftUI

// The words of the coach's chat: the view model gives catalog keys, codes and the person's own text, and only the view
// turns them into words (R13).

extension CoachText {
    /// The words as they are shown: the catalog's, or the person's own.
    var shown: String {
        switch self {
        case .key(let key): String(localized: String.LocalizationValue(key))
        case .words(let words): words
        }
    }
}

extension CoachQuestion {
    /// The question's words. The one about a language's level names the language.
    var words: LocalizedStringResource {
        if let subject {
            let language = subject.shown
            return "coach.question.languageLevel \(language)"
        }
        return LocalizedStringResource(String.LocalizationValue(key))
    }

    /// Whether the person can write the answer, not only tap it.
    var isWritten: Bool {
        switch input {
        case .field, .picks: true
        case .yesNo, .pick: false
        }
    }
}

extension CoachReply {
    /// What the person's bubble says.
    var shown: String {
        switch self {
        case .skipped: String(localized: "coach.skipped")
        case .yes: String(localized: "coach.yes")
        case .no: String(localized: "coach.no")
        case .texts(let texts): texts.map(\.shown).joined(separator: ", ")
        }
    }
}

extension CoachProblem {
    /// Why the answer was not taken, and what to write.
    var words: LocalizedStringResource {
        switch self {
        case .notANumber: "coach.problem.notANumber"
        case .numberOutOfRange(let first, let last): "coach.problem.numberOutOfRange \(first) \(last)"
        case .notAYear: "coach.problem.notAYear"
        case .yearOutOfRange(let first, let last):
            // As text: a year takes no separator of thousands
            Self.outOfRange(firstYear: String(first), lastYear: String(last))
        case .endBeforeStart: "coach.problem.endBeforeStart"
        case .tooLong: "coach.problem.tooLong"
        case .tooManyPicks(let most): "coach.problem.tooManyPicks \(most)"
        case .repeatedPick: "coach.problem.repeatedPick"
        case .notTaken: "coach.problem.notTaken"
        }
    }

    private static func outOfRange(firstYear: String, lastYear: String) -> LocalizedStringResource {
        "coach.problem.yearOutOfRange \(firstYear) \(lastYear)"
    }
}

extension CoachField {
    /// The kind of text the field asks for, which gives its keyboard and what AutoFill offers.
    var input: FieldInput {
        switch self {
        case .words: .sentence
        case .name: .personName
        case .jobTitle: .jobTitle
        case .company: .organization
        case .city: .city
        case .phone: .phone
        case .email: .email
        case .digits: .year
        }
    }
}
