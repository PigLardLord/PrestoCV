import PrestoCVWorkflowPorts
import TradeCVs

/// A phrase bank with no file in any market, for the tests that are not about it.
struct NoPhraseBanks: PhraseBanks {
    @concurrent
    func files(of market: Market) async -> [PhraseBankFile]? { [] }
}
