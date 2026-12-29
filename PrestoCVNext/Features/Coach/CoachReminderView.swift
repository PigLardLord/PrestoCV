import PrestoCVPresentation
import SwiftUI

/// The notice of the coach's questions left halfway (#719), over the list and among the ways to start: the way back to
/// them, and the way to delete the answers, which asks first since it throws away what the person wrote. When the
/// answers cannot be read it says so, with the way to start again. When it shows and what it says are the view model's.
struct CoachReminderView: View {
    let reminder: CoachReminder
    /// Opens the chat, which goes on from the first open question.
    let open: () -> Void
    let delete: () -> Void
    /// Hides the notice of answers that cannot be read.
    let hide: () -> Void
    @State private var asksToDelete = false

    var body: some View {
        notice
            .accessibilityIdentifier("coach.unfinished")
            .confirmationDialog(
                Text("coach.unfinished.delete.title"), isPresented: $asksToDelete, titleVisibility: .visible
            ) {
                Button("coach.unfinished.delete.confirm", role: .destructive, action: delete)
                Button("coach.change.cancel", role: .cancel) {}
            } message: {
                Text("coach.unfinished.delete.message")
            }
    }

    @ViewBuilder
    private var notice: some View {
        switch reminder {
        case .halfway:
            InlineNotice(tone: reminder.tone.look, actions: [resuming, deleting]) {
                WholeWordsText("coach.unfinished.title")
                    .font(.lead)
            }
        case .notDeleted:
            InlineNotice(tone: reminder.tone.look, actions: [resuming, deleting]) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    WholeWordsText("coach.unfinished.title")
                        .font(.lead)
                    WholeWordsText("coach.unfinished.notDeleted")
                }
            }
        case .unreadable:
            InlineNotice(
                tone: reminder.tone.look,
                dismissal: NoticeAction("list.hide", actionIdentifier: "coach.unfinished.hide", perform: hide),
                actions: [
                    NoticeAction("coach.startAgain", actionIdentifier: "coach.unfinished.startAgain", perform: open)
                ]
            ) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    WholeWordsText("coach.unreadable.title")
                        .font(.lead)
                    WholeWordsText("coach.unreadable.message")
                }
            }
        }
    }

    private var resuming: NoticeAction {
        NoticeAction(
            "coach.unfinished.resume", actionIdentifier: "coach.unfinished.resume", emphasis: .preferred, perform: open)
    }

    private var deleting: NoticeAction {
        NoticeAction(
            "coach.unfinished.delete", actionIdentifier: "coach.unfinished.delete",
            label: "coach.unfinished.delete.confirm", emphasis: .destructive
        ) { asksToDelete = true }
    }
}

extension CoachReminderOutcome {
    /// What VoiceOver says once the deletion ended.
    var words: LocalizedStringResource {
        switch self {
        case .deleted: "coach.unfinished.deleted"
        case .notDeleted: "coach.unfinished.notDeleted"
        }
    }
}
