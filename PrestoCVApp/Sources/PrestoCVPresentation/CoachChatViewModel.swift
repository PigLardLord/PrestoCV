import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts
internal import TradeCoach

/// Where the chat is.
public enum CoachChatStatus: Hashable, Sendable {
    /// The session kept is being read.
    case loading
    /// The session kept cannot be read: the person can start again.
    case unreadable
    /// A new chat waits for the person's trade (`CoachChatViewModel.trades`).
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
/// is kept at once, so closing the chat loses none. It holds no words of its own (R13). Once no question is left it makes
/// the CV, which the shell opens in the editor.
@MainActor
@Observable
public final class CoachChatViewModel {
    public private(set) var status: CoachChatStatus = .loading
    /// The search of the person's trade, while a new chat waits for it.
    public private(set) var trades: TradeSearchViewModel?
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

    /// What the bar's field holds.
    public var text = "" {
        didSet {
            if text != oldValue { problem = nil }
        }
    }

    /// Whether the field holds something to send.
    public var canSendText: Bool { text.contains { !$0.isWhitespace } }

    /// Whether some item of the multiple pick is chosen, to send.
    public var canSendPicks: Bool { picks.contains(where: \.isChosen) }

    /// The CV of a finished chat, for the shell to open.
    @ObservationIgnored private(set) var result: CVDraft?

    @ObservationIgnored private let coach: any CoachInterviewing
    @ObservationIgnored private let makeTrades: @MainActor () -> any TradeFinding
    @ObservationIgnored private let words: @MainActor (String) -> String
    @ObservationIgnored private let ready: @MainActor () async -> Void
    @ObservationIgnored private var pending: PendingCoachSession?
    /// The options and the maximum of the multiple pick asked.
    @ObservationIgnored private var options: [Choice] = []
    @ObservationIgnored private var mostPicks: Int?
    /// The writes asked for, each after the one before.
    @ObservationIgnored private var writes: Task<Void, Never>?

    /// - Parameters:
    ///   - makeTrades: Makes the search over the trades, which a chat gone on with never needs.
    ///   - words: The app's words for a key of the catalog: an option picked goes into the CV as the person read it.
    ///   - ready: What to wait for before the session kept is read: the answers and the CV another chat may still store.
    public init(
        coach: any CoachInterviewing, makeTrades: @escaping @MainActor () -> any TradeFinding,
        words: @escaping @MainActor (String) -> String,
        ready: @escaping @MainActor () async -> Void
    ) {
        self.coach = coach
        self.makeTrades = makeTrades
        self.words = words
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
            if begun.session.history.isEmpty { chooseTrade() } else { show(begun) }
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
        case .picks: addOwnWords()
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
        problem = nil
        picks[index] = CoachPick(id: pick.id, text: picks[index].text, isChosen: chosen)
    }

    /// Sends the items chosen, and with them the words still in the field.
    public func sendPicks() {
        guard question?.input == .picks else { return }
        if canSendText {
            addOwnWords()
            if problem != nil { return }
        }
        guard canSendPicks else { return }
        send(.answer(.picks(picks.filter(\.isChosen).map { item in
            options.indices.contains(item.id)
                ? .option(options[item.id], label: shown(item.text)) : .ownWords(shown(item.text))
        })))
    }

    /// "Salta": leaves the question empty.
    public func skip() { send(.skip) }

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

    /// Waits until every answer given so far was kept, or could not be.
    func settled() async { await writes?.value }

    // MARK: The trade

    private func chooseTrade() {
        trades = TradeSearchViewModel(trades: makeTrades()) { [weak self] start in self?.begin(from: start) }
        status = .choosingTrade
    }

    /// The first tap starts the questions: a second one finds them started.
    private func begin(from start: CoachStart) {
        guard status == .choosingTrade else { return }
        show(coach.begin(from: start))
        trades = nil
    }

    // MARK: The session

    private func send(_ event: CoachSession.Event) {
        guard status == .asking, let pending else { return }
        do {
            let next = try coach.applying(event, to: pending)
            keep(next)
            show(next)
        } catch {
            problem = if case .invalid(let reason) = error { CoachProblem(reason) } else { .notTaken }
        }
    }

    private func show(_ next: PendingCoachSession) {
        pending = next
        let script = next.session.script
        turns = next.session.history.map {
            let names = script.names(for: $0.question.id)
            return CoachTurn(
                question: CoachQuestion($0.question, names: names), reply: CoachReply($0.outcome, names: names))
        }
        problem = nil
        switch next.session.state {
        case .asking(let asked, let place, let count):
            position = place
            total = count
            ask(asked, in: next)
            status = .asking
        case .editing(let asked):
            ask(asked, in: next)
            status = .asking
        case .finished(let result):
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
            picks = choices.enumerated().map {
                CoachPick(id: $0.offset, text: CoachText($0.element, names: names), isChosen: false)
            }
        case .open, .number, .year, .yesNo: break
        }
        question = CoachQuestion(asked, names: names)
    }

    private func makeCV(of finished: CoachResult, in session: PendingCoachSession) async {
        do {
            result = CVDraft(cv: try await coach.cv(from: finished, of: session))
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
