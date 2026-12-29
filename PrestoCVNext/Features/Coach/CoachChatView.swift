import PrestoCVPresentation
import SwiftUI

/// The coach's chat (#719): one question at a time, with the answers given above it. A new chat asks for the language
/// of the CV with a tap (#968), then opens the search of the person's trade (`TradeSearchView`). An open question, a
/// number or a year is answered in the bar under the chat, which brings the keyboard; yes or no and a single choice are
/// answered with a tap; several choices are sent with the bar's button, where the person can add their own words. Skip
/// passes any question. A tap on an answer opens its question again, to change it: Cancel takes the place of Skip, and
/// a change that would leave other answers out of the CV says so first, in a notice under the question. The language
/// and the trade, above the answers, are changed the same way, the trade in the search. The X closes the chat at once,
/// since every answer given is kept, and the next chat goes on from there. The view model decides the questions and
/// what an answer may be; the shell opens the CV once the last one is settled.
struct CoachChatView: View {
    @Bindable var chat: CoachChatViewModel
    let close: () -> Void
    @Environment(\.locale) private var locale
    @FocusState private var focus: Field?
    @AccessibilityFocusState private var spoken: Field?
    /// How many times the return key made the field anew, since a field that wraps shows its line break until
    /// then.
    @State private var refreshed = 0
    /// The question answered last with the return key: the keyboard stays up when it is still the one asked.
    @State private var returned: String?
    /// What the field was handed last, since a field can hand the same text over twice.
    @State private var entries = FieldEntries()
    /// The question asked when the notice that answers are not kept came: the chat starts at the notice until the next.
    @State private var noticed: String?
    /// Whether the chat goes on under the room it has.
    @State private var goesOnBelow = false
    /// How many times a question came that goes on under the room: each one shows the scroll bar for a moment.
    @State private var flashes = 0

    /// The field of one question. Each question has a field of its own, made anew when its return key is refused, so
    /// that the keyboard is the one the question asks for and the focus moves to a field that is on the screen.
    private struct Field: Hashable {
        let question: String
        let refreshed: Int
    }

    /// A question, and whether the room cuts it.
    private struct Cut: Equatable {
        let question: String?
        let goesOnBelow: Bool
    }

    /// Where the chat scrolls to: the question asked, with its picks, the notice above it, or the one under it about
    /// the answers a change leaves out.
    private enum Place: Hashable {
        case notice
        case asked
        case leavesOut
    }

    var body: some View {
        NavigationStack {
            page
                .sheetTitleBar(
                    title, button: .closeMark, words: "coach.close", actionIdentifier: "coach.close", action: close
                )
                .changingBarTitle(title)
                .toolbar {
                    if chat.status == .asking || chat.isChanging {
                        ToolbarItem(placement: .primaryAction) {
                            if chat.isChanging {
                                Button("coach.change.cancel") { chat.cancelChange() }
                                    .accessibilityIdentifier("coach.change.cancel")
                            } else {
                                Button("coach.skip") { chat.skip() }
                                    .accessibilityIdentifier("coach.skip")
                            }
                        }
                    }
                }
        }
        .task { await chat.load() }
        .onChange(of: fieldAsked, initial: true) { _, field in focus = field }
        .announce(chat.question) { $0.words }
        .announce(chat.status == .choosingLanguage ? true : nil) { _ in "coach.question.cvLanguage" }
        .announce(chat.problem) { $0.words }
        .announce(chat.warning) { _ in chat.leavesOut.map { AnswersLeftOutNotice.words($0) } }
        .announce(chat.isNotKept ? true : nil) { _ in "coach.notKept" }
    }

    /// The field the keyboard comes up for. Several choices take words too, but start from the taps: their field has
    /// the keyboard once the person sent words of their own with the return key, for the next ones.
    private var fieldAsked: Field? {
        guard let question = chat.question else { return nil }
        switch question.input {
        case .field: break
        case .picks where returned == question.id: break
        case .picks, .pick, .yesNo: return nil
        }
        return Field(question: question.id, refreshed: refreshed)
    }

    private var title: Text {
        if chat.isChanging { Text("coach.change.title") } else { statusTitle }
    }

    private var statusTitle: Text {
        switch chat.status {
        case .asking: Text("coach.progress \(chat.position) \(chat.total)")
        case .choosingTrade: Text("coach.question.ownTrade")
        case .loading, .unreadable, .choosingLanguage, .finishing, .finished, .notMade: Text("coach.title")
        }
    }

