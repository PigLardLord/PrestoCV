#if canImport(StoreKit)
import PrestoCVWorkflowPorts

/// The steps of a tip's purchase and the store calls they make, so that the order of the steps can be tested without the
/// store: looking the tip's product up, deciding where the sheet opens (`TipSheetPlace`), starting the purchase, and
/// reading what the store answered. `Item` is what the lookup finds (the store's product), `Window` what the adapter opens
/// (a scene, a Mac's window) and `Outcome` what a started purchase gives back. `StoreKitTips` makes the one that calls the
/// store (`StoreKitTips.storeFlow`).
struct TipPurchaseFlow<Item: Sendable, Window, Outcome: Sendable>: Sendable {
    /// The product of this size, nil when the store does not sell it.
    let lookup: @Sendable (TipSize) async throws -> Item?
    /// Whether the platform's window still is open, read on the main actor right before the purchase starts.
    let isOpen: @MainActor @Sendable (Window) -> Bool
    /// Starts the purchase with its sheet in `window`.
    let startIn: @MainActor @Sendable (Item, Window) async throws -> Outcome
    /// Starts the purchase with the store picking the place of its sheet.
    let start: @MainActor @Sendable (Item) async throws -> Outcome
    /// What the outcome of a purchase that started means.
    let read: @Sendable (Outcome) -> TipPurchaseAnswer

    /// Starts the purchase where `TipSheetPlace` says, checking the window on the main actor with nothing awaited before
    /// the store's call. Nil when the window has closed and nothing started.
    @MainActor
    private func begin(_ item: Item, in window: TipWindow) async throws -> Outcome? {
        let place = TipSheetPlace<Window>.of(window) { isOpen($0) }
        if case .window(let shown) = place { return try await startIn(item, shown) }
        if case .closed = place { return nil }
        return try await start(item)
    }

    /// The answer to buying the tip of `size` from `window`.
    @concurrent
    func answer(buying size: TipSize, in window: TipWindow) async -> TipPurchaseAnswer {
        do {
            guard let item = try await lookup(size) else { return .refused(.failed) }
            guard let outcome = try await begin(item, in: window) else { return .windowClosed }
            return read(outcome)
        } catch {
            return TipPurchases.answer(to: error)
        }
    }
}
#endif
