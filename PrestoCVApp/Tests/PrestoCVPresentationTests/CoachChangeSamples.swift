import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

extension DocumentLanguage {
    static let italian = ExportLanguage.preferred(["it"]).language
    static let german = ExportLanguage.preferred(["de"]).language
    static let french = ExportLanguage.preferred(["fr"]).language
}

extension CoachChangeNotice.Left {
    init(_ tag: String, _ count: Int) { self.init(language: .preferred([tag]), count: count) }
}

extension CoachFake {
    /// The session of a CV in English with these answers, at the last question: every other one before it was skipped.
    static func session(
        over script: Script, answers: [QuestionID: Answer], leftIn: [QuestionID: [String: DocumentLanguage]] = [:]
    ) throws -> PendingCoachSession {
        let new = session(over: script)
        var answered = CoachSession(script: script, answers: answers, skipped: [], thisYear: thisYear)
        while case .asking(let question, _, _) = answered.state, question.id != .homeCity {
            try answered.handle(.skip, thisYear: thisYear)
        }
        return PendingCoachSession(
            language: new.language, questions: new.questions, leftIn: leftIn, market: new.market, seed: new.seed,
            form: nil, session: answered, started: new.started, changed: new.changed)
    }
}
