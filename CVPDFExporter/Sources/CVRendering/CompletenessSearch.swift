/// The search behind `DocumentCompleteness`: a span of the PDF's text for each text of a document, no two of them sharing a
/// character.
struct CompletenessSearch {
    /// A stretch of a document's text that needs a span of its own.
    private struct Node {
        /// The text it is from, and its place among that text's stretches.
        let text: Int, part: Int
        let needle: [Unicode.Scalar]
        /// Nodes of one group may trade their spans, so they take them in order: those of one needle whose texts are in one
        /// piece; and, as the stretches of a cut text keep their order, those of equal cut texts.
        let cutText: Int?
        var group = 0
        /// Where the needle is in the PDF's text, by position; and the best places first.
        let starts: [Int], byRank: [Int]
    }

    private(set) var steps = 0
    /// Whether the search gave up: at a budget, or because its task was cancelled.
    private(set) var isExhausted = false
    private let stepBudget: Int, workBudget: Int
    private var work = 0, nextLook = 0

    /// The PDF's text without whitespace, and for each position whether a break precedes or follows it.
    private var pdf: [Unicode.Scalar] = [], startsAfterBreak: [Bool] = [], endsBeforeBreak: [Bool] = []
    /// Where each scalar is in `pdf`.
    private var positions: [Unicode.Scalar: [Int]] = [:]
    private let texts: [[[Unicode.Scalar]]]
    private var nodes: [Node] = []
    private var claimed: [Bool] = [], chosen: [Int] = []

    init(in read: ReadBackText, for expected: [ReadBackText], stepBudget: Int, workBudget: Int) {
        self.stepBudget = stepBudget; self.workBudget = workBudget
        texts = expected.map { text in
            text.stretches.map { $0.filter { !$0.properties.isWhitespace } }.filter { !$0.isEmpty }
        }
        var sawBreak = true
        for scalar in read.stretches.joined(separator: [" "]) {
            if scalar.properties.isWhitespace {
                sawBreak = true
                if !endsBeforeBreak.isEmpty { endsBeforeBreak[endsBeforeBreak.count - 1] = true }
                continue
            }
            positions[scalar, default: []].append(pdf.count)
            pdf.append(scalar); startsAfterBreak.append(sawBreak); endsBeforeBreak.append(false); sawBreak = false
        }
        if !endsBeforeBreak.isEmpty { endsBeforeBreak[endsBeforeBreak.count - 1] = true }
    }

    /// The texts that have no span, by their place in the document; empty when every one has its own. A search that gives
    /// up always names one.
    mutating func unplacedTexts() -> [Int] {
        findNodes()
        claimed = [Bool](repeating: false, count: pdf.count)
        chosen = [Int](repeating: -1, count: nodes.count)
        if !isExhausted, everyLaterNodeCanStillBePlaced(after: -1), place(0) { return [] }
        let short = isExhausted ? [] : textsShortOnTheirOwn()
        if !short.isEmpty { return short }
        let left = isExhausted ? [] : textsLeftByAGreedyPass()
        if !left.isEmpty { return left }
        return [nodes.last?.text ?? texts.firstIndex { !$0.isEmpty } ?? 0]   // gave up: fail closed
    }

    /// Counts work, and gives up when there is too much of it or the task is cancelled.
    private mutating func spend(_ amount: Int) {
        work += amount
        if work > workBudget { isExhausted = true }
        if work >= nextLook {
            nextLook = work + 10_000
            if Task.isCancelled { isExhausted = true }
        }
    }

    // MARK: - The places of each text

