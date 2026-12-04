/// What the Settings sheet asks about the tips (#630): whether the store sells any, and nothing else, so that the sheet
/// can show its row and cannot buy. The sheet owns this port (R3); its adapter is the composition's, over the store.
public protocol TipsOffered: Sendable {
    /// Whether the store offers at least one tip now. It fails closed: a store that cannot be reached, or that fails, or
    /// that offers none, answers `false`. Whether this device may pay is not asked here: the tip jar says it.
    func isOnSale() async -> Bool
}
