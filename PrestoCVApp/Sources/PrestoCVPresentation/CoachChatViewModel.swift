import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts
internal import TradeCVs
internal import TradeCoach

/// Where the chat is.
public enum CoachChatStatus: Hashable, Sendable {
    /// The session kept is being read.
    case loading
    /// The session kept cannot be read: the person can start again.
    case unreadable
    /// The chat waits for the language of the CV (`CoachChatViewModel.languages`): a new one, or one whose language is
    /// changed.
    case choosingLanguage
    /// The chat waits for the language of its questions (`CoachChatViewModel.questionsLanguages`), once the CV's is not
    /// the app's own.
    case choosingQuestionsLanguage
    /// The chat waits for the person's trade (`CoachChatViewModel.trades`): a new one, or one whose trade is changed.
    case choosingTrade
    /// A question waits for its answer.
    case asking
    /// Every question is settled and the CV is being made.
    case finishing
    /// The CV is ready (`CoachChatViewModel.result`).
    case finished
    /// No CV could be made of the answers, which stay kept.
    case notMade
}

/// One item of a multiple pick as the chat shows it: an option, or words the person added.
public struct CoachPick: Hashable, Sendable, Identifiable {
    public let id: Int
    public let text: CoachText
    public let isChosen: Bool
}

/// The coach's chat (#719): the questions answered, the one asked and what the person is writing. A new chat asks for
/// the language of the CV (#968), then for the person's trade (#718), which it skips where the bank has no trade to
/// search in that language; one left halfway goes on from its question. It asks one question at a time and sends each
/// answer to the session, which decides the path and what an answer may be; every answer taken is kept at once, so
/// closing the chat loses none. An answer given can be changed (`change(_:)`): the others stay, and the chat goes back
/// to the question it was at, with what was half written there. So can the trade (`changeTrade()`), which goes back to
/// the search, and the language (`changeLanguage()`). A CV in another language than the app's asks which of the two the
/// questions are in, and the whole chat follows it. It holds no words of its own (R13). Once no question is left it
/// makes the CV, which the shell opens in the editor.
@MainActor
@Observable
public final class CoachChatViewModel {
    public private(set) var status: CoachChatStatus = .loading
    /// The languages the CV can be made in, as the question offers them.
    public let languages: [CoachLanguage]
    /// The language of the CV the chat makes: that of the session once there is one.
    public private(set) var language: ExportLanguage
    /// Whether the language of the CV is a question of the chat: with one language there is nothing to choose.
    public var asksLanguage: Bool { languages.count > 1 }
    /// Whether the language of the CV stands answered above the chat.
    public var showsLanguage: Bool { asksLanguage && (trade != nil || status == .choosingQuestionsLanguage) }
    /// The language marked among those of the CV when the question is asked again: the one in use or, while a change
    /// waits for the person's word, the one they tapped.
    public var markedLanguage: CoachLanguage? {
        guard isChanging || hasPickedLanguage else { return nil }
        guard let tapped = notice?.language else { return languageInUse }
        return languages.first { $0.language == tapped } ?? languageInUse
    }
    /// The language of the app, which the two questions on the languages are always in.
    public let appLanguage: ExportLanguage
    /// The language the chat is in: its questions, its buttons and its notices.
    public private(set) var questionsLanguage: ExportLanguage
    /// The languages the questions can be in, the CV's first, then the app's.
    public var questionsLanguages: [CoachLanguage] {
        guard language.primary != appLanguage.primary else { return [] }
        return [language, appLanguage].compactMap(offered)
    }
    /// Whether the language of the questions is a question of the chat: with a CV in the app's language there is
    /// nothing to choose.
    public var asksQuestionsLanguage: Bool { questionsLanguages.count > 1 }
    /// Whether that question stands answered above the chat.
    public var showsQuestionsLanguage: Bool {
        asksQuestionsLanguage && trade != nil && (status != .choosingQuestionsLanguage || isChanging)
    }
    /// The language of the questions among those offered.
    public var questionsLanguageInUse: CoachLanguage? { offered(questionsLanguage) }
    /// What the chat says of the answers written.
    public var footnote: CoachFootnote {
        questionsLanguage.primary == language.primary ? .asWritten : .write(in: language)
    }
    /// What it says over the question asked: that on the job names the trade a change of language left.
    public var questionFootnote: CoachFootnote {
        guard question?.id == String(describing: QuestionID.roleForm), !isChanging, let leftJob else { return footnote }
        return .writeJob(chosen: leftJob.name, in: language)
    }
    /// The search of the person's trade, while a new chat waits for it or the person changes the one they picked.
    public private(set) var trades: TradeSearchViewModel?
    /// The trade the questions are for, which stands above them and can be changed (`changeTrade()`): its name, or that
    /// it is not in the list. Nil while no question was asked.
    public private(set) var trade: CoachText?
    /// Whether the trade stands above the answers: where the CV's language has trades to search, since a tap on it is
    /// the way there, or once the person picked or refused one in a search. Elsewhere nobody searched anything. It is
    /// decided at each question, and once more when a chat taken up again has read its trades, so that nothing moves
    /// over the question the person is at.
    public private(set) var showsTrade = false
    /// The questions answered or skipped, in order.
    public private(set) var turns: [CoachTurn] = []
    /// The question asked, nil while none is.
    public private(set) var question: CoachQuestion?
    /// The place of the question asked, from 1, and how many there are with the answers given so far.
    public private(set) var position = 0
    public private(set) var total = 0
    /// Why the last answer was not taken, until the person changes it.
    public private(set) var problem: CoachProblem?
    /// Whether an answer could not be kept: closing the chat would lose the answers given since.
    public private(set) var isNotKept = false
    /// The items of a multiple pick, the question's options first, then the person's own words.
    public private(set) var picks: [CoachPick] = []
    /// Whether the person is changing an answer: the question asked is one already answered or skipped, opened again,
    /// the trade is searched again or the language is asked again.
    public private(set) var isChanging = false
    /// Whether the chat shows how far it is: at every question of its own, and at the language asked again from one.
    /// A new chat asks for the language before it knows how many questions there are.
    public var showsProgress: Bool { status == .asking || (isChoosingALanguage && pending != nil) }
    /// The answer being changed, for a yes or no or a single choice to show the one given; nil while none is.
    public private(set) var given: CoachReply?
    /// What the change does to the answers already given. The change waits for the person's word: `changeAnyway()` or
    /// `cancelChange()`. Nil while none waits.
    public private(set) var notice: CoachChangeNotice?
    /// How many answers the change would leave out of the CV; nil when it leaves none.
    var leavesOut: Int? { notice.flatMap { $0.leavesOut > 0 ? $0.leavesOut : nil } }
    /// Which of the chat's notices that is, so that another change that says the same is said again.
    public var warning: Int? { notice == nil ? nil : warnings }
    private var warnings = 0

