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

/// The coach's chat (#719): the questions answered, the one asked and what the person is writing. A new chat starts
/// from the person's trade (#718); one left halfway goes on from its question. It asks one question
/// at a time and sends each answer to the session, which decides the path and what an answer may be; every answer taken
/// is kept at once, so closing the chat loses none. An answer given can be changed (`change(_:)`): the others stay, and
/// the chat goes back to the question it was at, with what was half written there. So can the trade (`changeTrade()`),
/// which goes back to the search. It holds no words of its own (R13).
/// Once no question is left it makes the CV, which the shell opens in the editor.
@MainActor
@Observable
public final class CoachChatViewModel {
    public private(set) var status: CoachChatStatus = .loading
    /// The search of the person's trade, while a new chat waits for it or the person changes the one they picked.
    public private(set) var trades: TradeSearchViewModel?
    /// The trade the questions are for, which stands above them and can be changed (`changeTrade()`): its name, or that
    /// it is not in the list. Nil while no question was asked.
    public private(set) var trade: CoachText?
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
    /// or the trade is searched again.
    public private(set) var isChanging = false
    /// The answer being changed, for a yes or no or a single choice to show the one given; nil while none is.
    public private(set) var given: CoachReply?
    /// How many answers already given the change would leave out of the CV, since their questions would no longer be
    /// asked. The change waits for the person's word: `changeAnyway()` or `cancelChange()`. Nil while none waits.
    public private(set) var leavesOut: Int?
    /// Which of the chat's warnings that is, so that another change that leaves out as many is said again.
    public var warning: Int? { leavesOut == nil ? nil : warnings }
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
    @ObservationIgnored private let words: @MainActor (String) -> String
    @ObservationIgnored private let cvWords: @Sendable (String, ExportLanguage) -> String
    @ObservationIgnored private let ready: @MainActor () async -> Void
    /// The language of the CV the chat makes: that of the session once there is one.
    @ObservationIgnored private var language: ExportLanguage
    /// The search over the trades, made once for each chat, when it is first needed.
    @ObservationIgnored private var finder: (any TradeFinding)?
    @ObservationIgnored private var pending: PendingCoachSession?
    /// The refresh of the ready lines that a start of the chat asks for.
    @ObservationIgnored private let lines: CoachLinesRefresh
    /// The options and the maximum of the multiple pick asked.
    @ObservationIgnored private var options: [Choice] = []
    @ObservationIgnored private var mostPicks: Int?
    /// What the person had not sent in each question left to change an answer, by question, until it is asked again: a
    /// change can open a second question before the chat is back at the first.
    @ObservationIgnored private var unsent: [String: Unsent] = [:]
    /// The session with the change that waits for the person's word (`leavesOut`).
    @ObservationIgnored private var proposed: PendingCoachSession?
    /// The writes asked for, each after the one before.
    @ObservationIgnored private var writes: Task<Void, Never>?

    /// What was written and chosen in a question, and not sent.
    private struct Unsent {
        let text: String
        let picks: [CoachPick]
    }

    /// - Parameters:
    ///   - language: The language of the CV of a new chat.
    ///   - makeTrades: Makes the search over the trades a CV in a language is offered, which a chat gone on with
    ///     never needs.
    ///   - words: The app's words for a key of the catalog, as the chat shows them.
    ///   - cvWords: The words for a key of the catalog in a CV's language: an option picked goes into the CV in them.
    ///   - ready: What to wait for before the session kept is read: the answers and the CV another chat may still
    /// store.
    public init(
        coach: any CoachInterviewing, language: ExportLanguage,
        makeTrades: @escaping @MainActor (ExportLanguage) -> any TradeFinding,
        words: @escaping @MainActor (String) -> String,
        cvWords: @escaping @Sendable (String, ExportLanguage) -> String,
        ready: @escaping @MainActor () async -> Void
    ) {
        self.coach = coach
        lines = CoachLinesRefresh(coach: coach)
        self.language = language
        self.makeTrades = makeTrades
        self.words = words
        self.cvWords = cvWords
        self.ready = ready
    }

    // MARK: What the person does

    /// Reads the session kept and asks its first open question, or asks for the trade when nothing was answered. The
    /// view calls it from its `.task`; once a session is there, or the search of the trade, it does nothing.
    public func load() async {
        guard pending == nil, trades == nil else { return }
        status = .loading
        await ready()
        do {
            let begun = try await coach.begin()
            guard pending == nil, trades == nil else { return }
            if let begun, !begun.session.history.isEmpty {
                show(begun)
                refreshLines(market: begun.market)
            } else {
                chooseTrade()
            }
        } catch {
            guard pending == nil else { return }
            status = .unreadable
        }
    }

    /// Starts from the person's trade, when the session kept could not be read.
    public func startAgain() {
        guard status == .unreadable else { return }
        chooseTrade()
    }

    /// Sends the words of the field; in a multiple pick it adds them to the items, chosen. With nothing written it does
    /// nothing: leaving a question empty is what "Salta" is for.
    public func sendText() {
        guard canSendText else { return }
        switch question?.input {
        case .field: send(.answer(.text(text)))
        case .picks: if hasWords { addOwnWords() }
        case .yesNo, .pick, nil: break
        }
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
        guard status == .asking, let pending, !(isChanging && turn.id == question?.id) else { return }
        let ids = pending.session.history.map(\.question.id)
        guard let id = ids.first(where: { String(describing: $0) == turn.id }) else { return }
        if !isChanging, let question { unsent[question.id] = Unsent(text: text, picks: picks) }
        apply(.edit(id), to: pending)
    }

