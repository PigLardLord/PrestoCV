import TradeCVs

// MARK: - What changed between two lists of the bank's files

/// How the files a publication lists differ from the last signed ones, and which file is compared with which. The
/// report of the publishing tool and the app that signs both read it here, so that a person compares the same numbers
/// (ADR 0048, section 8).
public struct BankListChanges: Sendable, Equatable {
    /// Two files of a market and part to compare: `new` takes the place of `old`. One of them is nil when the market
    /// and part has no file on that side.
    public struct Step: Sendable, Equatable {
        public let market: String
        public let part: String
        public let old: BankEntry?
        public let new: BankEntry?
    }

    /// The entries that were not signed, in the order of the new list.
    public let listed: [BankEntry]
    /// The signed entries that are listed no more, in the order they were signed in.
    public let leftOut: [BankEntry]
    /// By market, then by part. Each new file against the one before it, the oldest first, since a device may use any
    /// of them; or, for a market and part with no new file whose newest one was left out, that one against what is
    /// left.
    public let steps: [Step]

    public init(from signed: [BankEntry], to files: [BankEntry]) {
        listed = files.filter { !signed.contains($0) }
        leftOut = signed.filter { !files.contains($0) }
        var places: [String: (market: String, part: String)] = [:]
        for entry in files + signed { places[entry.place] = (entry.market, entry.part) }
        steps = places.sorted { ($0.value.market, $0.value.part) < ($1.value.market, $1.value.part) }.flatMap { place in
            // The newest first in both.
            let here = files.filter { $0.place == place.key }, before = signed.first { $0.place == place.key }
            func step(from old: BankEntry?, to new: BankEntry?) -> Step {
                Step(market: place.value.market, part: place.value.part, old: old, new: new)
            }
            let new = Array(here.filter { !signed.contains($0) }.reversed())
            guard !new.isEmpty else { return before == here.first ? [] : [step(from: before, to: here.first)] }
            return zip([before] + new.dropLast(), new).map { step(from: $0, to: $1) }
        }
    }
}