    /// What the bar's field holds.
    public var text = "" {
        didSet {
            if text != oldValue { answerEdited() }
        }
    }

    /// Whether the field holds something to send. An answer being changed can be emptied, which leaves the question as
    /// skipped.
    public var canSendText: Bool {
        if isChanging, case .field = question?.input { return true }
        return hasWords
    }

    /// Whether there is a choice of the multiple pick to send: some item chosen, or none in place of the ones given.
    public var canSendPicks: Bool { isChanging || picks.contains(where: \.isChosen) }

    private var hasWords: Bool { text.contains { !$0.isWhitespace } }

    /// The CV of a finished chat, for the shell to open.
    @ObservationIgnored private(set) var result: CVDraft?

    @ObservationIgnored private let coach: any CoachInterviewing
    @ObservationIgnored private let makeTrades: @MainActor (ExportLanguage) -> any TradeFinding
    @ObservationIgnored private let words: @Sendable (String, ExportLanguage) -> String
    @ObservationIgnored private let ready: @MainActor () async -> Void
    /// The search over the trades of the CV's language, made when it is first needed.
    @ObservationIgnored private var finder: (any TradeFinding)?
    private var pending: PendingCoachSession?
    /// The trade a change of language left, since the new language does not have it: a change to one that does finds it
    /// again.
    private var leftJob: LeftJob?
    /// Whether the person picked the language of a new chat's CV.
    private var hasPickedLanguage = false
    /// The refresh of the ready lines that a start of the chat asks for.
    @ObservationIgnored let lines: CoachLinesRefresh
    /// The options and the maximum of the multiple pick asked.
    @ObservationIgnored private var options: [Choice] = []
    @ObservationIgnored private var mostPicks: Int?
    /// The only name of the trade, while the question asked is what the job is called and its field starts from it.
    @ObservationIgnored private var onlyName: String?
    /// What the person had not sent in each question left to change an answer, by question, until it is asked again: a
    /// change can open a second question before the chat is back at the first.
    @ObservationIgnored private var unsent: [String: Unsent] = [:]
    /// The texts taken up again in the question asked that were half written in another language than the CV's.
    @ObservationIgnored private var leftUnsent: [String: DocumentLanguage] = [:]
    /// The session with the change that waits for the person's word (`notice`).
    @ObservationIgnored private var proposed: PendingCoachSession?
    /// Looks for the trade in the bank of the language just picked, until the person does something else.
    @ObservationIgnored private(set) var translating: Task<Void, Never>?
    /// Reads the trades of a new chat while a language is asked, so that where there are none the search never shows,
    /// not even for a moment; and those of a chat with no trade taken up again, for `showsTrade`.
    @ObservationIgnored private(set) var reading: Task<Void, Never>?
    /// Whether each language has trades to search, once its bank was read. One that cannot be read may have some.
    @ObservationIgnored private var hasTrades: [ExportLanguage: Bool] = [:]
    /// Whether the person picked a trade in a search, or went on from it without one.
    @ObservationIgnored private var hasSearched = false
    /// Looks whether there are trades to change to, until the person does something else.
    @ObservationIgnored private(set) var looking: Task<Void, Never>?
    /// The writes asked for, each after the one before.
    @ObservationIgnored private var writes: Task<Void, Never>?