    @ViewBuilder
    private var page: some View {
        switch chat.status {
        case .loading:
            LoadingView("coach.loading")
        case .unreadable:
            EmptyStateView(
                symbol: .alert, title: "coach.unreadable.title", message: "coach.unreadable.message",
                actions: [
                    NoticeAction("coach.startAgain", actionIdentifier: "coach.startAgain", emphasis: .preferred) {
                        chat.startAgain()
                    }
                ])
        case .choosingTrade:
            if let trades = chat.trades {
                TradeSearchView(search: trades, leavesOut: chat.leavesOut.map { leavesOut($0) }, warning: chat.warning)
            }
        case .choosingLanguage, .asking:
            conversation
        case .finishing, .finished:
            LoadingView("coach.finishing")
        case .notMade:
            EmptyStateView(
                symbol: .alert, title: "coach.notMade.title", message: "coach.notMade.message",
                actions: [
                    NoticeAction("coach.makeAgain", actionIdentifier: "coach.makeAgain", emphasis: .preferred) {
                        chat.makeAgain()
                    }
                ])
        }
    }

    private var conversation: some View {
        messages
            // Behind the keyboard too: its rounded corners show what is there
            .background { Color.groupedBackground.ignoresSafeArea() }
            .safeAreaBar(edge: .top) {
                if chat.showsProgress {
                    ProgressLine(position: chat.position, of: chat.total)
                        .padding(.horizontal, Spacing.medium)
                        .readableWidth()
                }
            }
            .safeAreaBar(edge: .bottom) { answer }
    }

