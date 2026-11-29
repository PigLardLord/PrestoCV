#if canImport(StoreKit)
import PrestoCVWorkflowPorts
import StoreKit
#if os(macOS)
import AppKit
/// What the adapter opens the store's sheet in.
typealias TipPurchaseWindow = NSWindow
#else
import UIKit
typealias TipPurchaseWindow = UIScene
#endif

/// The purchase of a tip (ADR 0040): the store's own sheet, then the transaction it sold finished, verified or not. A
/// purchase that waits for approval is finished by the listener when the store sends it.
extension StoreKitTips {
    /// The sheet opens in `window` if it is still open once the tip's product has loaded: a scene in the background still
    /// is, and so is a Mac's window in the Dock or of a hidden app (Cmd-H) that has not closed: its closing is recorded from
    /// the tap (`watched(_:)`, `TipWindow.hasClosed`), as a closed window that is not released may stay listed. A purchase
    /// whose window has closed (a scene that disconnected, a Mac's window closed, or one that is gone) does not start: no
    /// sheet opens in another window, nothing is charged, no error shows, and it ends as `cancelled`, as when the person
    /// cancels in the sheet, logged under its own code. Without a window known at the tap, the store picks the place of its
    /// sheet.
    public func purchase(_ size: TipSize, in window: TipWindow) async throws(TipFailure) -> TipPurchase {
        try await TipPurchases.settle(await Self.answer(buying: size, in: window), logger: logger)
    }

    /// The tap's window with, on a Mac, the watch of its closing (`TipWindowWatch`), kept by the window returned and so by
    /// the purchase it is handed to.
    @MainActor
    public func watched(_ window: TipWindow) -> TipWindow {
        TipWindowWatch.started(on: window)
    }

    /// The purchase as the store makes it: the product looked up, the sheet opened in the window or where the store picks,
    /// and the store's answer read as the port's. The one place the store is called.
    static var storeFlow: TipPurchaseFlow<Product, TipPurchaseWindow, Product.PurchaseResult> {
        TipPurchaseFlow(
            lookup: { size in try await Product.products(for: [TipProducts.identifier(of: size)]).first },
            isOpen: { window in
                #if os(macOS)
                MacWindowFacts(of: window).isOpen
                #else
                window.activationState != .unattached
                #endif
            },
            startIn: { product, window in try await product.purchase(confirmIn: window) },
            start: { product in try await product.purchase() },
            read: { result in
                switch result {
                case .success(.verified(let transaction)):
                    return .bought(TipTransaction(isVerified: true, transaction: transaction))
                case .success(.unverified(let transaction, _)):
                    return .bought(TipTransaction(isVerified: false, transaction: transaction))
                case .userCancelled: return .cancelled
                case .pending: return .pending
                @unknown default: return .refused(.failed)
                }
            })
    }

    private static func answer(buying size: TipSize, in window: TipWindow) async -> TipPurchaseAnswer {
        await storeFlow.answer(buying: size, in: window)
    }
}
#endif