    /// A trade of the list, or the words the person went on with in place of one, with no id.
    private struct LeftJob {
        let trade: String?
        let name: String
    }

    /// What was written and chosen in a question, and not sent, with the language of each text.
    private struct Unsent {
        let text: String
        let picks: [CoachPick]
        let written: [String: DocumentLanguage]
    }

    /// - Parameters:
    ///   - language: The app's language, which a new chat and its CV are in until the person picks others.
    ///   - languages: The languages the person can pick; with fewer than two the chat does not ask.
    ///   - makeTrades: Makes the search over the trades a CV in a language is offered, which a chat gone on with
    ///     never needs.
    ///   - words: The words for a key of the catalog in a language: an option picked is kept in the chat's, and goes
    ///     into the CV in the CV's.
    ///   - ready: What to wait for before the session kept is read: the answers and the CV another chat may still
    /// store.
    public init(
        coach: any CoachInterviewing, language: ExportLanguage, languages: [CoachLanguage],
        makeTrades: @escaping @MainActor (ExportLanguage) -> any TradeFinding,
        words: @escaping @Sendable (String, ExportLanguage) -> String,
        ready: @escaping @MainActor () async -> Void
    ) {
        self.coach = coach
        lines = CoachLinesRefresh(coach: coach)
        self.language = language
        appLanguage = language
        questionsLanguage = language
        self.languages = languages
        self.makeTrades = makeTrades
        self.words = words
        self.ready = ready
    }

    // MARK: What the person does

    /// Reads the session kept and asks its first open question, or starts a new chat when nothing was answered. The
    /// view calls it from its `.task`; once the chat has started it does nothing.
    public func load() async {
        guard !hasStarted else { return }
        status = .loading
        await ready()
        do {
            let begun = try await coach.begin(words: optionWords)
            guard !hasStarted else { return }
            if let begun, !begun.session.history.isEmpty { goOn(with: begun) } else { start() }
        } catch {
            guard !hasStarted else { return }
            status = .unreadable
        }
    }

    /// Starts a new chat, when the session kept could not be read.
    public func startAgain() {
        guard status == .unreadable else { return }
        start()
    }

    /// Takes up the session kept. Its questions never wait for the trades.
    private func goOn(with kept: PendingCoachSession) {
        show(kept)
        if kept.session.script.trade == nil { readTrades() }
        refreshLines(market: kept.market)
    }

    private var hasStarted: Bool { pending != nil || trades != nil || isChoosingALanguage }

    private var isChoosingALanguage: Bool { status == .choosingLanguage || status == .choosingQuestionsLanguage }

    /// The first question of a new chat: the language of the CV, or the trade when there is no language to choose.
    private func start() {
        guard asksLanguage else { return chooseTrade() }
        status = .choosingLanguage
        readTrades()
    }

    /// Sends the words of the field; in a multiple pick it adds them to the items, chosen. With nothing written it does
    /// nothing: leaving a question empty is what "Salta" is for.
    public func sendText() {
        guard canSendText else { return }
        switch question?.input {
        case .field: send(.answer(written))
        case .picks: if hasWords { addOwnWords() }
        case .yesNo, .pick, nil: break
        }
    }

    /// What the field holds, as the question takes it: the trade's only name sent as it is stays the trade's, and any
    /// other words are the person's own.
    private var written: Answer {
        guard let onlyName else { return .text(text) }
        return Self.trimmed(text) == onlyName ? .choice(options[0]) : .ownWords(text)
    }

    public func answer(yes: Bool) {
        guard question?.input == .yesNo else { return }
        send(.answer(yes ? .yes : .no))
    }

    public func pick(_ option: CoachOption) {
        guard case .pick = question?.input, options.indices.contains(option.id) else { return }
        send(.answer(.choice(options[option.id])))
    }

    /// Chooses an item of a multiple pick, or takes it back. One over the most the question takes is not chosen.
    public func toggle(_ pick: CoachPick) {
        guard let index = picks.firstIndex(where: { $0.id == pick.id }) else { return }
        let chosen = !picks[index].isChosen
        if chosen, isFull() { return }
        answerEdited()
        picks[index] = CoachPick(id: pick.id, text: picks[index].text, isChosen: chosen)
    }

    /// Sends the items chosen, and with them the words still in the field.
    public func sendPicks() {
        guard question?.input == .picks else { return }
        if hasWords {
            addOwnWords()
            if problem != nil { return }
        }
        guard canSendPicks else { return }
        send(.answer(.picks(picks.filter(\.isChosen).map { item in
            options.indices.contains(item.id)
                ? .option(options[item.id], label: shown(item.text)) : .ownWords(shown(item.text))
        })))
    }

