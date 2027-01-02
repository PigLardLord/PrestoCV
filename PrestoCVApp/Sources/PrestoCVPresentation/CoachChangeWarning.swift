import Observation
import PrestoCVWorkflowPorts
internal import TradeCoach

/// What a change of an answer, of the trade or of the language does to the answers the person already gave: how many
/// it leaves out of the CV and how many stay in another language. A change that does either is held until the person,
/// told of it by the notice, takes it or leaves it. What the chat does with a change taken is the chat's.
@MainActor
@Observable
final class CoachChangeWarning {
    /// What the change held does to the answers; nil while none is held.
    private(set) var notice: CoachChangeNotice?
    /// Which of the notices given that is, so that another change that says the same is said again.
    var number: Int? { notice == nil ? nil : given }
    private var given = 0
    /// The session with the change held.
    @ObservationIgnored private(set) var held: PendingCoachSession?

    /// Whether `next`, with an answer of `before` changed, is held. It leaves out the answers whose questions are no
    /// longer asked: the session hides them and brings them back with their questions, but neither the CV nor a chat
    /// taken up again has them.
    func holds(_ next: PendingCoachSession, withAnAnswerChangedFrom before: PendingCoachSession) -> Bool {
        let asked = Set(next.session.path.map(\.id))
        return holds(next, leavingOut: Self.answers(of: before) { id, _ in !asked.contains(id) }, staying: [])
    }

    /// Whether `next`, with the questions of another trade or language than those of `before`, is held. It leaves out
    /// the answers it does not have, and a change of language also tells those that stay in another one. That change
    /// does not tell a name picked for the job as left out, the trade's or that of who lacks a qualification it needs,
    /// when the job is asked again: among the names the trade has in the new language, or in words under a line that
    /// says the name before.
    func holds(_ next: PendingCoachSession, withOtherQuestionsThan before: PendingCoachSession) -> Bool {
        let changesLanguage = next.language != before.language
        let asksTheJob = changesLanguage && next.session.answer(for: .roleForm) == nil
        let left = Self.answers(of: before) { id, answer in
            guard next.session.answer(for: id) == nil else { return false }
            if asksTheJob, [.roleForm, .roleWithout].contains(id), case .choice = answer { return false }
            return true
        }
        return holds(next, leavingOut: left, staying: changesLanguage ? Self.staying(in: next) : [])
    }

    /// The change held was taken or left, or the person went on to something else.
    func letGo() {
        notice = nil
        held = nil
    }

    /// Holds a change that does something to the answers.
    private func holds(_ next: PendingCoachSession, leavingOut left: Int, staying: [CoachChangeNotice.Left]) -> Bool {
        guard left > 0 || !staying.isEmpty else { return false }
        held = next
        notice = CoachChangeNotice(
            leavesOut: left, staying: staying, language: ExportLanguage(language: next.language))
        given += 1
        return true
    }

    /// How many answers of `session` are left out. A question skipped is no answer.
    private static func answers(
        of session: PendingCoachSession, leftOut isLeftOut: (QuestionID, Answer) -> Bool
    ) -> Int {
        session.session.history.count {
            if case .answered(let answer) = $0.outcome { isLeftOut($0.question.id, answer) } else { false }
        }
    }

    /// The answers of `session` left in another language than its CV's, the language of the most first.
    private static func staying(in session: PendingCoachSession) -> [CoachChangeNotice.Left] {
        Dictionary(grouping: session.answersLeft.values, by: { $0 })
            .map { CoachChangeNotice.Left(language: ExportLanguage(language: $0.key), count: $0.value.count) }
            .sorted { ($1.count, $0.language.tag) < ($0.count, $1.language.tag) }
    }
}