    /// Opens the search again, to change the trade. Another change that was open is left as `cancelChange()` leaves it,
    /// and what is half written in the question asked waits for it.
    public func changeTrade() {
        guard status == .asking else { return }
        cancelChange()
        if let question { unsent[question.id] = Unsent(text: text, picks: picks) }
        question = nil
        answerEdited()
        isChanging = true
        chooseTrade()
    }

    /// "Annulla": leaves the answer, or the trade, as it was, and goes back to the question the chat was at.
    public func cancelChange() {
        guard isChanging, let pending else { return }
        if trades == nil { apply(.cancelEdit, to: pending) } else { show(pending) }
    }

    /// Takes the change that leaves other answers out of the CV (`leavesOut`), once the person was told.
    public func changeAnyway() {
        guard let proposed else { return }
        if trades == nil { take(proposed) } else { takeTrade(proposed) }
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
        write { [coach] in await coach.cvStored(id) }
    }

    /// The app came to the front, or left it: the ready lines are asked for only while it is there.
    func sceneChanged(isActive: Bool) { lines.sceneChanged(isActive: isActive) }

    /// The chat left the screen: it asks for no ready line any more.
    func closed() { lines.end() }

    /// Waits until every answer given so far was kept, or could not be.
    func settled() async { await writes?.value }

    // MARK: The trade

    private func chooseTrade() {
        let finder = finder ?? makeTrades(language)
        self.finder = finder
        trades = TradeSearchViewModel(
            trades: finder, start: { [weak self] start in self?.choose(start) },
            edited: { [weak self] in self?.answerEdited() })
        status = .choosingTrade
        refreshLines(market: nil)
    }

    /// The trades shown stay as they are when the refresh ends, so that no row moves under a finger: the next search
    /// finds the new ones.
    private func refreshLines(market: Market?) {
        lines.begin(in: language, market: market) { [weak self] in await self?.finder?.readAgain() }
    }

    /// The first tap starts the questions: a second one finds them started. Over questions already started it changes
    /// their trade, once the person was told how many answers the change leaves out; the same trade changes nothing.
    private func choose(_ start: CoachStart) {
        guard status == .choosingTrade else { return }
        guard let pending else { return show(coach.begin(from: start, language: language.language)) }
        if Self.isTheTrade(start, of: pending.session.script) { return cancelChange() }
        let next = coach.changing(pending, to: start, language: language.language)
        let left = pending.session.history.count {
            $0.outcome != .skipped && next.session.answer(for: $0.question.id) == nil
        }
        guard left == 0 else {
            warn(of: left, leftOutBy: next)
            return
        }
        takeTrade(next)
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

    /// Goes on over the new trade's questions. What was half written for the role was for the trade before. With no
    /// question answered nothing is kept yet, as in a new chat.
    private func takeTrade(_ next: PendingCoachSession) {
        unsent[String(describing: QuestionID.roleForm)] = nil
        unsent[String(describing: QuestionID.roleWithout)] = nil
        if !next.session.history.isEmpty { keep(next) }
        show(next)
    }

    // MARK: The session

    private func send(_ event: CoachSession.Event) {
        guard status == .asking, let pending else { return }
        do {
            let next = try coach.applying(event, to: pending)
            let left = Self.answers(of: pending, leftOutBy: next)
            guard left == 0 else {
                problem = nil
                warn(of: left, leftOutBy: next)
                return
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

    private func warn(of count: Int, leftOutBy next: PendingCoachSession) {
        proposed = next
        leavesOut = count
        warnings += 1
    }

    private func take(_ next: PendingCoachSession) {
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
        leavesOut = nil
        proposed = nil
    }

    private func show(_ next: PendingCoachSession) {
        pending = next
        language = ExportLanguage(language: next.language)
        trades = nil
        let script = next.session.script
        trade = script.trade.map { .words($0.names.shown) } ?? .key("coach.trades.notListed")
        turns = next.session.history.map {
            let names = script.names(for: $0.question.id)
            return CoachTurn(
                question: CoachQuestion($0.question, names: names), reply: CoachReply($0.outcome, names: names))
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

    private func ask(_ asked: Question, in session: PendingCoachSession) {
        let names = session.session.script.names(for: asked.id)
        options = []
        mostPicks = nil
        picks = []
        text = if case .text(let words) = session.session.prefill(for: asked.id) { words } else { "" }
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

    /// Puts back what was half written in the question asked, when the person left it to change an answer.
    private func takeUpUnsent() {
        guard let question, let left = unsent.removeValue(forKey: question.id) else { return }
        text = left.text
        // By their words: another trade can offer the same options in another order
        let chosen = Set(left.picks.filter(\.isChosen).map(\.text))
        picks = picks.prefix(options.count).map {
            CoachPick(id: $0.id, text: $0.text, isChosen: chosen.contains($0.text))
        } + left.picks.dropFirst(options.count)
    }

    private func makeCV(of finished: CoachResult, in session: PendingCoachSession) async {
        do {
            let cv = try await coach.cv(from: finished, of: session, words: { [cvWords, language] choice in
                CatalogKey.option(choice).map { cvWords($0, language) }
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
        let own = String(text.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        picks.append(CoachPick(id: picks.count, text: .words(own), isChosen: true))
        text = ""
    }

    /// Whether the question takes no other item, which the chat then says.
    private func isFull() -> Bool {
        guard let mostPicks, picks.count(where: \.isChosen) >= mostPicks else { return false }
        problem = .tooManyPicks(max: mostPicks)
        return true
    }

    private func shown(_ text: CoachText) -> String {
        switch text {
        case .key(let key): words(key)
        case .words(let words): words
        }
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