    /// "Salta": leaves the question empty. While an answer is changed it does nothing: the way out is `cancelChange()`.
    public func skip() {
        guard !isChanging else { return }
        send(.skip)
    }

    // MARK: Changing an answer

    /// Opens the question of a turn again, with the answer given. What is half written in the question asked waits for
    /// it. Another change that was open is left as `cancelChange()` leaves it.
    /// The answer being changed already stays open, with what is written in it.
    public func change(_ turn: CoachTurn) {
        leaveTheLanguage()
        guard status == .asking, let pending, !(isChanging && turn.id == question?.id) else { return }
        let ids = pending.session.history.map(\.question.id)
        guard let id = ids.first(where: { String(describing: $0) == turn.id }) else { return }
        if !isChanging { putAside(in: pending) }
        apply(.edit(id), to: pending)
    }

    /// Opens the search again, to change the trade. Another change that was open is left as `cancelChange()` leaves it,
    /// and what is half written in the question asked waits for it. The CV's language may have no trade to search, also
    /// for a trade kept from before: the chat then stays, and opens the answer on the person's job.
    public func changeTrade() {
        leaveTheLanguage()
        guard status == .asking, let pending else { return }
        if pending.session.script.trade != nil, hasTrades[language] == true { return searchAnotherTrade() }
        let finder = finderInUse()
        looking?.cancel()
        looking = Task { [weak self] in
            let found = await finder.find(nil)
            guard let self, !Task.isCancelled else { return }
            learn(found)
            if found == .nothingToSearch { changeTheJob() } else { searchAnotherTrade() }
        }
    }

    private func searchAnotherTrade() {
        guard leaveTheQuestion() else { return }
        chooseTrade()
    }

    /// Opens the person's job, written or picked among the names of their trade. One not answered yet is asked in its
    /// turn.
    private func changeTheJob() {
        let job = turns.first { $0.id == String(describing: QuestionID.roleForm) }
        if let job { change(job) } else { cancelChange() }
    }

    /// Asks for the language of the CV again (#968), as `changeTrade()` does for the trade. A new chat goes back to it
    /// from the language of the questions.
    public func changeLanguage() {
        guard asksLanguage else { return }
        if status == .choosingQuestionsLanguage {
            guard pending != nil else {
                status = .choosingLanguage
                return
            }
            leaveTheLanguage()
        }
        guard leaveTheQuestion() else { return }
        status = .choosingLanguage
    }

    /// Asks for the language of the questions again.
    public func changeQuestionsLanguage() {
        guard asksQuestionsLanguage else { return }
        if status == .choosingLanguage { leaveTheLanguage() }
        guard leaveTheQuestion() else { return }
        status = .choosingQuestionsLanguage
    }

    /// Leaves the question asked for one of the chat's own, the trade or the language, and keeps what is half written.
    private func leaveTheQuestion() -> Bool {
        guard status == .asking else { return false }
        cancelChange()
        if let pending { putAside(in: pending) }
        question = nil
        answerEdited()
        isChanging = true
        return true
    }

    /// The answers stand above a language asked again too: a tap on one leaves the language as it was.
    private func leaveTheLanguage() {
        if isChoosingALanguage, let pending { show(pending) }
    }

    /// "Annulla": leaves the answer, the trade or the language as it was, and goes back to the question the chat was
    /// at.
    public func cancelChange() {
        guard isChanging, let pending else { return }
        if status == .asking { apply(.cancelEdit, to: pending) } else { show(pending) }
    }

    /// Takes the change that does something to other answers (`notice`), once the person was told.
    public func changeAnyway() {
        guard let proposed else { return }
        if status == .asking { take(proposed) } else { takeOver(proposed) }
    }

    /// Makes the CV again, when it could not be made.
    public func makeAgain() {
        guard status == .notMade, let pending else { return }
        show(pending)
    }

    // MARK: For the shell

    /// The CV this chat made may be stored: its session is then kept no longer.
    func cvStored() {
        guard let id = pending?.seed else { return }
        write { [coach, optionWords] in await coach.cvStored(id, words: optionWords) }
    }

    /// The app came to the front, or left it: the ready lines are asked for only while it is there.
    func sceneChanged(isActive: Bool) { lines.sceneChanged(isActive: isActive) }

    /// The chat left the screen: it asks for no ready line any more.
    func closed() { lines.end() }

    /// Waits until every answer given so far was kept, or could not be.
    func settled() async { await writes?.value }

    // MARK: The language

