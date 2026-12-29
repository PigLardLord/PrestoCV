import PrestoCVWorkflowPorts
import TradeCVs

/// The phrase bank of a build that ships none of its files yet (ADR 0048): the coach's search then has no trade to
/// offer, and the person goes on in their own words.
struct NoPhraseBanks: PhraseBanks {
    @concurrent
    func files(of market: Market) async -> [PhraseBankFile] { [] }
}
