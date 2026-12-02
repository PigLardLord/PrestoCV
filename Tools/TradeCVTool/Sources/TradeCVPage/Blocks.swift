import TradeCVs

/// A line as the page shows it: what the filler printed, the line of the trade's CV it comes from, and the second
/// model's verdict on it when the page was built with verdicts.
struct ShownLine {
    let filled: FilledLine
    let source: Line
    let verdict: Verdict?

    /// Where the line comes from: the person's answer when the line needs one or has a slot, the trade's typical lines
    /// otherwise.
    var isFromAnswer: Bool {
        !source.requires.isEmpty || hasSlot
    }

    /// Whether the wording picked has a `{slot}` for an answer.
    private var hasSlot: Bool {
        guard source.forms.indices.contains(filled.wording) else { return false }
        switch source.forms[filled.wording] {
        case .neutral(let text): return text.contains("{")
        case .gendered(let masculine, let feminine): return masculine.contains("{") || feminine.contains("{")
        }
    }
}

struct ShownSection {
    let title: String
    let lines: [ShownLine]
}

/// One person's CV on the page.
struct Block {
    let cv: TradeCV
    let person: Person
    let sections: [ShownSection]
    let filled: FilledCV

    var lines: [ShownLine] { sections.flatMap(\.lines) }
}

/// What the page cannot place: the trades of people with no CV of the market, and the CVs with no person.
public struct Unplaced: Sendable, Equatable {
    /// The trade (folder) of each person whose trade is none of the CVs' trades, once, in order.
    public let peopleTrades: [String]
    /// The trade of each CV that passed and has no person.
    public let cvTrades: [String]

    public var isEmpty: Bool { peopleTrades.isEmpty && cvTrades.isEmpty }
}

enum Blocks {
    /// The people whose trade matches no CV of the market (`allCVs`, those left out by the check included), and the CVs
    /// that passed with no person of their trade: nothing of them reaches the page unless it is told.
    static func unplaced(allCVs: [TradeCV], passed: [TradeCV], people: [Person]) -> Unplaced {
        let known = Set(allCVs.map(\.trade))
        let withPeople = Set(people.map(\.trade))
        return Unplaced(
            peopleTrades: Array(Set(people.map(\.trade)).subtracting(known)).sorted(),
            cvTrades: passed.map(\.trade).filter { !withPeople.contains($0) }.sorted())
    }

    /// The blocks of a page: each CV of the market that passed, for each person of its trade, in the order of the
    /// trade's name and the person's id. With verdicts only the lines judged doubtful or wrong stay, and a person with
    /// none is not shown.
    static func of(cvs: [TradeCV], people: [Person], verdicts: [Verdict]?) -> [Block] {
        var blocks: [Block] = []
        for cv in cvs.sorted(by: { $0.trade < $1.trade }) {
            let sources = Dictionary(
                (cv.summary.flatMap(\.sentences) + cv.roles + cv.skills).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for person in people.filter({ $0.trade == cv.trade }).sorted(by: { $0.id < $1.id }) {
                let filled = fill(cv, answers: person.answers, seed: person.id)
                let sections = [("Summary", filled.summary), ("Roles", filled.roles), ("Skills", filled.skills)]
                    .map { title, lines in
                        ShownSection(title: title, lines: lines.compactMap { line in
                            shown(line, source: sources[line.id], cv: cv, person: person.id, verdicts: verdicts)
                        })
                    }
                let block = Block(cv: cv, person: person, sections: sections, filled: filled)
                if verdicts == nil || !block.lines.isEmpty { blocks.append(block) }
            }
        }
        return blocks
    }

    /// The marks a page starts with: one entry for each line shown, none marked.
    static func labels(of blocks: [Block]) -> [LabelEntry] {
        blocks.flatMap { block in
            block.lines.map {
                LabelEntry(
                    cv: block.cv.trade, person: block.person.id, line: $0.filled.id, wording: $0.filled.wording, mark: nil,
                    correction: "", note: "")
            }
        }
    }

    private static func shown(_ line: FilledLine, source: Line?, cv: TradeCV, person: String, verdicts: [Verdict]?) -> ShownLine? {
        guard let source else { return nil }
        guard let verdicts else { return ShownLine(filled: line, source: source, verdict: nil) }
        let verdict = verdicts.first {
            $0.cv == cv.trade && $0.market == cv.market && $0.person == person && $0.line == line.id && $0.wording == line.wording && $0.verdict != .fits
        }
        return verdict.map { ShownLine(filled: line, source: source, verdict: $0) }
    }
}