    /// The first tap goes on to the language of the questions when it is one of two, else to the trade. Over questions
    /// already started it changes the language of their CV, once the person was told what the change does to their
    /// answers; the same language changes nothing.
    public func pick(_ picked: CoachLanguage) {
        guard status == .choosingLanguage else { return }
        guard let pending else {
            hasPickedLanguage = true
            use(picked.language)
            questionsLanguage = appLanguage
            guard asksQuestionsLanguage else { return chooseTrade() }
            status = .choosingQuestionsLanguage
            return readTrades()
        }
        if picked == languageInUse { return cancelChange() }
        answerEdited()
        let trade = pending.session.script.trade?.trade ?? leftJob?.trade
        let finder = makeTrades(picked.language)
        translating = Task { [weak self] in
            let start = await Self.start(of: trade, in: finder)
            let found = await finder.find(nil)
            guard let self, !Task.isCancelled else { return }
            hasTrades[picked.language] = found != .nothingToSearch
            let next = coach.changing(
                pending, to: start, language: picked.language.language,
                questions: questions(over: picked.language).language)
            propose(next, over: pending)
        }
    }

    /// The first tap goes on to the trade. Over questions already started it asks them in the language picked.
    public func pickForQuestions(_ picked: CoachLanguage) {
        guard status == .choosingQuestionsLanguage else { return }
        guard let pending else {
            questionsLanguage = picked.language
            return chooseTrade()
        }
        guard picked != questionsLanguageInUse else { return show(pending) }
        let next = coach.asking(pending, in: picked.language.language)
        if !next.session.history.isEmpty { keep(next) }
        show(next)
    }

    /// The language the questions go on in once the CV is in `next`: theirs, while it is one of the two to choose from,
    /// else the app's.
    private func questions(over next: ExportLanguage) -> ExportLanguage {
        next.primary != appLanguage.primary && questionsLanguage.primary == next.primary ? next : appLanguage
    }

    /// The trade of the questions in the bank of another language. One that bank does not have goes on in the person's
    /// own words: neither its name nor what the search had typed is offered to them, since both are in the language
    /// they leave.
    private static func start(of trade: String?, in finder: any TradeFinding) async -> CoachStart {
        guard let trade, let found = await finder.trade(trade) else { return .noTrade(searchedFor: "") }
        return .trade(found)
    }

    /// The language of the CV among those offered. A chat taken up again can hold a variety the app no longer runs in,
    /// "pt-PT" where "pt" is offered: it is the same language.
    public var languageInUse: CoachLanguage? { offered(language) }

    private func offered(_ language: ExportLanguage) -> CoachLanguage? {
        languages.first { $0.language == language } ?? languages.first { $0.language.primary == language.primary }
    }

    /// The trades searched are those of the CV's language.
    private func use(_ next: ExportLanguage) {
        if next != language {
            finder = nil
            reading?.cancel()
        }
        language = next
    }

    // MARK: The trade

    private func chooseTrade() {
        // Where there is no trade too: a refresh brings a language its first ones
        refreshLines(market: nil)
        if pending == nil, hasTrades[language] == false { return begin(from: .noTrade(searchedFor: "")) }
        let searched = language
        trades = TradeSearchViewModel(
            trades: finderInUse(), takesOwnWords: footnote == .asWritten,
            start: { [weak self] start in self?.choose(start) }, edited: { [weak self] in self?.answerEdited() },
            foundNoTrades: { [weak self] typed in self?.leaveTheSearch(of: searched, typed: typed) })
        status = .choosingTrade
    }

    private func finderInUse() -> any TradeFinding {
        let finder = finder ?? makeTrades(language)
        self.finder = finder
        return finder
    }

    /// The search open found that its language has no trade. A new chat starts its questions, as with "Il mio mestiere
    /// non c'è"; one whose trade is changed opens the person's job.
    private func leaveTheSearch(of searched: ExportLanguage, typed: String) {
        guard status == .choosingTrade, searched == language else { return }
        learn(.nothingToSearch)
        guard pending != nil else { return begin(from: .noTrade(searchedFor: typed)) }
        cancelChange()
        changeTheJob()
    }

    private func learn(_ found: TradesFound) { hasTrades[language] = found != .nothingToSearch }

    private func readTrades() {
        let finder = finderInUse()
        reading?.cancel()
        reading = Task { [weak self] in
            let found = await finder.find(nil)
            guard let self, !Task.isCancelled else { return }
            learn(found)
            decideOnTheTrade()
        }
    }

    private func refreshLines(market: Market?) {
        lines.begin(in: language, market: market) { [weak self] in await self?.readTheTradesAgain() }
    }

    /// The bank may have other trades after a refresh. Those shown stay as they are, so that no row moves under a
    /// finger: the next search finds the new ones, and the next question says whether there is a search to go to. A
    /// chat with a trade that never read the bank does not read it now: `changeTrade()` looks.
    private func readTheTradesAgain() async {
        let refreshed = language
        guard let finder = pending?.session.script.trade == nil ? finderInUse() : finder else {
            hasTrades[refreshed] = nil
            return
        }
        await finder.readAgain()
        guard pending != nil else { return }
        let found = await finder.find(nil)
        if refreshed == language { learn(found) }
    }

