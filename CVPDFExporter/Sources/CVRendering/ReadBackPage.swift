/// The text read back from a PDF as `DocumentCompleteness` searches it: its characters without the whitespace, and where
/// the whitespace was.
struct ReadBackPage {
    /// A stretch of the characters, and how good a place it is for a needle: 0 is the best.
    struct Span { let start: Int, end: Int }
    typealias Place = (span: Span, rank: Int)

    private(set) var scalars: [Unicode.Scalar] = []
    /// For each character, whether whitespace (or an end of the text) is before it, and after it.
    private var startsAfterBreak: [Bool] = [], endsBeforeBreak: [Bool] = []
    private let lines: [[Unicode.Scalar]]

    /// Whether a mark may be a whole word ("لا" read as "!").
    private let marksMayBeWords: Bool

    init(_ read: ReadBackText) {
        self.init(lines: read.scalars.split(separator: "\n").map(Array.init), marksMayBeWords: !read.hasArabicShapes)
    }

    private init(lines: [[Unicode.Scalar]], marksMayBeWords: Bool) {
        self.lines = lines; self.marksMayBeWords = marksMayBeWords
        for line in lines {
            var sawBreak = true
            for scalar in line {
                if scalar.properties.isWhitespace { sawBreak = true; endBeforeBreak(); continue }
                scalars.append(scalar); startsAfterBreak.append(sawBreak); endsBeforeBreak.append(false); sawBreak = false
            }
            endBeforeBreak()
        }
    }

    private mutating func endBeforeBreak() {
        if !endsBeforeBreak.isEmpty { endsBeforeBreak[endsBeforeBreak.count - 1] = true }
    }

    // MARK: - The places of a needle

    /// Where `needle` is, in order.
    func places(of needle: ReadBackText.Needle) -> [Place] {
        scalars.indices.compactMap { start in
            guard let match = needle.match(in: scalars, at: start) else { return nil }
            // A mark that is the whole word stands alone: one beside letters belongs to their word. It is a glyph's number
            // read as ASCII; a stop, a list mark or a separator of the design ("•", "·") is not one.
            let isAlone = marksMayBeWords && startsAfterBreak[start] && endsBeforeBreak[match.end - 1]
                && scalars[start..<match.end].allSatisfy { $0.isASCII && $0 != "." }
            if match.unread == needle.scalars.count, !isAlone { return nil }
            // The marks a word begins with are beside its letters: those before a break end another text.
            if needle.isArabic, let letter = scalars[start..<match.end].firstIndex(where: ReadBackText.isRightToLeft),
               endsBeforeBreak[start..<letter].contains(true) { return nil }
            // Two more than the breaks can give: a place where more letters are read always comes first.
            let rank = (startsAfterBreak[start] ? 0 : 1) + (endsBeforeBreak[match.end - 1] ? 0 : 1) + 3 * match.unread
            return (Span(start: start, end: match.end), rank)
        }
    }

    // MARK: - A line cut in two

    /// The page with the lines that PDFKit cut in two put together again, as far as `needles` need it.
    ///
    /// On a line that holds a title written from right to left and its dates, PDFKit cuts inside a word and puts the rest
    /// on a line further down, often the last: "iOS) 03/2019 – Presתל אביב" … "ent( מהנדסת תוכנה". A line is moved back
    /// behind the characters it goes on from when that leaves fewer needles without a place. Lines only move: nothing
    /// the page does not hold is found.
    func mended(for needles: [ReadBackText.Needle]) -> ReadBackPage {
        let needed = Dictionary(grouping: needles, by: \.self).mapValues(\.count)
        var page = self, fit = page.fit(of: needed)
        while let better = page.withALineMovedBack(fit.short, needed), better.fit.lacking < fit.lacking { (page, fit) = better }
        return page
    }

    /// How well the needles fit: those with fewer places than they need, whatever the others take; how many places are
    /// lacking in all; and how good the best places are (the sum of their ranks).
    private struct Fit {
        var short: [ReadBackText.Needle] = [], lacking = 0, rank = 0
    }