    private var messages: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    // Not as the search's title asks it: with no trade picked, that is the question on the role too
                    if let trade = chat.trade {
                        if chat.asksLanguage {
                            ChatBubble(question: "coach.question.cvLanguage")
                            ChatBubble(answer: name(of: chat.language), hint: "coach.change.hint") {
                                chat.changeLanguage()
                            }
                        }
                        ChatBubble(question: "coach.trades.search")
                        ChatBubble(answer: trade.shown, hint: "coach.change.hint") { chat.changeTrade() }
                        WholeWordsText("coach.change.howTo")
                            .footerTextStyle()
                    }
                    ForEach(chat.turns) { turn in
                        ChatBubble(question: turn.question.words)
                        if turn.id == chat.turns.first?.id {
                            ChatFootnote("coach.footnote", in: .messages)
                        }
                        if turn.reply == .skipped {
                            ChatBubble(skipped: "coach.skipped", hint: "coach.change.hint") { chat.change(turn) }
                        } else {
                            ChatBubble(answer: turn.reply.shown, hint: "coach.change.hint") { chat.change(turn) }
                        }
                    }
                    // Beside the question, where the chat stands: above the answers it would be out of sight
                    if chat.isNotKept {
                        InlineNotice(tone: Tone.caution, actions: []) { Text("coach.notKept") }
                            .padding(.top, Spacing.small)
                            .id(Place.notice)
                    }
                    if let question = chat.question {
                        // Room of its own above it, so that it does not touch the progress line when it starts there
                        asked(question)
                            .padding(.top, Spacing.small)
                            .id(Place.asked)
                    }
                    if chat.status == .choosingLanguage {
                        languages
                            .padding(.top, Spacing.small)
                            .id(Place.asked)
                    }
                    if let count = chat.leavesOut {
                        leavesOut(count)
                            .id(Place.leavesOut)
                    }
                }
                .screenColumn(.content)
            }
            // The question asked stays above the keyboard; a chat of a few lines starts at the top
            .defaultScrollAnchor(.bottom)
            .defaultScrollAnchor(.top, for: .alignment)
            .scrollDismissesKeyboard(.interactively)
            // On a small iPhone the largest text leaves the choices below the room: the scroll bar tells there is more
            .onScrollGeometryChange(for: Bool.self) { geometry in
                let end = geometry.contentOffset.y + geometry.containerSize.height - geometry.contentInsets.bottom
                return geometry.contentSize.height - end > 1
            } action: { _, isMore in
                goesOnBelow = isMore
            }
            .onChange(of: Cut(question: chat.question?.id, goesOnBelow: goesOnBelow)) { _, cut in
                if cut.goesOnBelow { flashes += 1 }
            }
            .scrollIndicatorsFlash(trigger: flashes)
            // A chat taken up again opens at its question too
            .onAppear { showQuestion(scroll) }
            .onChange(of: chat.question) { showQuestion(scroll) }
            .onChange(of: chat.status) { showQuestion(scroll) }
            // The notice comes after the question, once the write has failed: above a tall one it would stay unseen
            .onChange(of: chat.isNotKept) { _, isNotKept in
                guard isNotKept else { return }
                noticed = chat.question?.id
                scroll.scrollTo(Place.notice, anchor: .top)
            }
            // Under the choices, which can fill the room: the person is told before the change is taken
            .onChange(of: chat.leavesOut) { _, count in
                if count != nil { scroll.scrollTo(Place.leavesOut, anchor: .top) }
            }
            // The keyboard takes its room after the question came into view, and the bar grows with what is written. The
            // note about a choice too many takes room too: there the person is looking at the choices, which stay put
            .onScrollGeometryChange(for: Double.self) { geometry in
                Double(geometry.containerSize.height - geometry.contentInsets.bottom)
            } action: { old, new in
                if focus != nil, chat.problem == nil, chat.leavesOut == nil,
                   EditorChrome.roomShrank(from: old, to: new) { showQuestion(scroll) }
            }
        }
    }

    /// Scrolls to the end of the chat, and no further than the first line of the question asked: one that is taller
    /// than the room, with its picks, is read from its start. The notice that came with the question goes before it.
    private func showQuestion(_ scroll: ScrollViewProxy) {
        let isNoticed = chat.isNotKept && noticed == chat.question?.id
        scroll.scrollTo(isNoticed ? Place.notice : Place.asked, anchor: .top)
    }

    /// How many answers the change would leave out of the CV, and the two ways on.
    private func leavesOut(_ count: Int) -> AnswersLeftOutNotice {
        AnswersLeftOutNotice(count: count, leave: { chat.cancelChange() }, changeAnyway: { chat.changeAnyway() })
    }

    /// The first question of a new chat: the languages a CV can be made in. The one in use is marked when the person
    /// changes it.
    private var languages: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ChatBubble(question: "coach.question.cvLanguage")
            FlowLayout {
                ForEach(chat.languages) { offered in
                    QuickPick(
                        verbatim: name(of: offered.language), flag: offered.flag,
                        isChosen: chat.isChanging && offered == chat.languageInUse
                    ) {
                        chat.pick(offered)
                    }
                    .accessibilityIdentifier("coach.language")
                }
            }
        }
    }

    private func name(of language: ExportLanguage) -> String { LanguageName.alone(language.tag, in: locale) }

    private func asked(_ question: CoachQuestion) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ChatBubble(question: question.words)
            if chat.turns.isEmpty {
                ChatFootnote("coach.footnote", in: .messages)
            }
            switch question.input {
            case .field:
                EmptyView()
            case .yesNo:
                FlowLayout {
                    QuickPick(verbatim: CoachReply.yes.shown, isChosen: chat.given == .yes) { chat.answer(yes: true) }
                        .accessibilityIdentifier("coach.yes")
                    QuickPick(verbatim: CoachReply.no.shown, isChosen: chat.given == .no) { chat.answer(yes: false) }
                        .accessibilityIdentifier("coach.no")
                }
            case .pick(let options):
                FlowLayout {
                    ForEach(options) { option in
                        QuickPick(verbatim: option.text.shown, isChosen: chat.given == .texts([option.text])) {
                            chat.pick(option)
                        }
                    }
                }
            case .picks:
                FlowLayout {
                    ForEach(chat.picks) { pick in
                        QuickPick(verbatim: pick.text.shown, isChosen: pick.isChosen) { chat.toggle(pick) }
                    }
                }
            }
        }
    }

    /// What stands under the chat: that the answers go into the CV as written, why the last one was not taken, and the
    /// bar where the person writes. A question answered with a tap alone has nothing there but a problem.
    @ViewBuilder
    private var answer: some View {
        if let question = chat.question, question.isWritten || chat.problem != nil {
            VStack(alignment: .leading, spacing: Spacing.small) {
                if let problem = chat.problem {
                    FieldNote(problem.words)
                } else {
                    ChatFootnote("coach.footnote", in: .bar)
                }
                switch question.input {
                case .field(let field):
                    bar(question, isReady: chat.canSendText, input: field.input) { chat.sendText() }
                case .picks:
                    bar(question, isReady: chat.canSendPicks || chat.canSendText, input: .sentence) { chat.sendPicks() }
                case .yesNo, .pick:
                    EmptyView()
                }
            }
            .screenColumn(.content)
            .frame(maxWidth: .infinity)
            // A full ground down to the edge of the screen: the messages that pass under the glass of the bar would
            // read as part of what is written in it
            .background(Color.groupedBackground)
        }
    }

    private func bar(
        _ question: CoachQuestion, isReady: Bool, input: FieldInput, send: @escaping () -> Void
    ) -> some View {
        let field = Field(question: question.id, refreshed: refreshed)
        return ChatInputBar(
            question.words, prompt: "coach.answer", text: text, focus: FieldFocus(keyboard: $focus, voiceOver: $spoken),
            as: field, note: chat.problem?.words,
            sending: ChatSending(
                words: "coach.send", isReady: isReady, actionIdentifier: "coach.send", perform: send)
        )
        .fieldInput(input)
        .submitLabel(.send)
        .id(field)
    }

    /// The text as the field hands it over: the return key, which the field takes as a line break, sends the answer. An
    /// answer that was not taken stays in the field, which is made anew without the break and takes the keyboard.
    private var text: Binding<String> {
        Binding {
            chat.text
        } set: { new in
            // Every answer is one line of text, as an interest of the editor is
            switch entries.entry(new, after: chat.text, in: .interest) {
            case .text(let kept):
                chat.text = kept
            case .returnKey:
                returned = chat.question?.id
                chat.sendText()
                refreshed += 1
            }
        }
    }
}