    private func decideOnTheTrade() {
        showsTrade = trade != nil && (hasSearched || hasTrades[language] == true)
    }

    private func begin(from start: CoachStart) {
        show(coach.begin(from: start, language: language.language, questions: questionsLanguage.language))
    }

    /// The first tap starts the questions: a second one finds them started. Over questions already started it changes
    /// their trade, once the person was told how many answers the change leaves out; the same trade changes nothing.
    private func choose(_ start: CoachStart) {
        guard status == .choosingTrade else { return }
        if case .trade = start { hasTrades[language] = true }
        guard let pending else {
            hasSearched = true
            return begin(from: start)
        }
        if Self.isTheTrade(start, of: pending.session.script) {
            hasSearched = true
            return cancelChange()
        }
        let next = coach.changing(
            pending, to: start, language: language.language, questions: questionsLanguage.language)
        propose(next, over: pending)
    }

    /// Takes the questions of another trade or language, or tells first what they do to the answers. A change of
    /// language does not tell a name picked for the job as left out, the trade's or that of who lacks a qualification
    /// it needs, when the job is asked again: among the names the trade has in the new language, or in words under a
    /// line that says the name before (`questionFootnote`).
    private func propose(_ next: PendingCoachSession, over pending: PendingCoachSession) {
        let changesLanguage = next.language != pending.language
        let asksTheJob = changesLanguage && next.session.answer(for: .roleForm) == nil
        let left = pending.session.history.count {
            guard case .answered(let answer) = $0.outcome,
                  next.session.answer(for: $0.question.id) == nil else { return false }
            if asksTheJob, [.roleForm, .roleWithout].contains($0.question.id), case .choice = answer { return false }
            return true
        }
        let staying = changesLanguage ? Self.staying(in: next) : []
        guard left == 0, staying.isEmpty else { return tell(next, leavesOut: left, staying: staying) }
        takeOver(next)
    }

    /// The answers of `session` left in another language than its CV's, the language of the most first.
    private static func staying(in session: PendingCoachSession) -> [CoachChangeNotice.Left] {
        Dictionary(grouping: session.answersLeft.values, by: { $0 })
            .map { CoachChangeNotice.Left(language: ExportLanguage(language: $0.key), count: $0.value.count) }
            .sorted { ($1.count, $0.language.tag) < ($0.count, $1.language.tag) }
    }

    /// Whether `start` gives the questions the chat already asks. A session taken up again knows its trade by its id,
    /// and "Il mio mestiere non c'è" keeps the words searched before.
    private static func isTheTrade(_ start: CoachStart, of script: Script) -> Bool {
        switch start {
        case .trade(let trade):
            return script.trade?.trade == trade.trade
        case .noTrade(let words):
            let searched = Script.searched(words)
            return script.trade == nil && (searched.isEmpty || searched == script.searchedFor)
        }
    }

    /// Goes on over the questions of the new trade or language. What was half written for the role was for the trade
    /// before, or in the language before. With no question answered nothing is kept yet, as in a new chat. A CV in
    /// another language than the app's then asks for the language of its questions.
    private func takeOver(_ next: PendingCoachSession) {
        let before = pending
        let changesLanguage = next.language != before?.language
        if changesLanguage || before.map({ !next.session.script.isOfTheSameTrade(as: $0.session.script) }) == true {
            unsent[String(describing: QuestionID.roleForm)] = nil
            unsent[String(describing: QuestionID.roleWithout)] = nil
        }
        if !changesLanguage { hasSearched = true }
        // A trade changed by the person is the one they want: only a change of language can leave one
        leftJob = changesLanguage && next.session.script.trade == nil
            ? before.flatMap { Self.job(of: $0.session.script) } ?? leftJob : nil
        if !next.session.history.isEmpty { keep(next) }
        show(next)
        if changesLanguage { refreshLines(market: next.market) }
        if changesLanguage, asksQuestionsLanguage, status == .asking {
            _ = leaveTheQuestion()
            isChanging = false
            status = .choosingQuestionsLanguage
        }
    }

    /// The trade a script is for, or the words that stood for one.
    private static func job(of script: Script) -> LeftJob? {
        if let trade = script.trade { return LeftJob(trade: trade.trade, name: trade.names.shown) }
        return script.searchedFor.isEmpty ? nil : LeftJob(trade: nil, name: script.searchedFor)
    }

    // MARK: The session

    private func send(_ event: CoachSession.Event) {
        guard status == .asking, let pending else { return }
        do {
            let next = try coach.applying(event, to: knowingWhatIsLeft(pending))
            let left = Self.answers(of: pending, leftOutBy: next)
            guard left == 0 else {
                problem = nil
                return tell(next, leavesOut: left, staying: [])
            }
            take(next)
        } catch {
            problem = if case .invalid(let reason) = error { CoachProblem(reason) } else { .notTaken }
        }
    }

