import Foundation
import TradeCVs

// MARK: - When a check of the site is due

extension BankRefreshRecord {
    /// A successful check holds for a day, and a failed one for an hour (ADR 0048, section 5).
    static let successHolds: TimeInterval = 24 * 60 * 60
    static let failureHolds: TimeInterval = 60 * 60

    /// Whether the times ask for a check. One later than the clock's says nothing, so the check is due.
    func isCheckDue(at now: Date) -> Bool {
        guard [lastCheck, lastSuccess].allSatisfy({ $0.map { $0 <= now } ?? true }) else { return true }
        if let lastSuccess, now.timeIntervalSince(lastSuccess) <= Self.successHolds { return false }
        if let lastCheck, now.timeIntervalSince(lastCheck) < Self.failureHolds { return false }
        return true
    }

    mutating func noteCheck(at now: Date, succeeded: Bool) {
        lastCheck = now
        if succeeded { lastSuccess = now }
        // A later time would make every start a check, whatever the limits.
        if let time = lastSuccess, time > now { lastSuccess = nil }
    }
}

extension BankTrustReport {
    /// Whether the site gave all it was asked for, and the device kept it.
    var isSuccessfulCheck: Bool {
        trust.list != nil && faults.allSatisfy { fault in
            switch fault {
            // A copy on the device that was refused says nothing of the site.
            case .stateUnreadable, .stateRefused: true
            case .stateNotSaved, .floorNotSaved, .siteUnreachable, .rootMessageRefused, .manifestMissing,
                 .manifestRefused: false
            }
        }
    }
}

// MARK: - What a refresh gives

/// What a refresh reached, as codes for the log.
public struct BankRefreshReport: Sendable, Equatable {
    public let trust: BankTrustReport
    /// Whether the site was asked for its messages.
    public let didCheck: Bool
    /// The files asked for, and the ones on the device that were set aside. A file the device has is not here.
    public let files: [BankFileReport]
    public let faults: [BankRefreshFault]
}

/// What came of one file.
public struct BankFileReport: Sendable, Equatable {
    public let entry: BankEntry
    public let outcome: BankFileOutcome
}

public enum BankFileOutcome: Sendable, Equatable {
    /// It is on the device, and this build reads its lines.
    case kept
    /// It is on the device, for a newer build of the app.
    case waiting
    /// It matches its hash and breaks a rule, so this build does not ask for it again.
    case setAside(BankFileRefusal)
    /// The site answers that it does not have it.
    case missing
    /// The site gave no answer.
    case unreachable
    /// The bytes are not the ones its entry names.
    case notReceived
    /// It passed, and could not be written.
    case notSaved
}

public enum BankRefreshFault: Sendable, Equatable {
    /// The record does not read: the refresh went on without it.
    case recordUnreadable
    /// The record is not on the disk. The process holds it, and tries again at the next refresh.
    case recordNotSaved
    /// Files that no longer serve are still on the disk. The next refresh tries again.
    case filesNotRemoved
}

/// What an erasure could not remove.
public enum BankErasureLeft: Sendable, Hashable {
    case files
    case record
}

// MARK: - Refreshing

