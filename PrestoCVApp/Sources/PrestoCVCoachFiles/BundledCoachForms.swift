import DiagnosticLogging
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCVsBundled
import TradeCoach

/// The adapter of `TradeForms` over the forms that ship with the app (`BundledTradeForms`): read from the bundle, never
/// from the network (#874). A form is named by the SHA-256 of its file (ADR 0046), which each line proposed from it
/// keeps. A form that does not read is left out of the list and logged, by count only; opening it is `unreadable`.
public struct BundledCoachForms: TradeForms {
    private let forms: BundledTradeForms
    private let logger: any DiagnosticLogger

    public init(forms: BundledTradeForms, logger: any DiagnosticLogger) {
        self.forms = forms
        self.logger = logger
    }

    @concurrent public func trades(in market: Market) async -> [TradeEntry] {
        let list = await forms.trades(in: market)
        if !list.unreadable.isEmpty {
            logger.error(.coach, "coach.forms.unreadable", .count("forms", list.unreadable.count))
        }
        return list.trades.map { TradeEntry(trade: $0.id, names: $0.names) }
    }

    @concurrent public func form(of trade: String, in market: Market) async throws(TradeFormFailure) -> TradeForm {
        let hashed: HashedForm
        do throws(BundledFormError) {
            hashed = try await forms.hashedForm(of: trade, in: market)
        } catch {
            if case .missing = error.reason { throw .missing }
            throw .unreadable
        }
        guard let hash = FormHash(hashed.sha256) else { throw .unreadable }
        return TradeForm(cv: hashed.form, hash: hash)
    }
}