    /// Opens or closes a change, which is no answer: there is nothing to keep.
    private func apply(_ event: CoachSession.Event, to pending: PendingCoachSession) {
        do {
            show(try coach.applying(event, to: pending))
        } catch {
            problem = .notTaken
        }
    }

    private func tell(_ next: PendingCoachSession, leavesOut: Int, staying: [CoachChangeNotice.Left]) {
        proposed = next
        notice = CoachChangeNotice(
            leavesOut: leavesOut, staying: staying, language: ExportLanguage(language: next.language))
        warnings += 1
    }

    private func take(_ next: PendingCoachSession) {
        // The job the person wrote is newer than the trade a language left: that one does not come back by itself
        if next.session.script.trade == nil, next.session.answer(for: .roleForm) != nil { leftJob = nil }
        keep(next)
        show(next)
    }

    /// The answers given in `before` whose questions `after` no longer asks. The session hides them and brings them
    /// back with their questions, but neither the CV nor a chat taken up again has them. A question skipped is no
    /// answer.
    private static func answers(of before: PendingCoachSession, leftOutBy after: PendingCoachSession) -> Int {
        let asked = Set(after.session.path.map(\.id))
        return before.session.history.count { $0.outcome != .skipped && !asked.contains($0.question.id) }
    }

    /// The person changed what they are about to send: what was said of it no longer holds.
    private func answerEdited() {
        problem = nil
        notice = nil
        proposed = nil
        translating?.cancel()
        looking?.cancel()
    }

    private func show(_ next: PendingCoachSession) {
        pending = next
        use(ExportLanguage(language: next.language))
        questionsLanguage = Self.questions(of: next, app: appLanguage)
        trades = nil
        let script = next.session.script
        trade = script.trade.map { .words($0.names.shown) } ?? .key("coach.trades.notListed")
        if script.trade != nil { hasSearched = true }
        decideOnTheTrade()
        let left = next.answersLeft
        turns = next.session.history.map {
            let names = script.names(for: $0.question.id)
            return CoachTurn(
                question: CoachQuestion($0.question, names: names), reply: CoachReply($0.outcome, names: names),
                leftIn: left[$0.question.id].map(ExportLanguage.init(language:)))
        }
        answerEdited()
        switch next.session.state {
        case .asking(let asked, let place, let count):
            isChanging = false
            given = nil
            position = place
            total = count
            ask(asked, in: next)
            takeUpUnsent()
            status = .asking
        case .editing(let asked):
            isChanging = true
            ask(asked, in: next)
            given = turns.first { $0.id == question?.id }?.reply
            status = .asking
        case .finished(let result):
            isChanging = false
            given = nil
            question = nil
            status = .finishing
            Task { await makeCV(of: result, in: next) }
        }
    }

    /// The language a session kept goes on in: that of its CV when the person chose it, else the app's, whatever the
    /// app's was when the session was kept.
    private static func questions(of session: PendingCoachSession, app: ExportLanguage) -> ExportLanguage {
        let isTheCVs = session.questions.primary == session.language.primary && session.language.primary != app.primary
        return isTheCVs ? ExportLanguage(language: session.questions) : app
    }

    private func ask(_ asked: Question, in session: PendingCoachSession) {
        let names = session.session.script.names(for: asked.id)
        options = []
        mostPicks = nil
        picks = []
        leftUnsent = [:]
        onlyName = CoachQuestion.onlyName(of: asked, names: names)
        text = switch session.session.prefill(for: asked.id) {
        case .text(let words): words
        case .ownWords(let words) where onlyName != nil: words
        default: onlyName ?? ""
        }
        switch asked.kind {
        case .pick(let choices, _): options = choices
        case .multiPick(let choices, let max, _):
            options = choices
            mostPicks = max
            var given: [Pick] = []
            if case .picks(let items) = session.session.answer(for: asked.id) { given = items }
            picks = Self.picks(of: choices, given: given, names: names)
        case .open, .number, .year, .yesNo: break
        }
        question = CoachQuestion(asked, names: names)
    }

    /// The options, those of the answer given chosen, then the person's own words in it.
    private static func picks(of choices: [Choice], given: [Pick], names: TradeNames?) -> [CoachPick] {
        var chosen: Set<Choice> = []
        var own: [String] = []
        for item in given {
            switch item {
            case .option(let choice, _): chosen.insert(choice)
            case .ownWords(let words): own.append(words)
            }
        }
        let options = choices.enumerated().map {
            CoachPick(id: $0.offset, text: CoachText($0.element, names: names), isChosen: chosen.contains($0.element))
        }
        return options + own.enumerated().map {
            CoachPick(id: choices.count + $0.offset, text: .words($0.element), isChosen: true)
        }
    }

