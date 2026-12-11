#if canImport(StoreKit)
import DiagnosticLogging
import PrestoCVWorkflowPorts
import StoreKit

/// What the store answered to a purchase, before anything is finished: the transaction it sold, or why it sold none.
/// A test builds one without the store.
enum TipPurchaseAnswer: Sendable {
    case bought(TipTransaction)
    case cancelled
    /// The window of the tap closed before the sheet opened, so no purchase started.
    case windowClosed
    case pending
    case refused(TipFailure)
}

/// How what the store answered to a purchase reads as the port's values.
enum TipPurchases {
    /// A purchase the person cancelled is `cancelled`, a device that may not pay is refused as `notAllowed`, and every
    /// other fault as the offers' faults read (`unreachable` or `failed`).
    static func answer(to error: any Error) -> TipPurchaseAnswer {
        if let error = error as? StoreKitError, case .userCancelled = error { return .cancelled }
        if let error = error as? Product.PurchaseError, case .purchaseNotAllowed = error { return .refused(.notAllowed) }
        return .refused(TipProducts.failure(of: error))
    }

    /// Finishes the transaction the store sold, verified or not, since a tip grants nothing and one left unfinished comes
    /// back at every launch; one the store did not verify does not go through. A purchase whose window closed ends as one
    /// the person cancelled. The outcome is logged as a code only: never the product, the price or the transaction.
    static func settle(_ answer: TipPurchaseAnswer, logger: any DiagnosticLogger) async throws(TipFailure) -> TipPurchase {
        let ended: Result<TipPurchase, TipFailure>
        let outcome: StaticString
        let level: LogLevel
        switch answer {
        case .bought(let transaction):
            await transaction.finish()
            (ended, outcome, level) = transaction.isVerified
                ? (.success(.completed), "completed", .info)
                : (.failure(.failed), "unverified", .notice)
        case .cancelled: (ended, outcome, level) = (.success(.cancelled), "cancelled", .info)
        case .windowClosed: (ended, outcome, level) = (.success(.cancelled), "windowClosed", .info)
        case .pending: (ended, outcome, level) = (.success(.pending), "pending", .notice)
        case .refused(.notAllowed): (ended, outcome, level) = (.failure(.notAllowed), "notAllowed", .notice)
        case .refused(.unreachable): (ended, outcome, level) = (.failure(.unreachable), "unreachable", .notice)
        case .refused(.failed): (ended, outcome, level) = (.failure(.failed), "failed", .notice)
        }
        // Every outcome but a tip given and one the person walked away from is a notice: it is what a mail to support says
        // ("I paid and nothing happened"), so the support record keeps it (ADR 0043).
        logger.log(LogEntry(level: level, category: .tips, event: "tips.purchase.ended", fields: [.token("outcome", outcome)]))
        return try ended.get()
    }
}
#endif