/// Brings the bank's files up to what the site publishes, at a start of the coach (ADR 0048, section 5). It reaches
/// neither a CV nor a trade: it is given markets alone.
///
/// **One at a time.** Each refresh runs alone, in the order they came. One that is cancelled ends with a
/// `CancellationError`, and keeps the files that already came whole.
///
/// **The steps, in order.**
/// 1. The record is read, and the trust state is loaded.
/// 2. The site's messages are read when the record's times ask for it, and always when there is no current list, since
///    only the site ends that. The times are written after the check.
/// 3. What the current list does not name is removed, which also makes room on a full disk.
/// 4. For each part of each market, the newest entry this version reads: the bundled file, the downloaded one, or the
///    site's, checked before it is written. One that breaks a rule is set aside, and one for a newer build waits; both
///    give way to the next entry. One that does not come whole ends the part: the device goes on with what it has.
/// 5. Once, when the site does not have a file and was not checked in this refresh, it is checked, and step 4 is done
///    again if the list changed.
/// 6. The entries older than the one in use are removed.
///
/// **A process may end between any two writes.** Each write is whole, a file is written before the ones it replaces are
/// removed, and nothing is removed for a list that neither the state nor the floor keeps yet, which the next launch
/// would not know. So the next launch works with what was whole, and its refresh does the rest.
public actor PhraseBankRefresher {
    private let keeper: BankTrustKeeper
    private let site: any BankSite
    private let files: any BankFileStore
    private let records: any BankRecordStore
    private let clock: any BankClock
    private let build: Int
    private let held: HeldBankFiles

    /// The last call in line, which the next one waits for.
    private var last: Task<Void, Never>?
    /// The refreshes running or waiting, by the order they came.
    private(set) var turns: [Int: Task<BankRefreshReport, any Error>] = [:]
    private var refreshCount = 0
    /// The record as this process knows it, once read, and as it is on the disk.
    private var record: BankRefreshRecord?
    private var savedRecord: BankRefreshRecord?

    /// `keeper` is the process's one, which the reading side uses too. `build` is the app's own.
    public init(
        keeper: BankTrustKeeper, site: any BankSite, files: any BankFileStore, records: any BankRecordStore,
        baseline: any BankBaseline, clock: any BankClock, build: Int, cryptography: any BankCryptography
    ) {
        self.keeper = keeper
        self.site = site
        self.files = files
        self.records = records
        self.clock = clock
        self.build = build
        held = HeldBankFiles(baseline: baseline, store: files, cryptography: cryptography)
    }

    /// Checks the site if it is due and takes the files of these markets that the device lacks. What fails is in the
    /// report. Throws `BankTrustError`, when there is no trust state to go on from, or a cancellation.
    public func refresh(markets: [Market]) async throws -> BankRefreshReport {
        let before = last
        let turn = Task {
            await before?.value
            try Task.checkCancellation()
            return try await refreshed(markets.reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
        }
        last = Task { _ = await turn.result }
        refreshCount += 1
        let number = refreshCount
        turns[number] = turn
        defer { turns[number] = nil }
        return try await withTaskCancellationHandler { try await turn.value } onCancel: { turn.cancel() }
    }

    /// Removes what tells of the person's use (ADR 0048, section 6): the downloaded files, the hashes set aside and the
    /// times. The signed messages and the floor stay. It ends the refreshes that came before it, so nothing they were
    /// taking comes back, and it goes on if its caller is cancelled.
    public func erase() async -> Set<BankErasureLeft> {
        for turn in turns.values { turn.cancel() }
        let before = last
        let turn = Task {
            await before?.value
            return await erased()
        }
        last = Task { _ = await turn.value }
        return await turn.value
    }

    // MARK: A refresh's work

    /// What one refresh has reached.
    private struct Progress {
        var trust: BankTrustReport
        var didCheck = false
        /// The files the disk is to keep.
        var kept: Set<BankHash> = []
        /// The files asked of the site, each once in a refresh.
        var asked: Set<BankHash> = []
        var siteLacksAFile = false
        var files: [BankFileReport] = []
        var faults: [BankRefreshFault] = []

        mutating func note(_ entry: BankEntry, _ outcome: BankFileOutcome) {
            files.append(BankFileReport(entry: entry, outcome: outcome))
        }
    }

    private func refreshed(_ markets: [Market]) async throws -> BankRefreshReport {
        var faults: [BankRefreshFault] = []
        try await readRecord(&faults)
        var progress = Progress(trust: try await keeper.load(), faults: faults)
        if progress.trust.trust.list == nil || currentRecord.isCheckDue(at: clock.now()) {
            try await check(&progress)
        }
        try await take(markets, &progress)
        if progress.siteLacksAFile, !progress.didCheck {
            let list = progress.trust.trust.list
            try await check(&progress)
            if progress.trust.trust.list != list { try await take(markets, &progress) }
        }
        try await saveRecord(&progress.faults)
        return BankRefreshReport(
            trust: progress.trust, didCheck: progress.didCheck, files: progress.files, faults: progress.faults)
    }

    private func check(_ progress: inout Progress) async throws {
        progress.trust = try await keeper.refresh()
        // A site may tell the end of its task as an error of its own, and that is no failed check.
        try Task.checkCancellation()
        progress.didCheck = true
        var record = currentRecord
        record.noteCheck(at: clock.now(), succeeded: progress.trust.isSuccessfulCheck)
        if let list = progress.trust.trust.list {
            let named = Set(list.entries.map(\.hash))
            record.setAside = record.setAside.filter { named.contains($0.key) && $0.value == build }
        }
        self.record = record
        try await saveRecord(&progress.faults)
    }

    /// Takes what these markets lack of the current list, and removes what no longer serves.
    private func take(_ markets: [Market], _ progress: inout Progress) async throws {
        guard let list = progress.trust.trust.list else { return }
        let named = Set(list.entries.map(\.hash))
        progress.kept = named
        try await removeTheRest(&progress)
        for market in markets {
            for part in PhraseBankFile.Part.allCases {
                try await take(list.entries(of: part, in: market), &progress)
            }
        }
        if progress.kept != named { try await removeTheRest(&progress) }
    }

    /// Goes through the entries of a market and part, newest first, down to the one this build uses.
    private func take(_ entries: [BankEntry], _ progress: inout Progress) async throws {
        for (index, entry) in entries.enumerated() {
            switch try await settle(entry, &progress) {
            case .usable:
                progress.kept.subtract(entries[(index + 1)...].map(\.hash))
                return
            case .notUsable: continue
            case .notReceived: return
            }
        }
    }

    private enum Settled {
        case usable
        /// It is set aside, or waits for a newer build: the next entry may serve.
        case notUsable
        /// It did not come, so the older files the list names stay as they are.
        case notReceived
    }

    private func settle(_ entry: BankEntry, _ progress: inout Progress) async throws -> Settled {
        guard currentRecord.setAside[entry.hash] != build else {
            progress.kept.remove(entry.hash)
            return .notUsable
        }
        if let held = try await held.bytes(of: entry) {
            switch read(entry, from: held.bytes) {
            case .success(let file):
                if held.isBundled { progress.kept.remove(entry.hash) }
                return file.minimumBuild <= build ? .usable : .notUsable
            // Damaged on the disk: the site's copy takes its place.
            case .failure(.notReceived): break
            case .failure(let refusal):
                try await setAside(entry, refusal, &progress)
                return .notUsable
            }
        }
        guard progress.asked.insert(entry.hash).inserted else { return .notReceived }
        return try await receive(entry, &progress)
    }

    /// Asks the site for a file, and writes it only once every check has passed.
    private func receive(_ entry: BankEntry, _ progress: inout Progress) async throws -> Settled {
        let answer: Data?
        do {
            answer = try await site.file(entry.hash, limit: entry.bytes)
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            try Task.checkCancellation()
            progress.note(entry, .unreachable)
            return .notReceived
        }
        try Task.checkCancellation()
        guard let answer else {
            progress.siteLacksAFile = true
            progress.note(entry, .missing)
            return .notReceived
        }
        let file: PhraseBankFile
        switch read(entry, from: answer) {
        case .success(let whole): file = whole
        case .failure(.notReceived):
            progress.note(entry, .notReceived)
            return .notReceived
        case .failure(let refusal):
            try await setAside(entry, refusal, &progress)
            return .notUsable
        }
        guard try await succeeds({ try await files.save(answer, as: entry.hash) }) else {
            progress.note(entry, .notSaved)
            return .notReceived
        }
        let isUsable = file.minimumBuild <= build
        progress.note(entry, isUsable ? .kept : .waiting)
        return isUsable ? .usable : .notUsable
    }

    private func read(_ entry: BankEntry, from bytes: Data) -> Result<PhraseBankFile, BankFileRefusal> {
        Result { () throws(BankFileRefusal) in try entry.file(from: bytes, cryptography: held.cryptography) }
    }

    private func setAside(_ entry: BankEntry, _ refusal: BankFileRefusal, _ progress: inout Progress) async throws {
        progress.kept.remove(entry.hash)
        progress.note(entry, .setAside(refusal))
        var record = currentRecord
        record.setAside[entry.hash] = build
        self.record = record
        try await saveRecord(&progress.faults)
    }

    private func removeTheRest(_ progress: inout Progress) async throws {
        // With neither written, the next launch finds the list before this one, whose files must still be there.
        let faults = progress.trust.faults
        guard !(faults.contains(.stateNotSaved) && faults.contains(.floorNotSaved)) else { return }
        let kept = progress.kept
        progress.faults.removeAll { $0 == .filesNotRemoved }
        if try await !succeeds({ try await files.keepOnly(kept) }) { progress.faults.append(.filesNotRemoved) }
    }

    // MARK: The record

    private var currentRecord: BankRefreshRecord {
        record ?? BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:])
    }

    /// Reads the record at the first refresh of the process, which alone writes it from then on.
    private func readRecord(_ faults: inout [BankRefreshFault]) async throws {
        guard record == nil else { return }
        do {
            savedRecord = try await records.load()
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            faults.append(.recordUnreadable)
        }
        record = savedRecord
    }

    /// Writes the record when the disk does not have it. The process holds it until then.
    private func saveRecord(_ faults: inout [BankRefreshFault]) async throws {
        guard let record, record != savedRecord else { return }
        faults.removeAll { $0 == .recordNotSaved }
        guard try await succeeds({ try await records.save(record) }) else {
            faults.append(.recordNotSaved)
            return
        }
        savedRecord = record
    }

    private func erased() async -> Set<BankErasureLeft> {
        record = nil
        savedRecord = nil
        var left: Set<BankErasureLeft> = []
        do { try await files.keepOnly([]) } catch { left.insert(.files) }
        do { try await records.remove() } catch { left.insert(.record) }
        return left
    }

    private func succeeds(_ write: () async throws -> Void) async throws -> Bool {
        do {
            try await write()
            return true
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            return false
        }
    }
}
