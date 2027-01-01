import PrestoCVDomain
import TradeCoach

/// The contacts the coach asks for. It takes what the CV takes, and refuses the rest at the question (#1043): the rule
/// is the CV's own (`EmailAddress`, `PhoneNumber`), applied here because `TradeCoach` does not see the app's domain.
enum CoachContact {
    /// Why the CV would leave out an answer kept for `question`; nil for one it takes, and for any other question.
    static func problem(of answer: Answer?, to question: QuestionID) -> AnswerProblem? {
        guard case .text(let words) = answer else { return nil }
        return switch question {
        case .email: EmailAddress(words) == nil ? .notAnEmail : nil
        case .phone: PhoneNumber(words) == nil ? .notAPhone : nil
        default: nil
        }
    }
}

extension PendingCoachSession {
    /// The session with each contact the CV refuses asked again, its words in the field as if typed and not sent: an
    /// earlier version of the app took them (#1043). What was typed after one and not sent stays instead of it.
    public func askingRefusedContactsAgain(thisYear: Int) -> PendingCoachSession {
        let refused = session.answers.filter { CoachContact.problem(of: $0.value, to: $0.key) != nil }
        guard !refused.isEmpty else { return self }
        var asking = self
        asking.session = CoachSession(
            script: session.script, answers: session.answers.filter { refused[$0.key] == nil },
            skipped: session.skipped, thisYear: thisYear)
        for case (let question, .text(let words)) in refused where unsent[question] == nil {
            asking.unsent[question] = Unsent(field: UnsentText(text: words, leftIn: nil))
        }
        return asking
    }
}
