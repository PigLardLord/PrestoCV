import DiagnosticLogging
import PhraseBankUpdates
import TradeCVs

/// The bank's updates in the log: codes, a market and a part (ADR 0048, section 9). Never a trade, a line, an address
/// or a hash.
struct PhraseBankLog: Sendable {
    let logger: any DiagnosticLogger

    func refreshed(_ report: BankRefreshReport) {
        faults(report.trust.faults)
        for file in report.files { came(file) }
        for fault in report.faults { logger.notice(.coach, "coach.bank.store", .token("fault", fault.logName)) }
        logger.info(.coach, "coach.bank.refreshed",
            .flag("checked", report.didCheck), .flag("hasList", report.trust.trust.list != nil),
            .count("kept", report.files.count { $0.outcome == .kept }))
    }

    func faults(_ faults: [BankTrustFault]) {
        for fault in faults {
            let (name, refusal) = fault.log
            let fields = [LogField.token("fault", name)] + (refusal.map { [.token("check", $0.logName)] } ?? [])
            logger.log(LogEntry(
                level: fault == .siteUnreachable ? .info : .notice, category: .coach, event: "coach.bank.trust",
                fields: fields))
        }
    }

    /// A file on the device that the reading of the lines passed over.
    func refused(_ file: RefusedBankFile) {
        logger.notice(.coach, "coach.bank.passedOver",
            .token("market", file.entry.marketName), .token("part", file.entry.partName),
            .token("check", file.refusal.logName))
    }

    /// What ended a refresh or a reading. A cancellation is no failure, and is not logged.
    func stopped(by error: any Error) {
        switch error {
        case is CancellationError: return
        case BankTrustError.bundle(let refusal):
            logger.error(.coach, "coach.bank.noTrust",
                .token("reason", "bundle"), .token("check", refusal?.logName ?? "unreadable"))
        case BankTrustError.floorUnreadable:
            logger.error(.coach, "coach.bank.noTrust", .token("reason", "floorUnreadable"))
        case BankTrustError.laterGeneration:
            logger.error(.coach, "coach.bank.noTrust", .token("reason", "laterGeneration"))
        default: logger.error(.coach, "coach.bank.noTrust", .token("reason", "other"), .error(error))
        }
    }

    func notErased(_ what: StaticString) {
        logger.error(.coach, "coach.bank.notErased", .token("of", what))
    }

    private func came(_ file: BankFileReport) {
        var fields: [LogField] = [
            .token("market", file.entry.marketName), .token("part", file.entry.partName),
            .token("outcome", file.outcome.logName),
        ]
        if case .setAside(let refusal) = file.outcome { fields.append(.token("check", refusal.logName)) }
        let isExpected = [.kept, .waiting, .unreachable].contains(file.outcome)
        logger.log(LogEntry(
            level: isExpected ? .info : .notice, category: .coach, event: "coach.bank.file", fields: fields))
    }
}

// MARK: - The codes

extension BankEntry {
    fileprivate var marketName: StaticString {
        switch Market(rawValue: market) {
        case .italy: "it-IT"
        case .germany: "de-DE"
        case .unitedKingdom: "en-GB"
        case .ireland: "en-IE"
        case .spain: "es-ES"
        case .france: "fr-FR"
        case .portugal: "pt-PT"
        case nil: "other"
        }
    }

    fileprivate var partName: StaticString {
        switch PhraseBankFile.Part(rawValue: part) {
        case .curated: "curated"
        case .open: "open"
        case nil: "other"
        }
    }
}

extension BankTrustFault {
    /// The fault, and the check a message failed.
    fileprivate var log: (name: StaticString, refusal: BankRefusal?) {
        switch self {
        case .stateUnreadable: ("stateUnreadable", nil)
        case .stateRefused(let refusal): ("stateRefused", refusal)
        case .floorDamaged: ("floorDamaged", nil)
        case .stateNotSaved: ("stateNotSaved", nil)
        case .floorNotSaved: ("floorNotSaved", nil)
        case .siteUnreachable: ("siteUnreachable", nil)
        case .rootMessageRefused(_, let refusal): ("rootMessageRefused", refusal)
        case .manifestMissing: ("manifestMissing", nil)
        case .manifestRefused(let refusal): ("manifestRefused", refusal)
        }
    }
}

extension BankRefusal {
    fileprivate var logName: StaticString {
        switch self {
        case .tooLarge: "tooLarge"
        case .chainTooLong: "chainTooLong"
        case .syntax: "syntax"
        case .unknownKey: "unknownKey"
        case .repeatedKey: "repeatedKey"
        case .field: "field"
        case .signature: "signature"
        case .epoch: "epoch"
        case .belowFloor: "belowFloor"
        case .generation: "generation"
        case .incomplete: "incomplete"
        }
    }
}

extension BankFileOutcome {
    fileprivate var logName: StaticString {
        switch self {
        case .kept: "kept"
        case .waiting: "waiting"
        case .setAside: "setAside"
        case .missing: "missing"
        case .unreachable: "unreachable"
        case .notReceived: "notReceived"
        case .notSaved: "notSaved"
        }
    }
}

extension BankFileRefusal {
    fileprivate var logName: StaticString {
        switch self {
        case .notReceived: "notReceived"
        case .unreadable: "unreadable"
        case .otherEntry: "otherEntry"
        }
    }
}

extension BankRefreshFault {
    fileprivate var logName: StaticString {
        switch self {
        case .recordUnreadable: "recordUnreadable"
        case .recordNotSaved: "recordNotSaved"
        case .filesNotRemoved: "filesNotRemoved"
        }
    }
}
