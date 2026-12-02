import Foundation

// MARK: - The limits of a run

/// The hard limits of a generation. No config changes them: a request over the input limit is refused unsent, and every
/// call asks for at most the output limit.
public enum Limits {
    /// The largest request, in tokens as `estimatedTokens(of:)` counts them.
    public static let inputTokens = 6_000
    /// The longest reply of a generation, sent as the request's output limit.
    public static let generationOutputTokens = 8_000
    /// The longest reply of the second model's review, which a later command sends.
    public static let reviewOutputTokens = 3_000
    /// The calls of one trade and one market: the first request and two retries.
    public static let callsPerTradeAndMarket = 3

    /// The tokens of a request, estimated as its UTF-8 bytes divided by 3 and rounded up: the provider's own count is
    /// known only after the call.
    public static func estimatedTokens(of request: Data) -> Int {
        (request.count + 2) / 3
    }
}

/// What the provider charges, in US dollars per million tokens.
public struct Prices: Sendable, Equatable {
    public let inputPerMillionUSD: Double
    public let outputPerMillionUSD: Double

    public init(inputPerMillionUSD: Double, outputPerMillionUSD: Double) {
        self.inputPerMillionUSD = inputPerMillionUSD
        self.outputPerMillionUSD = outputPerMillionUSD
    }

    /// The cost of a call with these token counts.
    public func cost(inputTokens: Int, outputTokens: Int) -> Double {
        (Double(inputTokens) * inputPerMillionUSD + Double(outputTokens) * outputPerMillionUSD) / 1_000_000
    }

    /// The most a call can cost: the input limit and `outputLimit` tokens.
    public func worstCase(outputLimit: Int) -> Double {
        cost(inputTokens: Limits.inputTokens, outputTokens: outputLimit)
    }
}
