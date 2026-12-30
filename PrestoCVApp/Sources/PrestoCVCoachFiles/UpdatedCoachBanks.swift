import DiagnosticLogging
import PhraseBankUpdates
import PrestoCVApplication
import PrestoCVWorkflowPorts
import TradeCVs

/// The adapter of `PhraseBanks` over what the device trusts now (ADR 0048, section 4): the files of the current signed
/// list, bundled or downloaded, and no other. It never waits for the site. A device with no list it can trust, or
/// with no usable file left once some were refused, has no line, and the search hears that they could not be read.
public struct UpdatedCoachBanks: PhraseBanks {
    private let reader: PhraseBankReader
    private let log: PhraseBankLog

    public init(reader: PhraseBankReader, logger: any DiagnosticLogger) {
        self.reader = reader
        log = PhraseBankLog(logger: logger)
    }

    @concurrent public func files(of market: Market) async -> [PhraseBankFile]? {
        do {
            let bank = try await reader.bank(of: market)
            log.faults(bank.faults)
            for refused in bank.refused { log.refused(refused) }
            let isUnreadable = bank.files.isEmpty && (!bank.hasList || !bank.refused.isEmpty)
            return isUnreadable ? nil : bank.files.map(\.file)
        } catch {
            log.stopped(by: error)
            return nil
        }
    }
}

/// The adapter of the bank's refresh at a start of the coach (ADR 0048, section 5), and of the erasure of what it
/// downloaded (section 6). What goes wrong is in the log, by codes: the coach goes on with what the device has.
public struct CoachBankUpdates: PhraseBankRefreshing, ErasableStore {
    private let refresher: PhraseBankRefresher
    private let log: PhraseBankLog

    /// `refresher` is the process's one, over the keeper that `UpdatedCoachBanks` reads through.
    public init(refresher: PhraseBankRefresher, logger: any DiagnosticLogger) {
        self.refresher = refresher
        log = PhraseBankLog(logger: logger)
    }

    @concurrent public func refresh(_ markets: [Market]) async {
        do {
            log.refreshed(try await refresher.refresh(markets: markets))
        } catch {
            log.stopped(by: error)
        }
    }

    /// Removes the downloaded files, and the times and hashes that tell of the person's use. The signed messages and
    /// the floor stay: they tell nothing of the person, and a device never goes back. No file is counted, as none is
    /// the person's.
    @concurrent public func eraseAll() async -> EraseAllReport {
        let left = await refresher.erase()
        if left.contains(.files) { log.notErased("files") }
        if left.contains(.record) { log.notErased("record") }
        var remaining: [RemainingItem] = []
        if left.contains(.files) { remaining.append(RemainingItem(kind: .other, name: "Files")) }
        if left.contains(.record) { remaining.append(RemainingItem(kind: .other, name: "refresh.json")) }
        return EraseAllReport(erased: 0, remaining: remaining)
    }
}
