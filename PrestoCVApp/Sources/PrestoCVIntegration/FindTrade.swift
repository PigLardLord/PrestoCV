import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The search of the trades over the phrase bank of one market (#718). It reads the bank and indexes its names once,
/// at the first search, and keeps the index until it is told to read again: one for each chat, so that the next
/// chat sees the bank as it is then. With no market, when none speaks the CV's language, there is nothing to search.
/// Being an actor, it reads, indexes and searches off the main actor.
public actor FindTrade: TradeFinding {
    private let banks: any PhraseBanks
    private let market: Market?
    /// The index, made or being made; nil in it when the files could not be read.
    private(set) var index: Task<TradeSearch?, Never>?

    public init(banks: any PhraseBanks, market: Market?) {
        self.banks = banks
        self.market = market
    }

    public func find(_ words: String?) async -> TradesFound {
        guard let search = await indexed() else { return .unreadable }
        if search.count == 0 { return .nothingToSearch }
        guard let words else { return .common(search.common) }
        return .matches(search.results(for: words))
    }

    public func trade(_ id: String) async -> TradeEntry? { await indexed()?.trade(id) }

    /// The new index takes the place of the old one once it is made, so that no search waits for it. With nothing read
    /// yet there is nothing to do: the first search reads the bank as it is then.
    public func readAgain() async {
        guard index != nil else { return }
        let making = reading()
        _ = await making.value
        index = making
    }

    private func indexed() async -> TradeSearch? {
        let making = index ?? reading()
        index = making
        return await making.value
    }

    private func reading() -> Task<TradeSearch?, Never> {
        Task { [banks, market] in
            guard let market else { return TradeSearch([]) }
            return await banks.files(of: market).map { TradeSearch($0.entries()) }
        }
    }
}