    /// Keeps what is half written in the question asked until it is asked again. Its texts are in the language of the
    /// CV of `session`, but those that were left in another before.
    private func putAside(in session: PendingCoachSession) {
        guard let question else { return }
        // Emptied, the field of a trade with one name starts from that name again
        if onlyName != nil, Self.trimmed(text).isEmpty { return }
        var written: [String: DocumentLanguage] = [:]
        for words in [text] + picks.dropFirst(options.count).map({ shown($0.text) }) {
            let words = Self.trimmed(words)
            if !words.isEmpty { written[words] = leftUnsent[words] ?? session.language }
        }
        unsent[question.id] = Unsent(text: text, picks: picks, written: written)
    }

    /// `session` with the languages of the texts taken up again, for the answer about to be sent.
    private func knowingWhatIsLeft(_ session: PendingCoachSession) -> PendingCoachSession {
        guard !leftUnsent.isEmpty, case .asking(let asked, _, _) = session.session.state else { return session }
        return session.knowing(leftUnsent, for: asked.id)
    }

    /// Puts back what was half written in the question asked, when the person left it to change an answer.
    private func takeUpUnsent() {
        guard let question, let left = unsent.removeValue(forKey: question.id) else { return }
        text = left.text
        leftUnsent = left.written.filter { $0.value.primary != language.primary }
        // By their words: another trade can offer the same options in another order
        let chosen = Set(left.picks.filter(\.isChosen).map(\.text))
        picks = picks.prefix(options.count).map {
            CoachPick(id: $0.id, text: $0.text, isChosen: chosen.contains($0.text))
        } + left.picks.dropFirst(options.count)
    }

    /// The words of an option in a language, nil for one the catalogue does not word.
    private var optionWords: @Sendable (Choice, DocumentLanguage) -> String? {
        { [words] choice, language in CatalogKey.option(choice).map { words($0, ExportLanguage(language: language)) } }
    }

    private func makeCV(of finished: CoachResult, in session: PendingCoachSession) async {
        do {
            let cv = try await coach.cv(from: finished, of: session, words: { [optionWords, language] choice in
                optionWords(choice, language.language)
            })
            result = CVDraft(cv: cv)
            status = .finished
        } catch {
            status = .notMade
        }
    }

    // MARK: A multiple pick

    private func addOwnWords() {
        if isFull() { return }
        picks.append(CoachPick(id: picks.count, text: .words(Self.trimmed(text)), isChosen: true))
        text = ""
    }

    /// The words as an answer keeps them, without the spaces around them.
    private static func trimmed(_ words: String) -> String {
        String(words.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }

    /// Whether the question takes no other item, which the chat then says.
    private func isFull() -> Bool {
        guard let mostPicks, picks.count(where: \.isChosen) >= mostPicks else { return false }
        problem = .tooManyPicks(max: mostPicks)
        return true
    }

    private func shown(_ text: CoachText) -> String {
        switch text {
        case .key(let key): words(key, questionsLanguage)
        case .words(let words): words
        }
    }

    // MARK: The voice

    /// The language VoiceOver reads the answer of a turn in, nil for that of the chat: the one it was left in, or as
    /// `voice(of:)` says.
    public func voice(of turn: CoachTurn) -> ExportLanguage? {
        if let left = turn.leftIn { return left }
        return if case .texts(let texts) = turn.reply { voice(of: texts) } else { nil }
    }

    /// The language VoiceOver reads texts in, nil for that of the chat: the CV's for words written or for the name of a
    /// trade; the options of the catalog follow the chat.
    public func voice(of texts: [CoachText]) -> ExportLanguage? {
        texts.allSatisfy { if case .words = $0 { true } else { false } } ? language : nil
    }

    /// The language VoiceOver reads an item of the multiple pick asked in, nil for that of the chat: words of the
    /// person's own left in another language than the CV's keep it.
    public func voice(of pick: CoachPick) -> ExportLanguage? {
        guard case .words(let words) = pick.text else { return nil }
        let left: DocumentLanguage? = switch pending?.session.state {
        case .editing(let asked), .asking(let asked, _, _): pending?.leftIn[asked.id]?[words]
        case .finished, nil: nil
        }
        return (left ?? leftUnsent[words]).map(ExportLanguage.init(language:)) ?? language
    }

    // MARK: Keeping

    private func keep(_ session: PendingCoachSession) {
        write { [weak self, coach] in
            do {
                try await coach.keep(session)
                self?.isNotKept = false
            } catch {
                self?.isNotKept = true
            }
        }
    }

    /// Runs a write after the ones asked for before it, so that the last answer is the one kept.
    private func write(_ work: @escaping @MainActor () async -> Void) {
        let before = writes
        writes = Task {
            await before?.value
            await work()
        }
    }
}

/// A chat is the item its presentation is bound to: one chat, one presentation.
extension CoachChatViewModel: Identifiable {}