    private mutating func findNodes() {
        var found: [[Unicode.Scalar]: [Int]] = [:]
        var first: [[[Unicode.Scalar]]: Int] = [:], count: [[[Unicode.Scalar]]: Int] = [:]
        for (index, text) in texts.enumerated() where text.count > 1 {
            if first[text] == nil { first[text] = index }
            count[text, default: 0] += 1
        }
        // A text with signs between its words is in one piece when the page's text has it so, as often as needed.
        var inOnePiece: [[[Unicode.Scalar]]: Bool] = [:]
        for (text, count) in count {
            let whole = Array(text.joined())
            inOnePiece[text] = disjoint(starts(of: whole, &found), length: whole.count) >= count
        }
        for (index, text) in texts.enumerated() where !text.isEmpty {
            let isCut = text.count > 1 && inOnePiece[text] == false
            for (part, needle) in (isCut ? text : [Array(text.joined())]).enumerated() {
                let starts = starts(of: needle, &found)
                if isExhausted { return }
                let ranked = starts.map { start in
                    (start, (startsAfterBreak[start] ? 0 : 1) + (endsBeforeBreak[start + needle.count - 1] ? 0 : 1))
                }
                spend(starts.count)
                nodes.append(Node(text: index, part: part, needle: needle, cutText: isCut ? first[text] : nil, starts: starts,
                                  byRank: ranked.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.0)))
            }
        }
        // Longest first; the nodes of one group next to each other, in the document's order.
        nodes.sort {
            if $0.needle.count != $1.needle.count { return $0.needle.count > $1.needle.count }
            if $0.needle != $1.needle { return $0.needle.lexicographicallyPrecedes($1.needle) }
            let one = ($0.cutText ?? -1, $0.part, $0.text), other = ($1.cutText ?? -1, $1.part, $1.text)
            return one < other
        }
        for k in nodes.indices.dropFirst() {
            let isSame = nodes[k].needle == nodes[k - 1].needle && nodes[k].cutText == nodes[k - 1].cutText
            nodes[k].group = nodes[k - 1].group + (isSame ? 0 : 1)
        }
    }

    private mutating func starts(of needle: [Unicode.Scalar], _ found: inout [[Unicode.Scalar]: [Int]]) -> [Int] {
        if let known = found[needle] { return known }
        var starts: [Int] = []
        for start in positions[needle[0]] ?? [] where start + needle.count <= pdf.count {
            var length = 1
            while length < needle.count, pdf[start + length] == needle[length] { length += 1 }
            if length == needle.count { starts.append(start) }
            spend(length)
            if isExhausted { return [] }
        }
        found[needle] = starts
        return starts
    }

    /// The most places among `starts` that share no character. They all have one length, so taking them in order gives it.
    private func disjoint(_ starts: [Int], length: Int) -> Int {
        var count = 0, lastEnd = 0
        for start in starts where start >= lastEnd { count += 1; lastEnd = start + length }
        return count
    }

    // MARK: - The search

    /// Whether no character of the span is taken. Longer needles are placed first, so a taken span that touches this one
    /// covers its first character or its last.
    private func isFree(_ start: Int, _ length: Int) -> Bool { !claimed[start] && !claimed[start + length - 1] }

    private mutating func mark(_ start: Int, _ length: Int, _ value: Bool) {
        spend(length)
        for index in start..<start + length { claimed[index] = value }
    }

    /// Whether `start` keeps the stretches of node `k`'s text in their order, as far as they are placed.
    private mutating func keepsOrder(_ k: Int, _ start: Int) -> Bool {
        guard nodes[k].cutText != nil else { return true }
        for other in nodes.indices where other != k && nodes[other].text == nodes[k].text && chosen[other] >= 0 {
            let isBefore = nodes[other].part < nodes[k].part
            if isBefore ? chosen[other] + nodes[other].needle.count > start : start + nodes[k].needle.count > chosen[other] {
                return false
            }
        }
        spend(nodes.count)
        return true
    }

    /// A necessary condition: every group of later nodes still has at least as many disjoint free spans as it has members
    /// left to place.
    private mutating func everyLaterNodeCanStillBePlaced(after k: Int) -> Bool {
        var j = k + 1
        while j < nodes.count {
            var end = j
            while end + 1 < nodes.count && nodes[end + 1].group == nodes[j].group { end += 1 }
            let length = nodes[j].needle.count
            let floor = j > 0 && nodes[j - 1].group == nodes[j].group ? chosen[j - 1] : -1
            var disjoint = 0, lastEnd = 0
            for start in nodes[j].starts where start > floor && start >= lastEnd && isFree(start, length) {
                disjoint += 1; lastEnd = start + length
            }
            spend(nodes[j].starts.count + end - j + 1)
            if isExhausted || disjoint < end - j + 1 { return false }
            j = end + 1
        }
        return true
    }

    /// Depth-first search for a complete assignment. The nodes of a group take increasing positions, so their
    /// permutations are never explored twice; a choice that leaves a later node without any free span is undone at once.
    private mutating func place(_ k: Int) -> Bool {
        if k == nodes.count { return true }
        steps += 1
        if steps > stepBudget { isExhausted = true }
        if isExhausted { return false }
        let length = nodes[k].needle.count
        let floor = k > 0 && nodes[k].group == nodes[k - 1].group ? chosen[k - 1] : -1
        for start in nodes[k].byRank where start > floor && isFree(start, length) && keepsOrder(k, start) {
            mark(start, length, true)
            chosen[k] = start
            if everyLaterNodeCanStillBePlaced(after: k), place(k + 1) { return true }
            mark(start, length, false)
            chosen[k] = -1
            if isExhausted { return false }
        }
        return false
    }

    // MARK: - Which texts are missing

    /// The texts with a value that is short on its own: fewer disjoint occurrences in the PDF text than in the document,
    /// whatever the other texts do.
    private func textsShortOnTheirOwn() -> [Int] {
        var short: [Int] = [], first = 0
        while first < nodes.count {
            var end = first
            while end + 1 < nodes.count && nodes[end + 1].needle == nodes[first].needle { end += 1 }
            if disjoint(nodes[first].starts, length: nodes[first].needle.count) < end - first + 1 {
                short += nodes[first...end].map(\.text)
            }
            first = end + 1
        }
        return short
    }

    /// When every value has enough places on its own, the conflict lies between the texts: those a greedy pass cannot place.
    private mutating func textsLeftByAGreedyPass() -> [Int] {
        claimed = [Bool](repeating: false, count: pdf.count)
        chosen = [Int](repeating: -1, count: nodes.count)
        var left: [Int] = []
        for k in nodes.indices {
            let length = nodes[k].needle.count
            var place: Int?
            for start in nodes[k].byRank where isFree(start, length) && keepsOrder(k, start) { place = start; break }
            if let place { mark(place, length, true); chosen[k] = place } else { left.append(nodes[k].text) }
        }
        return left
    }
}
