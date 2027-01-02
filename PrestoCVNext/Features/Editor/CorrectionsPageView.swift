import PrestoCVPresentation
import SwiftUI

/// The page of the corrections proposed on what the person wrote (#993): a card for each text, with their words, the
/// corrected ones and the choice between the two, and before them a card for each sentence that seems cut off, which
/// only they can complete. Nothing changes until they tap, and no button takes all the corrections at once. A card
/// decided becomes a row in its place, with Undo; on the next visit it stands under "Already reviewed", with Review. The
/// bar says where the save stands, then what is left to decide; on a wide screen, where the page stands beside the CV's
/// page, it also keeps Export. After each decision VoiceOver goes to the next card to decide, and after the last to the
/// title.
struct CorrectionsPageView: View {
    @Bindable var corrections: CorrectionsViewModel
    /// Opens the export of this CV.
    let export: () -> Void
    /// The share that hangs from Export while the CV's page stands beside the form (#703); nil when none is open.
    let share: PDFShare?
    @FocusState private var focus: CorrectionsFocus?
    @AccessibilityFocusState private var spoken: CorrectionsFocus?
    @AccessibilityFocusState private var titleIsRead: Bool
    /// Where VoiceOver goes once the keyboard is away: the field Done closed, or the card after the one just decided.
    @State private var afterDone = AfterDone<CorrectionsFocus>()
    /// How many times a tap asked for another field while one was open: each leads back to the open one.
    @State private var askedForAnother = 0

    private var pageFocus: FieldFocus<CorrectionsFocus> {
        FieldFocus(keyboard: $focus, voiceOver: $spoken)
    }

