import DiagnosticLogging
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCVsBundled

/// The adapter of `PhraseBanks` over the phrase bank files that ship with the app (`BundledPhraseBanks`): read
/// from the bundle, never from the network (ADR 0048). A file that cannot be used is left out and logged, by count only,
/// so that the search goes on with the other; with none left, it hears that they could not be read.
public struct BundledCoachBanks: PhraseBanks {
    private let banks: BundledPhraseBanks
    private let logger: any DiagnosticLogger

    public init(banks: BundledPhraseBanks, logger: any DiagnosticLogger) {
        self.banks = banks
        self.logger = logger
    }

    @concurrent public func files(of market: Market) async -> [PhraseBankFile]? {
        let read = await banks.files(of: market)
        if !read.unreadable.isEmpty {
            logger.error(.coach, "coach.banks.unreadable", .count("files", read.unreadable.count))
        }
        return read.files.isEmpty && !read.unreadable.isEmpty ? nil : read.files
    }
}
