import PrestoCVPresentation
import SwiftUI

/// The coach's chat (#719): one question at a time, with the answers given above it. A new chat asks for the language
/// of the CV with a tap and, when that is not the app's, for the language of the questions (#968), then opens the
/// search of the person's trade (`TradeSearchView`). An open question, a number or a year is answered in the bar under
/// the chat, which brings the keyboard; yes or no and a single choice are answered with a tap; several choices are sent
/// with the bar's button, where the person can add their own words. Skip passes any question. A tap on an answer opens
/// its question again, to change it: Cancel takes the place of Skip, and a change that does something to other answers
/// says so first, in a notice under the question. The languages and the trade, above the answers, are changed the same
/// way, the trade in the search. The X closes the chat at once, since every answer given is kept, and the next chat
/// goes on from there. The view model decides the questions and what an answer may be; the shell opens the CV once the
/// last one is settled.
///
/// The whole chat is in the language of its questions, its bar and its notices too, for VoiceOver as for the eye
/// (`wordsLanguage`); only the two questions on the languages stay in the app's.
struct CoachChatView: View {
    @Bindable var chat: CoachChatViewModel
    let close: () -> Void
    /// The app's own, not that of the chat (`chatLocale`).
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
    /// what a change does to the other answers.
    private enum Place: Hashable {
        case notice
        case asked
        case change
    }

    /// The tag of the language of the chat; nil when it is the app's own.
    private var chatLanguage: String? {
        chat.questionsLanguage == chat.appLanguage ? nil : chat.questionsLanguage.tag
    }

    private var chatLocale: Locale { chatLanguage.map(Locale.init(identifier:)) ?? locale }

