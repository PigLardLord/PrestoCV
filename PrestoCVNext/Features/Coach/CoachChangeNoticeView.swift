import PrestoCVPresentation
import SwiftUI

/// What a change does to the answers already given, and the two ways on (#719): how many it leaves out of the CV, and,
/// when the CV changes its language, how many stay in the one before until the person writes them again (#968). It
/// stands under the question whose answer changes, or over the trades when the trade does.
struct CoachChangeNoticeView: View {
    let notice: CoachChangeNotice
    /// Leaves the answers as they were.
    let leave: () -> Void
    let changeAnyway: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        InlineNotice(
            tone: leavesOut ? Tone.caution : Tone.information, actions: leavesOut ? [stay, drop] : [go, stay]
        ) {
            VStack(alignment: .leading, spacing: Spacing.tight) {
                let sentences = notice.sentences(in: locale)
                ForEach(sentences.indices, id: \.self) { index in
                    WholeWordsText(sentences[index])
                }
                if let rewriting = notice.rewriting(in: locale) {
                    WholeWordsText(rewriting)
                        .font(.detail)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var leavesOut: Bool { notice.leavesOut > 0 }

    private var stay: NoticeAction {
        NoticeAction("coach.change.leave", actionIdentifier: "coach.change.leave", perform: leave)
    }

    /// The change drops nothing: the answers stay, to be written again.
    private var go: NoticeAction {
        NoticeAction("coach.change.anyway", actionIdentifier: "coach.change.anyway", perform: changeAnyway)
    }

    private var drop: NoticeAction {
        NoticeAction(
            "coach.change.anyway", actionIdentifier: "coach.change.anyway", emphasis: .destructive,
            perform: changeAnyway)
    }
}

extension CoachChangeNotice {
    /// How many answers it leaves out, then how many stay in each other language.
    func sentences(in locale: Locale) -> [LocalizedStringResource] {
        (leavesOut > 0 ? [Self.losing(leavesOut)] : []) + staying.map {
            Self.staying($0.count, in: LanguageName.inSentence($0.language.tag, in: locale))
        }
    }

    /// Where the answers that stay are found, to write them again; nil when there are none.
    func rewriting(in locale: Locale) -> LocalizedStringResource? {
        guard !staying.isEmpty else { return nil }
        let count = staying.map(\.count).reduce(0, +)
        let name = LanguageName.inSentence(language.tag, in: locale)
        return count == 1 ? "coach.change.rewriting.one \(name)" : "coach.change.rewriting.several \(name)"
    }

    private static func losing(_ count: Int) -> LocalizedStringResource { "coach.change.losing \(count)" }

    private static func staying(_ count: Int, in name: String) -> LocalizedStringResource {
        "coach.change.staying \(count) \(name)"
    }
}
