extension LayoutAnalyzer {

    /// The headings a scan draws in a column of their own, beside their sections (#678): for each line of each page, the
    /// index of the word where such a heading ends, if a text recognizer read the line and it starts with one.
    ///
    /// A recognizer gives no weight, and the height of its lines, a scan's only size, is unsure by a third: `HeadingRails`,
    /// which needs a heading drawn bold or large and a gap after it, reads none of its rows. In a line it read, the boxes
    /// of the words are spread evenly, about a point apart: the heading's box swallows the gap the page draws before the
    /// text beside it, or the heading is a line of its own that ends up to seven points before that text. What holds is
    /// where the text after the heading starts: at the edge where the lines around it start.
    ///
    /// So a line's first words, at most seven and fewer than its first cell holds, end a heading when the cell is not a
    /// heading as a whole, when they are a heading of the vocabulary in a heading's shape, and when the word after them
    /// starts at that edge: at least three of the five nearest lines on its page that start right of the line's first
    /// word start within three quarters of the body size of the word. Two would be a line of prose that starts with a
    /// heading's word, wrapped to two lines that start at its second word; so a one-page CV with only two lines under
    /// its rows reads them as text not imported (#690). The lines that vouch are lines a recognizer read that start
    /// with no list marker and no heading of the vocabulary, so a line that starts with a heading's word never vouches
    /// for another. The longest heading that passes is read; a line with none stays whole. On a page with fewer than
    /// three lines that may vouch, a short last page that holds a row or two, the pages of its size vouch: the median
    /// start of their lines that start right of the line's first word must lie as near the word.
    struct RecognizedHeadings {
        /// How many lines vouch, at most, and how many of them must start at the word after a heading.
        private static let nearest = 5
        private static let vouching = 3
        /// How many lines that may vouch are looked at, nearest first, to find the five that start right of a line's
        /// first word: on the corpus's scans, twelve at most.
        private static let lookedAt = 16
        /// How far, in body sizes, a line's start may be from the word after a heading and still start at its edge: on the
        /// real scans of the corpus, the rows beside a column are within half a body size of their lines, and every other
        /// line that starts with a heading's word is three and a half body sizes or more away.
        private static let reach = 0.75
        private static let maximumWords = SectionVocabulary.maximumWords

        /// A line that may vouch: where it starts, and its middle's height on the page.
        private struct Voucher {
            let start: Double
            let middle: Double
        }

        /// For each page, for each line, where the heading that starts it ends.
        private(set) var headingEnds: [[Int?]]