    var body: some View {
        NavigationStack {
            page
                .sheetTitleBar(
                    Text(verbatim: title.words(in: chatLocale)), button: .closeMark, words: "coach.close",
                    actionIdentifier: "coach.close", action: close
                )
                .changingBarTitle(Text(title, spokenIn: chatLanguage))
                .toolbar {
                    if chat.status == .asking || chat.isChanging {
                        ToolbarItem(placement: .primaryAction) {
                            if chat.isChanging {
                                Button { chat.cancelChange() } label: {
                                    Text("coach.change.cancel", spokenIn: chatLanguage)
                                }
                                .accessibilityIdentifier("coach.change.cancel")
                            } else {
                                Button { chat.skip() } label: {
                                    Text("coach.skip", spokenIn: chatLanguage)
                                }
                                .accessibilityIdentifier("coach.skip")
                            }
                        }
                    }
                }
        }
        .task { await chat.load() }
        .onChange(of: fieldAsked, initial: true) { _, field in focus = field }
        .announce(chat.question) { $0.words(in: chatLocale) }
        .announce(chat.problem) { $0.words }
        .announce(chat.warning, sentences: { _ in
            chat.notice.map { $0.sentences(in: chatLocale) + ($0.rewriting(in: chatLocale).map { [$0] } ?? []) } ?? []
        }, told: { _ in })
        .announce(chat.isNotKept ? true : nil) { _ in "coach.notKept" }
        .wordsLanguage(chatLanguage, app: locale)
        // In the app's language, as the two questions are
        .announce(chat.status == .choosingLanguage ? true : nil) { _ in "coach.question.cvLanguage" }
        .announce(chat.status == .choosingQuestionsLanguage ? true : nil) { _ in "coach.question.questionsLanguage" }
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

    private var title: LocalizedStringResource {
        if chat.isChanging { return "coach.change.title" }
        return switch chat.status {
        case .asking: "coach.progress \(chat.position) \(chat.total)"
        case .choosingTrade: "coach.question.ownTrade"
        case .loading, .unreadable, .choosingLanguage, .choosingQuestionsLanguage, .finishing, .finished, .notMade:
            "coach.title"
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
                TradeSearchView(
                    search: trades, cvLanguage: chat.language.tag, leavesOut: chat.notice.map { changeNotice($0) },
                    warning: chat.warning)
            }
        case .choosingLanguage, .choosingQuestionsLanguage, .asking:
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
                    start
                    ForEach(chat.turns) { turn in
                        answered(turn)
                    }
                    // Beside the question, where the chat stands: above the answers it would be out of sight
                    if chat.isNotKept {
                        InlineNotice(tone: Tone.caution, actions: []) { WholeWordsText("coach.notKept") }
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
                    if chat.status == .choosingQuestionsLanguage {
                        questionsLanguages
                            .padding(.top, Spacing.small)
                            .id(Place.asked)
                    }
                    if let notice = chat.notice {
                        changeNotice(notice)
                            .id(Place.change)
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
            .onChange(of: chat.warning) { _, warning in
                if warning != nil { scroll.scrollTo(Place.change, anchor: .top) }
            }
            // The keyboard takes its room after the question came into view, and the bar grows with what is written.
            // The note about a choice too many takes room too: there the person is looking at the choices, which stay
            // put
            .onScrollGeometryChange(for: Double.self) { geometry in
                Double(geometry.containerSize.height - geometry.contentInsets.bottom)
            } action: { old, new in
                if focus != nil, chat.problem == nil, chat.warning == nil,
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

    /// What the change does to the other answers, and the two ways on.
    private func changeNotice(_ notice: CoachChangeNotice) -> CoachChangeNoticeView {
        CoachChangeNoticeView(
            notice: notice, leave: { chat.cancelChange() }, changeAnyway: { chat.changeAnyway() })
    }

    /// The languages and the trade picked, above the answers.
    @ViewBuilder
    private var start: some View {
        if chat.showsLanguage {
            Group {
                ChatBubble(question: "coach.question.cvLanguage")
                ChatBubble(answer: name(of: chat.language), hint: "coach.change.hint") { chat.changeLanguage() }
            }
            .wordsLanguage(nil, app: locale)
        }
        if chat.showsQuestionsLanguage {
            Group {
                ChatBubble(question: "coach.question.questionsLanguage")
                ChatBubble(answer: name(of: chat.questionsLanguage), hint: "coach.change.hint") {
                    chat.changeQuestionsLanguage()
                }
            }
            .wordsLanguage(nil, app: locale)
        }
        // Not as the search's title asks it: with no trade picked, that is the question on the role too
        if let trade = chat.trade {
            ChatBubble(question: "coach.trades.search")
            ChatBubble(
                answer: trade.shown(in: chatLocale), language: language(of: [trade]), hint: "coach.change.hint"
            ) {
                chat.changeTrade()
            }
        }
        if chat.showsLanguage || chat.trade != nil {
            WholeWordsText("coach.change.howTo")
                .footerTextStyle()
        }
    }

    @ViewBuilder
    private func answered(_ turn: CoachTurn) -> some View {
        ChatBubble(question: turn.question.words(in: chatLocale))
        if turn.id == chat.turns.first?.id {
            ChatFootnote(chat.footnote.words(in: chatLocale), in: .messages)
        }
        switch turn.reply {
        case .skipped:
            ChatBubble(skipped: "coach.skipped", hint: "coach.change.hint") { chat.change(turn) }
        case .yes, .no:
            ChatBubble(answer: turn.reply.shown(in: chatLocale), hint: "coach.change.hint") { chat.change(turn) }
        case .texts(let texts):
            ChatBubble(
                answer: turn.reply.shown(in: chatLocale), language: turn.leftIn?.tag ?? language(of: texts),
                mark: turn.leftIn.map { rewriteMark(name(ofTheOne: $0)) }, hint: "coach.change.hint"
            ) {
                chat.change(turn)
            }
        }
    }

    /// The language VoiceOver reads the texts of an answer in: that of the CV for words written or for the name of a
    /// trade, that of the chat for the options of the catalog.
    private func language(of texts: [CoachText]) -> String? {
        let areWords = texts.allSatisfy { if case .words = $0 { true } else { false } }
        return areWords ? chat.language.tag : nil
    }

    private func rewriteMark(_ language: String) -> LocalizedStringResource { "coach.change.rewrite \(language)" }

    /// The name of a language inside a sentence of the chat.
    private func name(ofTheOne language: ExportLanguage) -> String {
        LanguageName.inSentence(language.tag, in: chatLocale)
    }

    /// The second question, when the CV is not in the app's language: the CV's language or the app's. In the app's, as
    /// the first.
    private var questionsLanguages: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ChatBubble(question: "coach.question.questionsLanguage")
            WholeWordsText(alwaysAnswer(in: LanguageName.inSentence(chat.language.tag, in: locale)))
                .footerTextStyle()
            FlowLayout {
                ForEach(chat.questionsLanguages) { offered in
                    QuickPick(
                        verbatim: name(of: offered.language), flag: offered.flag,
                        isChosen: chat.isChanging && offered == chat.questionsLanguageInUse
                    ) {
                        chat.pickForQuestions(offered)
                    }
                    .accessibilityIdentifier("coach.questionsLanguage")
                }
            }
        }
        .wordsLanguage(nil, app: locale)
    }

    private func alwaysAnswer(in language: String) -> LocalizedStringResource {
        "coach.questionsLanguage.always \(language)"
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
                        isChosen: offered == chat.markedLanguage
                    ) {
                        chat.pick(offered)
                    }
                    .accessibilityIdentifier("coach.language")
                }
            }
        }
        .wordsLanguage(nil, app: locale)
    }

    /// The name of a language as an answer to the two questions on the languages, in the app's own.
    private func name(of language: ExportLanguage) -> String { LanguageName.alone(language.tag, in: locale) }

    private func asked(_ question: CoachQuestion) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ChatBubble(question: question.words(in: chatLocale))
            if chat.turns.isEmpty || chat.questionFootnote != chat.footnote {
                ChatFootnote(chat.questionFootnote.words(in: chatLocale), in: .messages)
            }
            switch question.input {
            case .field:
                EmptyView()
            case .yesNo:
                FlowLayout {
                    QuickPick(verbatim: CoachReply.yes.shown(in: chatLocale), isChosen: chat.given == .yes) {
                        chat.answer(yes: true)
                    }
                    .accessibilityIdentifier("coach.yes")
                    QuickPick(verbatim: CoachReply.no.shown(in: chatLocale), isChosen: chat.given == .no) {
                        chat.answer(yes: false)
                    }
                    .accessibilityIdentifier("coach.no")
                }
            case .pick(let options):
                FlowLayout {
                    ForEach(options) { option in
                        QuickPick(
                            verbatim: option.text.shown(in: chatLocale), isChosen: chat.given == .texts([option.text])
                        ) {
                            chat.pick(option)
                        }
                        .environment(\.wordsLanguage, language(of: [option.text]) ?? chatLanguage)
                    }
                }
            case .picks:
                FlowLayout {
                    ForEach(chat.picks) { pick in
                        QuickPick(verbatim: pick.text.shown(in: chatLocale), isChosen: pick.isChosen) {
                            chat.toggle(pick)
                        }
                        .environment(\.wordsLanguage, language(of: [pick.text]) ?? chatLanguage)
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
                    ChatFootnote(chat.questionFootnote.words(in: chatLocale), in: .bar)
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
            question.words(in: chatLocale), prompt: "coach.answer", text: text,
            focus: FieldFocus(keyboard: $focus, voiceOver: $spoken), as: field, note: chat.problem?.words,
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
