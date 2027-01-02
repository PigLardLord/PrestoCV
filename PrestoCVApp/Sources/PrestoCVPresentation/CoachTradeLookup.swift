import Observation
import PrestoCVWorkflowPorts

/// What the coach's chat knows of the trades to search in the language of its CV: the search over them, made when it is
/// first needed, whether there are any, and so whether the trade stands above the answers. It reads them behind the
/// chat, which never waits for it, and looks for them when the person asks for a change that needs them, until they do
/// something else. What the chat does with a trade is the chat's.
@MainActor
@Observable
final class CoachTradeLookup {
    /// The language of the CV, whose trades are searched.
    private(set) var language: ExportLanguage
    /// Whether the trade stands above the answers, as decided last (`decideOnTheTrade()`).
    private(set) var showsTrade = false

    /// Reads the trades (`read()`).
    @ObservationIgnored private(set) var reading: Task<Void, Never>?
    /// Looks whether there are trades to change to, until the person does something else.
    @ObservationIgnored private(set) var looking: Task<Void, Never>?
    /// Looks for the trade in the bank of the language just picked, until the person does something else.
    @ObservationIgnored private(set) var translating: Task<Void, Never>?

    @ObservationIgnored private let makeFinder: @MainActor (ExportLanguage) -> any TradeFinding
    /// The search over the trades of `language`, made when it is first needed.
    @ObservationIgnored private var finder: (any TradeFinding)?
    /// Whether each language has trades to search, once its bank was read. One that cannot be read may have some.
    @ObservationIgnored private var known: [ExportLanguage: Bool] = [:]
    /// Whether the person picked a trade in a search, or went on from it without one.
    @ObservationIgnored private var hasSearched = false

    init(language: ExportLanguage, makeFinder: @escaping @MainActor (ExportLanguage) -> any TradeFinding) {
        self.language = language
        self.makeFinder = makeFinder
    }

    /// Whether the CV's language has trades to search; nil while nobody knows.
    var hasTrades: Bool? { known[language] }

    /// The trades searched are those of `next` from now on.
    func use(_ next: ExportLanguage) {
        guard next != language else { return }
        finder = nil
        reading?.cancel()
        language = next
    }

    func finderInUse() -> any TradeFinding {
        let finder = finder ?? makeFinder(language)
        self.finder = finder
        return finder
    }

    /// A search showed whether the CV's language has trades.
    func learn(hasTrades: Bool) { known[language] = hasTrades }

    /// The person picked a trade in a search, or went on from it without one.
    func searched() { hasSearched = true }

    /// The trade stands above the answers where the CV's language has trades to search, since a tap on it is the way
    /// there, or once the person picked or refused one in a search. Elsewhere nobody searched anything.
    func decideOnTheTrade() { showsTrade = hasSearched || hasTrades == true }

    // MARK: Reading the trades

    /// Reads the trades while the person does something else, and decides then on the trade above the answers.
    func read() {
        let finder = finderInUse()
        reading?.cancel()
        reading = Task { [weak self] in
            let found = await finder.find(nil)
            guard let self, !Task.isCancelled else { return }
            learn(found)
            decideOnTheTrade()
        }
    }

    /// Reads again a bank that may have other trades after a refresh. One not read yet is read only when
    /// `evenIfNotRead`. What it has is learnt when the chat needs it then: the next question says whether there is a
    /// search to go to.
    func readAgain(evenIfNotRead: Bool, learnsIf isNeeded: () -> Bool) async {
        let refreshed = language
        guard let finder = evenIfNotRead ? finderInUse() : finder else {
            known[refreshed] = nil
            return
        }
        await finder.readAgain()
        guard isNeeded() else { return }
        let found = await finder.find(nil)
        if refreshed == language { learn(found) }
    }

    // MARK: Looking, until the person does something else

    /// Looks whether the CV's language has trades, and tells it.
    func look(_ tell: @escaping @MainActor (_ hasTrades: Bool) -> Void) {
        let finder = finderInUse()
        looking?.cancel()
        looking = Task { [weak self] in
            let found = await finder.find(nil)
            guard let self, !Task.isCancelled else { return }
            learn(found)
            tell(found != .nothingToSearch)
        }
    }

    /// Looks for the trade with this id in the bank of `next`, which the chat does not use yet, and tells what its
    /// questions start from there. One that bank does not have goes on in the person's own words: neither its name nor
    /// what the search had typed is offered to them, since both are in the language they leave.
    func look(for trade: String?, in next: ExportLanguage, _ tell: @escaping @MainActor (CoachStart) -> Void) {
        let finder = makeFinder(next)
        translating = Task { [weak self] in
            let start = await Self.start(of: trade, in: finder)
            let found = await finder.find(nil)
            guard let self, !Task.isCancelled else { return }
            known[next] = found != .nothingToSearch
            tell(start)
        }
    }

    /// The person did something else: nothing looked for is told any more.
    func stopLooking() {
        translating?.cancel()
        looking?.cancel()
    }

    private static func start(of trade: String?, in finder: any TradeFinding) async -> CoachStart {
        guard let trade, let found = await finder.trade(trade) else { return .noTrade(searchedFor: "") }
        return .trade(found)
    }

    private func learn(_ found: TradesFound) { learn(hasTrades: found != .nothingToSearch) }
}
