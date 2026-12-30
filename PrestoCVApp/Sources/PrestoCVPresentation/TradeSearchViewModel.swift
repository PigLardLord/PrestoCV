import Observation
import PrestoCVWorkflowPorts
internal import TradeCoach

/// What the search of the trades shows.
public enum TradeSearchState: Hashable, Sendable {
    /// The trades are being read for the first time.
    case reading
    /// There is no trade to search: the market's could not be read. The search is never open over a market that has
    /// none: a new chat starts its questions, and one whose trade is changed opens the person's job
    /// (`CoachChatViewModel`).
    case nothingToSearch
    /// Nothing is typed: the common trades.
    case common
    /// The trades found by what was typed.
    case found
    /// No trade has a name that holds what was typed.
    case noMatch
}

/// A trade of the search, as its row shows it.
public struct TradeRow: Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// The other name that found it, when its own do not hold what was typed.
    public let otherName: String?
}

/// The search of the person's trade, which a new chat starts from and a chat that changes its trade goes back to
/// (#718): the common trades until something is typed, then those one of whose names holds it. Whatever it finds, the
/// person can go on without a trade of the list. It searches off the main actor, one search at a time: the letters typed
/// during a search are searched together after it, so what it shows never goes back to an older text. It holds no words
/// of its own (R13).
@MainActor
@Observable
public final class TradeSearchViewModel {
    public private(set) var state: TradeSearchState = .reading
    /// The trades shown, those of the last search that ended.
    public private(set) var rows: [TradeRow] = []
    /// Whether the view still has to tell VoiceOver that no trade was found: once each time a search comes to nothing,
    /// not at every letter after it.
    public private(set) var announcesNoMatch = false

    /// What the field holds.
    public var query = "" {
        didSet {
            if query != oldValue {
                edited()
                search()
            }
        }
    }

    /// The person's own words, to go on with as their trade; nil while a trade of the list may still be theirs, and
    /// where they are not in the CV's language.
    public var ownWords: String? {
        switch state {
        case .noMatch, .nothingToSearch: usableWords
        case .reading, .common, .found: nil
        }
    }

    @ObservationIgnored private let trades: any TradeFinding
    @ObservationIgnored private let takesOwnWords: Bool
    @ObservationIgnored private let start: @MainActor (CoachStart) -> Void
    @ObservationIgnored private let edited: @MainActor () -> Void
    @ObservationIgnored private let foundNoTrades: @MainActor (_ typed: String) -> Void
    /// The trades of the rows, by id.
    @ObservationIgnored private var entries: [String: TradeEntry] = [:]
    /// The search that runs, nil while what is shown is up to date.
    @ObservationIgnored private var searching: Task<Void, Never>?

    /// - Parameters:
    ///   - takesOwnWords: Whether what the person types can be their trade: with questions in another language than the
    ///     CV's it would put a job in that language in the CV (#968).
    ///   - start: Starts the questions from what the person chose, or asks them over it.
    ///   - edited: Hears that the person typed: what was said of a choice before no longer holds.
    ///   - foundNoTrades: Hears that the market was read and has no trade, with what the person typed meanwhile that
    ///     can be theirs.
    init(
        trades: any TradeFinding, takesOwnWords: Bool, start: @escaping @MainActor (CoachStart) -> Void,
        edited: @escaping @MainActor () -> Void, foundNoTrades: @escaping @MainActor (_ typed: String) -> Void
    ) {
        self.trades = trades
        self.takesOwnWords = takesOwnWords
        self.start = start
        self.edited = edited
        self.foundNoTrades = foundNoTrades
        search()
    }

    // MARK: What the person does

    public func pick(_ row: TradeRow) {
        guard let entry = entries[row.id] else { return }
        start(.trade(entry))
    }

    /// "Continua con «…»": the question on their work starts from what they typed.
    public func goOnWithOwnWords() {
        guard let ownWords else { return }
        start(.noTrade(searchedFor: ownWords))
    }

    /// "Il mio mestiere non c'è".
    public func goOnWithoutATrade() { start(.noTrade(searchedFor: "")) }

    /// The view told that no trade was found.
    public func noMatchWasTold() { announcesNoMatch = false }

    // MARK: The search

    /// What was typed, without the spaces around it; nil when it holds no letter and no digit, which searches nothing.
    private var typed: String? {
        guard query.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        return String(query.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }

    /// What was typed, when it can be the person's trade.
    private var usableWords: String? { takesOwnWords ? typed : nil }

    private func search() {
        guard searching == nil else { return }
        searching = Task {
            var asked: String?
            var found: TradesFound
            repeat {
                asked = typed
                found = await trades.find(asked)
            } while asked != typed
            searching = nil
            show(found)
            if found == .nothingToSearch { foundNoTrades(usableWords ?? "") }
        }
    }

    private func show(_ found: TradesFound) {
        let before = state
        let matches: [(entry: TradeEntry, otherName: String?)]
        switch found {
        case .nothingToSearch, .unreadable:
            matches = []
            state = .nothingToSearch
        case .common(let trades):
            matches = trades.map { ($0, nil) }
            state = .common
        case .matches(let trades):
            matches = trades.map { ($0.entry, $0.otherName) }
            state = trades.isEmpty ? .noMatch : .found
        }
        if state != before { announcesNoMatch = state == .noMatch }
        entries = Dictionary(matches.map { ($0.entry.trade, $0.entry) }, uniquingKeysWith: { first, _ in first })
        rows = matches.map { TradeRow(id: $0.entry.trade, name: $0.entry.names.shown, otherName: $0.otherName) }
    }
}
