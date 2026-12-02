import Foundation

// MARK: - The ledger of the money spent

/// One call in the ledger: what it was for, and what it cost.
public struct LedgerLine: Sendable, Equatable, Codable {
    /// When the run started, in ISO 8601.
    public let time: String
    /// `generation`, or the review of a later command.
    public let purpose: String
    public let model: String
    public let trade: String
    public let market: String
    /// 1 to `Limits.callsPerTradeAndMarket`.
    public let attempt: Int
    public let inputTokens: Int
    public let outputTokens: Int
    public let costUSD: Double
    /// The reply gave no token counts, so the line holds the worst case of the call.
    public let worstCaseRecorded: Bool
    /// A worst case booked before the call, or the correction after its reply.
    public let kind: Kind

    public enum Kind: String, Sendable, Equatable, Codable {
        case worstCase, correction
    }

    public init(
        time: String, purpose: String, model: String, trade: String, market: String, attempt: Int, inputTokens: Int,
        outputTokens: Int, costUSD: Double, worstCaseRecorded: Bool, kind: Kind
    ) {
        self.time = time
        self.purpose = purpose
        self.model = model
        self.trade = trade
        self.market = market
        self.attempt = attempt
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.costUSD = costUSD
        self.worstCaseRecorded = worstCaseRecorded
        self.kind = kind
    }
}

/// The ledger is a file outside the repository with two JSON lines per call: its worst case, booked before the call is
/// sent, and a correction to the cost of the reply's token counts, which is negative or 0 because the worst case is the
/// most a call can cost. The cap covers every run that writes to the same ledger, and the file's edge enforces it: a run
/// holds an exclusive lock on the ledger from reading the sum through booking the call, and every line is added at the
/// end of the file, so that runs that share a ledger never pass the cap together nor overwrite each other's line.
public enum Ledger {
    /// The line of a call, keys sorted, ending with a line break.
    public static func encoded(_ line: LedgerLine) -> Data {
        JSONValue.object([
            "time": .string(line.time), "purpose": .string(line.purpose), "model": .string(line.model),
            "trade": .string(line.trade), "market": .string(line.market), "attempt": .integer(line.attempt),
            "inputTokens": .integer(line.inputTokens), "outputTokens": .integer(line.outputTokens),
            "costUSD": .number(line.costUSD), "worstCaseRecorded": .bool(line.worstCaseRecorded),
            "kind": .string(line.kind.rawValue),
        ]).encoded() + Data("\n".utf8)
    }

    /// The money spent: the sum of the cost of every line. A line the sum cannot read stops it, because a sum that left
    /// it out could let a run pass the cap. Only a correction line may be below zero.
    public static func spent(_ contents: Data) throws(GenerationError) -> Double {
        var total = 0.0
        let lines = contents.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        for (index, line) in lines.enumerated() where !String(decoding: line, as: UTF8.self).allSatisfy(\.isWhitespace) {
            let object = JSONValue.parsed(Data(line))?.object
            let correcting = object?["kind"]?.string == LedgerLine.Kind.correction.rawValue
            guard let cost = object?["costUSD"]?.double, cost.isFinite, cost >= 0 || correcting else {
                throw GenerationError(message: "line \(index + 1) of the ledger has no cost the sum can read")
            }
            total += cost
        }
        return total
    }
}
