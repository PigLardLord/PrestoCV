import SwiftUI

/// How many answers already given a change would leave out of the CV, and the two ways on (#719): under the question
/// whose answer changes, or over the trades when the trade does.
struct AnswersLeftOutNotice: View {
    let count: Int
    /// Leaves the answers as they were.
    let leave: () -> Void
    let changeAnyway: () -> Void

    var body: some View {
        InlineNotice(
            tone: Tone.caution,
            actions: [
                NoticeAction("coach.change.leave", actionIdentifier: "coach.change.leave", perform: leave),
                NoticeAction(
                    "coach.change.anyway", actionIdentifier: "coach.change.anyway", emphasis: .destructive,
                    perform: changeAnyway)
            ]
        ) {
            WholeWordsText(Self.words(count))
        }
    }

    /// What it says, for VoiceOver to announce too.
    static func words(_ count: Int) -> LocalizedStringResource {
        "coach.change.losing \(count)"
    }
}