    var body: some View {
        NarrowScreenLayout { isNarrow in
            // The title and the identifier are on a stack around the form and its Done bar, as on the editor's pages
            VStack(spacing: 0) {
                content
            }
            .navigationTitle(Text("corrections.title"))
            .saveStatusTitle(
                Text("corrections.title"), status: corrections.barLine.words, isBrief: corrections.barLine.isBrief,
                mark: corrections.barLine.mark, statusIdentifier: "corrections.status", voiceOver: $titleIsRead
            )
            .inlineNavigationTitle()
            .toolbar {
                if !isNarrow {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: export) {
                            Label("editor.export", symbol: .export)
                        }
                        .prominentBarButton()
                        .accessibilityIdentifier("editor.export")
                    }
                }
            }
            .sharePresentationFromTheLastBarButton(share)
        }
        // The editor's own reading stops while the page covers it
        .task(id: corrections.occasion) { await corrections.load() }
        .announce(corrections.problem) { $0.words }
        .onChange(of: corrections.focus) { _, now in speak(now) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("corrections.page")
    }

    /// Moves VoiceOver where the last action leads. With the keyboard up it goes once the keyboard is away, as after
    /// Done: before, the system would move it again.
    private func speak(_ place: CorrectionFocus?) {
        switch place {
        case .item(let id) where focus != nil:
            afterDone.done(leaving: .card(id))
            focus = nil
        case .item(let id): spoken = .card(id)
        case .title: titleIsRead = true
        case nil: break
        }
    }

    @ViewBuilder
    private var content: some View {
        switch corrections.content {
        case .checking:
            // What reads the texts is said while they are read, when the question comes up
            VStack(spacing: Spacing.medium) {
                LoadingView("corrections.checking")
                WholeWordsText("corrections.ai")
                    .footerTextStyle()
                    .multilineTextAlignment(.center)
            }
            .screenColumn(.content)
        case .nothing:
            Form {
                Section { AllDone(title: "corrections.nothing.title", line: "corrections.nothing.message") }
            }
            .formStyle(.grouped)
            .readableScrollContent()
        case .cards(let saysAllDecided):
            ScrollViewReader { scroll in
                form(saysAllDecided: saysAllDecided)
                    // Not in the tap itself: the list would take the place of the card from before the update that
                    // follows, and a card that leaves in that update puts the place past its end, which ends the app
                    // on iOS 26 (#1072)
                    .onChange(of: askedForAnother) { showField(in: scroll) }
            }
        }
    }

    /// Leads to the open field, which keeps the words typed in it when the person taps to open another. One whose text
    /// is gone is read from its head, with what to do with the words.
    private func showField(in scroll: ScrollViewProxy) {
        guard let field = corrections.editing else { return }
        scroll.scrollTo(field.item.id, anchor: .top)
        if field.isTextGone { spoken = .card(field.item.id) } else { focus = .field }
    }

    private func form(saysAllDecided: Bool) -> some View {
        Form {
            SaveStatusInForm(isBrief: corrections.barLine.isBrief) {
                WholeWordsText(corrections.barLine.words)
                    .footerTextStyle()
                    .accessibilityIdentifier("corrections.status")
            }
            if saysAllDecided {
                Section {
                    AllDone(title: "corrections.allDecided.title", line: "corrections.allDecided.line")
                }
            } else if corrections.explainsCorrections {
                Section {} footer: {
                    WholeWordsText("corrections.intro")
                        .font(.detail)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("corrections.intro")
                }
            }
            ForEach(corrections.items) { item in
                Section { row(item) }
            }
            if !corrections.alreadyDecided.isEmpty {
                Section {
                    ForEach(corrections.alreadyDecided) { row($0) }
                } header: {
                    SectionHeader("corrections.decided.header")
                }
            }
            if corrections.explainsCorrections {
                Section {} footer: {
                    WholeWordsText("corrections.ai")
                        .footerTextStyle()
                        .accessibilityIdentifier("corrections.ai")
                }
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .doneAboveTheKeyboard("editor.done", focus: DoneFields(typing: focus, in: pageFocus), afterDone: $afterDone)
    }

    private func row(_ item: CorrectionItem) -> some View {
        CorrectionRow(corrections: corrections, item: item, focus: pageFocus) { askedForAnother += 1 }
    }
}

/// What the focus of the page goes to.
enum CorrectionsFocus: Hashable {
    /// The field open on a card
    case field
    /// The head of a card: VoiceOver's focus alone
    case card(CorrectionItem.ID)
}

/// That nothing is left to do here, with what to know then.
private struct AllDone: View {
    let title: LocalizedStringResource
    let line: LocalizedStringResource

    var body: some View {
        SideBySide(.tileAndWords) {
            StateMarkImage(.taken)
            VStack(alignment: .leading) {
                WholeWordsText(title)
                    .font(.lead)
                WholeWordsText(line)
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One text of the page: the card that waits for the person, the same with its field open, or what they decided.
private struct CorrectionRow: View {
    @Bindable var corrections: CorrectionsViewModel
    let item: CorrectionItem
    let focus: FieldFocus<CorrectionsFocus>
    /// A tap asked for this card's field while the one of another card holds words.
    let fieldRefused: () -> Void

    var body: some View {
        if corrections.editing?.item.id == item.id {
            editing
        } else {
            switch item.standing {
            case .cutOff: cutOff
            case .proposed(let correction): proposed(correction)
            case .decided(let decision): decided(decision)
            }
        }
    }

    private var problem: LocalizedStringResource? { corrections.problem(on: item)?.words }

    private var unfinishedHead: ProposalCardHead {
        ProposalCardHead.toCheck("corrections.cutOff.title", place: item.place.words)
    }

    private func card(
        _ head: ProposalCardHead, actions: [ProposalCardAction], @ViewBuilder content: () -> some View
    ) -> some View {
        ProposalCard(
            head, problem: problem, actions: actions, voiceOver: focus.voiceOver, as: CorrectionsFocus.card(item.id),
            content: content)
    }

    private var cutOff: some View {
        card(unfinishedHead, actions: [
            ProposalCardAction(action("corrections.complete") { startEditing() }),
            ProposalCardAction(action("corrections.leave") {
                Task { await corrections.leaveAsItIs(item) }
            }),
        ]) {
            WholeWordsText(verbatim: item.written)
            unfinishedLine
        }
    }

    private var unfinishedLine: some View {
        WholeWordsText("corrections.cutOff.line")
            .font(.detail)
            .foregroundStyle(Color.secondary)
    }

    private func proposed(_ correction: TextCorrection) -> some View {
        card(ProposalCardHead.place(item.place.words), actions: [
            ProposalCardAction(action("corrections.use") {
                Task { await corrections.use(item) }
            }),
            ProposalCardAction(action("corrections.keep") {
                Task { await corrections.keep(item) }
            }),
        ]) {
            CaptionedText(own: item.written, caption: "corrections.written")
            CaptionedText(
                proposed: correction.text, changed: correction.changes.flatMap(\.marks), spoken: correction.spoken,
                caption: "corrections.proposed",
                edit: action("corrections.edit") { startEditing() }
            )
        }
    }

    @ViewBuilder
    private var editing: some View {
        let isCompleting = corrections.editing?.isCompleting == true
        let use = ProposalCardAction(
            action("corrections.useEdited") { Task { await corrections.useEdited() } },
            isOn: corrections.editing?.canBeUsed == true)
        let cancel = ProposalCardAction(action("editor.cancel") {
            focus.keyboard.wrappedValue = nil
            corrections.stopEditing()
        })
        // With its text gone there is nothing to complete or to put the words in: they can be copied, from a field that
        // leaves the keyboard down, so that VoiceOver reads the line first
        let isTextGone = item.isTextGone
        card(isCompleting && !isTextGone ? unfinishedHead : ProposalCardHead.place(item.place.words),
             actions: isTextGone ? [cancel] : [use, cancel]) {
            if isTextGone {
                WholeWordsText("corrections.field.textGone")
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
            }
            if !isCompleting {
                CaptionedText(own: item.written, caption: "corrections.written")
            }
            ParagraphField(
                boxed: isCompleting ? "corrections.written" : "corrections.proposed", text: words, focus: focus,
                as: CorrectionsFocus.field)
            if isCompleting, !isTextGone {
                unfinishedLine
            }
        }
        .task {
            if !isTextGone { focus.keyboard.wrappedValue = .field }
        }
    }

    private func decided(_ decision: CorrectionDecision) -> some View {
        DecidedRow(
            decision.kind.words, place: item.place.words, text: decision.text, isNew: decision.action != .review,
            problem: problem, action: action(on: decision), voiceOver: focus.voiceOver,
            as: CorrectionsFocus.card(item.id)
        )
    }

    private func action(on decision: CorrectionDecision) -> NoticeAction? {
        switch decision.action {
        case .undo: action("corrections.undo") { Task { await corrections.undo(item) } }
        case .review: action("readyLines.export.review") {
            Task { await corrections.review(item) }
        }
        case .none: nil
        }
    }

    /// A button of this card, which VoiceOver reads with the place: the cards have the same buttons.
    private func action(_ title: LocalizedStringResource, perform: @escaping () -> Void) -> NoticeAction {
        NoticeAction(
            title,
            label: "corrections.action \(String(localized: title)) \(item.place.words)", perform: perform)
    }

    private func startEditing() {
        if !corrections.startEditing(item) { fieldRefused() }
    }

    /// What the open field holds.
    private var words: Binding<String> {
        Binding {
            corrections.editing?.words ?? ""
        } set: { words in
            corrections.editing?.words = words
        }
    }
}
