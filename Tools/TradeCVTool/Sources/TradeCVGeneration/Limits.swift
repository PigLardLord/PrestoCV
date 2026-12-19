import Foundation

// MARK: - The limits of a run

/// The hard limits of a generation. No config changes them: a request over the input limit is refused unsent, and every
/// call asks for at most the output limit.
public enum Limits {
    /// The largest first request, in tokens as `estimatedTokens(of:)` counts them.
    public static let firstInputTokens = 8_000
    /// The largest retry: it carries the first request, the reply before it and that reply's faults, so it holds at least
    /// `firstInputTokens` + `generationOutputTokens` and room for the faults.
    public static let retryInputTokens = 24_000
    /// The largest answer body the run decodes, in bytes.
    public static let replyBytes = 1_048_576
    /// The longest reply of a generation, sent as the request's output limit.
    public static let generationOutputTokens = 14_000
    /// The longest reply of the second model's review, which a later command sends.
    public static let reviewOutputTokens = 3_000
    /// The calls of one trade and one market: the first request and two retries.
    public static let callsPerTradeAndMarket = 3
    /// The copies `<name>.new-<n>.json` that a CV refused at the write may be set aside as.
    public static let setAsideCopies = 999

    /// The largest request of an attempt, in estimated tokens: the first call, or a retry carrying the reply before it.
    public static func inputTokens(attempt: Int) -> Int {
        attempt == 1 ? firstInputTokens : retryInputTokens
    }

    /// The tokens of a request, estimated as its UTF-8 bytes divided by 3 and rounded up: the provider's own count is
    /// known only after the call. The estimate decides only whether a request is too large; the money counts bytes.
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

    /// The most a call can cost: no token covers less than one byte, so the request's bytes bound its input tokens from
    /// above; the output is at most `outputLimit` tokens.
    public func worstCase(requestBytes: Int, outputLimit: Int) -> Double {
        cost(inputTokens: requestBytes, outputTokens: outputLimit)
    }
}