        /// - Parameters:
        ///   - lines: The words of each line of each page, from left to right, at least one word in each line.
        ///   - pages: The pages the lines are on, in the same order.
        init(lines: [[[ExtractedWord]]], of pages: [ExtractedPage], work: inout AnalysisWork) throws {
            headingEnds = lines.map { [Int?](repeating: nil, count: $0.count) }
            let sizes = lines.flatMap { $0.flatMap { $0.filter(\.isRecognized).map(\.fontSize) } }
            try work.count(AnalysisWork.sortSteps(sizes.count))
            guard let body = LayoutAnalyzer.median(sizes) else { return }
            let reach = Self.reach * body

            // Each page's lines that may vouch, from the top down, and their starts on each size of page, from the left
            var vouchers: [[Voucher]] = []
            var startsBySize: [HeadingRails.PageSize: [Double]] = [:]
            for (page, words) in lines.enumerated() {
                var found: [Voucher] = []
                for sorted in words where sorted[0].isRecognized {
                    try work.count(Self.maximumWords)
                    guard !LayoutAnalyzer.bulletMarks.contains(sorted[0].text), !Self.startsWithHeading(sorted) else { continue }
                    found.append(Voucher(start: sorted[0].frame.x, middle: sorted[0].frame.midY))
                }
                try work.count(AnalysisWork.sortSteps(found.count))
                found.sort { $0.middle < $1.middle }
                vouchers.append(found)
                startsBySize[HeadingRails.PageSize(width: pages[page].width, height: pages[page].height), default: []] += found.map(\.start)
            }
            for size in startsBySize.keys {
                try work.count(AnalysisWork.sortSteps(startsBySize[size]?.count ?? 0))
                startsBySize[size]?.sort()
            }

            for (page, words) in lines.enumerated() {
                let size = HeadingRails.PageSize(width: pages[page].width, height: pages[page].height)
                for (index, sorted) in words.enumerated() where sorted.count > 1 && sorted[0].isRecognized {
                    try work.count(sorted.count + Self.maximumWords * Self.lookedAt)
                    let cellEnd = (1..<sorted.count).first { isCellGap(between: sorted[$0 - 1], and: sorted[$0]) } ?? sorted.count
                    // A first cell that is a heading as a whole is one already
                    let cell = sorted[..<cellEnd].map(\.text).joined(separator: " ")
                    guard cellEnd > Self.maximumWords || SectionVocabulary.kind(ofShapedHeading: cell) == nil else { continue }
                    for end in stride(from: min(Self.maximumWords, cellEnd - 1), through: 1, by: -1) {
                        let heading = sorted[..<end].map(\.text).joined(separator: " ")
                        guard SectionVocabulary.kind(ofShapedHeading: heading) != nil else { continue }
                        let first = sorted[0].frame
                        let isAtTheEdge = vouchers[page].count >= Self.vouching
                            ? Self.vouch(vouchers[page], for: sorted[end].frame.x, after: first, within: reach)
                            : Self.vouch(startsBySize[size] ?? [], without: vouchers[page], for: sorted[end].frame.x, after: first, within: reach)
                        if isAtTheEdge {
                            headingEnds[page][index] = end
                            break
                        }
                    }
                }
            }
        }

        /// Whether the line starts with a heading of the vocabulary in a heading's shape, of up to `maximumWords` words.
        private static func startsWithHeading(_ sorted: [ExtractedWord]) -> Bool {
            var heading = ""
            for word in sorted.prefix(maximumWords) {
                heading += heading.isEmpty ? word.text : " " + word.text
                if SectionVocabulary.kind(ofShapedHeading: heading) != nil { return true }
            }
            return false
        }

        /// Whether three of the five lines nearest to the line, among those of its page that start right of its first
        /// word, start within `reach` of `start`.
        ///
        /// - Parameter vouchers: The lines of the page that may vouch, from the top down.
        private static func vouch(_ vouchers: [Voucher], for start: Double, after first: Rect, within reach: Double) -> Bool {
            let middle = first.midY
            var below = LayoutAnalyzer.firstIndex(in: vouchers) { $0.middle >= middle }
            var above = below - 1
            var counted = 0
            var vouching = 0
            for _ in 0..<lookedAt where counted < nearest && (above >= 0 || below < vouchers.count) {
                let takesAbove = below >= vouchers.count || (above >= 0 && middle - vouchers[above].middle <= vouchers[below].middle - middle)
                let voucher = takesAbove ? vouchers[above] : vouchers[below]
                if takesAbove { above -= 1 } else { below += 1 }
                guard voucher.start > first.x else { continue }
                counted += 1
                if abs(voucher.start - start) <= reach { vouching += 1 }
            }
            return vouching >= Self.vouching
        }

        /// Whether the median start of the lines that may vouch on the pages of a size, those of the line's own page left
        /// out, among those that start right of the line's first word, lies within `reach` of `start`.
        ///
        /// - Parameters:
        ///   - starts: Where the lines that may vouch on the pages of the line's size start, from the left.
        ///   - own: The lines that may vouch on the line's own page: fewer than three.
        private static func vouch(_ starts: [Double], without own: [Voucher], for start: Double, after first: Rect, within reach: Double) -> Bool {
            let low = LayoutAnalyzer.firstIndex(in: starts) { $0 > first.x }
            var count = starts.count - low
            var removed: Int?
            if let mine = own.first?.start, mine > first.x {
                removed = LayoutAnalyzer.firstIndex(in: starts) { $0 >= mine }
                count -= 1
            }
            guard count > 0 else { return false }
            var index = low + count / 2
            if let removed, removed <= index { index += 1 }
            return abs(starts[index] - start) <= reach
        }
    }
}
