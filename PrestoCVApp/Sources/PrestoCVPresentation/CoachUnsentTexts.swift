internal import PrestoCVDomain
import PrestoCVWorkflowPorts
internal import TradeCoach

/// What the person had not sent in each question left, by question, until it is asked again: a change can open a second
/// question before the chat is back at the first. Its texts are kept with the session (#1042), so that a chat closed,
/// or an app ended, loses none; the choices of a multiple pick are not.
struct CoachUnsentTexts {
    /// What was written and chosen in a question, and not sent.
    struct Left {
        let text: String
        /// The items of a multiple pick; nil for a text taken from a session kept.
        let picks: [CoachPick]?
        /// The language of each text, without the spaces around it.
        let written: [String: DocumentLanguage]
        /// Whether the text is the person's: not empty, and not what the field started from.
        let isTyped: Bool

        /// The text to keep with a session whose CV is in `language`, nil when the person typed none.
        fileprivate func kept(over language: DocumentLanguage) -> UnsentText? {
            guard isTyped else { return nil }
            let tongue = written[CoachChatViewModel.trimmed(text)]
            return UnsentText(text: text, leftIn: tongue.flatMap { $0.primary == language.primary ? nil : $0 })
        }
    }

    private var left: [String: Left] = [:]

    init() {}

    /// The texts a session was kept with.
    init(of session: PendingCoachSession) {
        for (id, unsent) in session.unsent {
            left[String(describing: id)] = Left(
                text: unsent.text, picks: nil,
                written: [CoachChatViewModel.trimmed(unsent.text): unsent.leftIn ?? session.language], isTyped: true)
        }
    }

    mutating func putAside(_ unsent: Left, in question: String) { left[question] = unsent }

    mutating func takeUp(_ question: String) -> Left? { left.removeValue(forKey: question) }

    mutating func drop(_ id: QuestionID) { left[String(describing: id)] = nil }

    func holds(_ question: String) -> Bool { left[question] != nil }

    /// `session` with the texts to keep: those of its questions put aside, and `current`, what is in the question open.
    func kept(in session: PendingCoachSession, open question: String?, holding current: Left?) -> PendingCoachSession {
        var session = session
        session.unsent = [:]
        for id in session.session.path.map(\.id) {
            let name = String(describing: id)
            session.unsent[id] = (name == question ? current : left[name])?.kept(over: session.language)
        }
        return session
    }
}