    private func fit(of needed: [ReadBackText.Needle: Int]) -> Fit {
        var fit = Fit()
        for (needle, count) in needed {
            let places = places(of: needle)
            let lacking = max(0, count - Self.disjoint(places))
            if lacking > 0 { fit.short.append(needle); fit.lacking += lacking }
            fit.rank += places.map(\.rank).sorted().prefix(count).reduce(0, +)
        }
        return fit
    }

    private static func disjoint(_ places: [Place]) -> Int {
        var disjoint = 0, lastEnd = 0
        for span in places.map(\.span).sorted(by: { $0.end < $1.end }) where span.start >= lastEnd {
            disjoint += 1; lastEnd = span.end
        }
        return disjoint
    }

    /// How many ways to put one word together are tried: the right one is among the first, which read the most letters.
    private static let waysTried = 20

    private func withALineMovedBack(
        _ short: [ReadBackText.Needle], _ needed: [ReadBackText.Needle: Int]
    ) -> (page: ReadBackPage, fit: Fit)? {
        for needle in short.sorted(by: { ($0.scalars.count, $0.text) > ($1.scalars.count, $1.text) }) {
            var ways: [(line: Int, at: Int, rest: Int, unread: Int)] = []
            for (number, line) in lines.enumerated() {
                for cut in cuts(of: needle, in: line) {
                    for (rest, tail) in lines.enumerated() where rest != number {
                        guard let unread = needle.unread(from: cut.start, goingOnIn: tail) else { continue }
                        ways.append((number, cut.at, rest, unread))
                    }
                }
            }
            // Of the ways that read most of the word's letters, the one that leaves the other words in the best places: a
            // wrong one cuts another word.
            let found = Self.disjoint(places(of: needle))
            let pages = ways.sorted { $0.unread < $1.unread }.prefix(Self.waysTried).compactMap { way -> (page: ReadBackPage, fit: Fit)? in
                var moved = lines
                moved[way.line] = moved[way.line][..<way.at] + lines[way.rest] + [" "] + moved[way.line][way.at...]
                moved.remove(at: way.rest)
                let page = ReadBackPage(lines: moved, marksMayBeWords: marksMayBeWords)
                return Self.disjoint(page.places(of: needle)) > found ? (page, page.fit(of: needed)) : nil
            }
            if let best = pages.min(by: { ($0.fit.lacking, $0.fit.rank) < ($1.fit.lacking, $1.fit.rank) }) { return best }
        }
        return nil
    }

    /// Where `line` may have been cut inside `needle`: the characters from the start of a word, and where they end. They may
    /// have spaces, which a letter-spaced text is read back with.
    private func cuts(of needle: ReadBackText.Needle, in line: [Unicode.Scalar]) -> [(start: [Unicode.Scalar], at: Int)] {
        line.indices.filter { !line[$0].properties.isWhitespace && ($0 == 0 || line[$0 - 1].properties.isWhitespace) }
            .flatMap { start in
                (start + 1..<max(start + 2, min(line.count, start + 2 * needle.scalars.count)))
                    .filter { !line[$0 - 1].properties.isWhitespace }
                    .map { at in (line[start..<at].filter { !$0.properties.isWhitespace }, at) }
            }
    }
}

private extension ReadBackText.Needle {
    var text: String { String(String.UnicodeScalarView(scalars)) }

    /// How many letters are not read when the needle starts with `start` and goes on in `tail`; nil when it does not.
    func unread(from start: [Unicode.Scalar], goingOnIn tail: [Unicode.Scalar]) -> Int? {
        let rest = tail.prefix(3 * scalars.count).filter { !$0.properties.isWhitespace }
        guard let match = match(in: start + rest, at: 0), match.end > start.count, match.unread < scalars.count else { return nil }
        return match.unread
    }
}
