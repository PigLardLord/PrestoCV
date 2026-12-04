import PrestoCVTipsStoreKit
import PrestoCVWorkflowPorts

/// What the composition starts at launch to listen to the store's tip transactions, and asks for the tip jar's offers.
protocol TipsListening: TipSelling, TipsOffered {
    /// Starts listening. A second call does nothing.
    func start()
}

extension StoreKitTips: TipsListening {
    // The store's type is public, so its witness of the port is too; the answer is the one every listener gives.
    @concurrent public func isOnSale() async -> Bool {
        await storeSellsATip()
    }
}

extension TipSelling {
    /// The store sells a tip when it offers one. Whether the device may pay is the tip jar's to say, so `canPay` is not
    /// read; a store that cannot be reached, or fails, sells none for now.
    @concurrent func storeSellsATip() async -> Bool {
        do {
            return try await !offers().isEmpty
        } catch {
            return false
        }
    }
}

extension TipsListening {
    @concurrent func isOnSale() async -> Bool {
        await storeSellsATip()
    }
}
