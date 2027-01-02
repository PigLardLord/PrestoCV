/// Finds the characters that spell out each link of a document in the text of its PDF (#390).
///
/// Every link prints its destination in full, so its place is where the text says exactly that, as whole words: what the
/// link opens is then what stands under it. A long destination wraps, so its pieces join over the end of a line or a page;
/// a space inside a line parts two words. Punctuation around an address, as in "(https://a.example).", is not part of it.
public enum LinkTextSearch {
    /// Where a link stands: one part for each page it is on.
    public struct Found: Sendable, Equatable {
        public let destination: String, parts: [Part]
    }

    /// The characters of a page from the first of a link to its last, counted in UTF-16 as PDFKit counts them.
    public struct Part: Sendable, Equatable {
        public let page: Int, characters: Range<Int>
    }

    /// The links whose place is certain. A destination is left out, every time it occurs, when:
    /// - the document has it inside a longer address that is not itself a link found everywhere: where the longer one wraps,
    ///   its first line may read as the shorter one;
    /// - the PDF has it more often than the document.
    public static func find(_ links: DocumentLinks, in pages: [String]) -> [Found] {
        var text = PrintedText(pages), found: [Found] = [], foundEverywhere = Set<[UInt16]>()
        let longestFirst = Set(links.destinations).sorted { ($0.utf16.count, $0) > ($1.utf16.count, $1) }
        let linked = Set(longestFirst.map { Array($0.utf16) })
        for destination in longestFirst {
            let needle = Array(destination.utf16)
            var count = 0, longer = Set<[UInt16]>()
            for (word, times) in links.words where word.count >= needle.count {
                guard let start = word.firstIndex(of: needle) else { continue }
                let isItself = word == needle || !linked.contains(word) && Punctuation.surrounds(start..<start + needle.count, of: word)
                if isItself { count += times } else { longer.insert(word) }
            }
            let places = text.take(needle)
            guard longer.isSubset(of: foundEverywhere), places.count <= count else { continue }
            if places.count == count { foundEverywhere.insert(needle) }
            found += places.map { Found(destination: destination, parts: $0) }
        }
        return found
    }
}

/// The punctuation a sentence puts around an address.
private enum Punctuation {
    static let opening = Set("([«\"“".utf16), closing = Set(".,;:)]»\"”".utf16)

    /// Whether `word` has nothing but punctuation before and after `span`.
    static func surrounds(_ span: Range<Int>, of word: [UInt16]) -> Bool {
        word[..<span.lowerBound].allSatisfy(opening.contains) && word[span.upperBound...].allSatisfy(closing.contains)
    }
}

/// The text of a PDF's pages without its spaces, each character with its place.
private struct PrintedText {
    /// What parts a character from the one before it.
    private enum Gap { case none, space, line }
    private struct Character {
        let unit: UInt16, page: Int, index: Int, gap: Gap
        /// Whether an address may start or end here: at the edge of a word, or with only punctuation up to it.
        let mayStart: Bool
        var mayEnd = false, isTaken = false
    }
    private var characters: [Character] = []

    init(_ pages: [String]) {
        for (page, text) in pages.enumerated() {
            var gap = Gap.line, mayStart = true
            for (index, unit) in text.utf16.enumerated() {
                if Unicode.Scalar(unit)?.properties.isWhitespace == true {
                    if gap != .line { gap = Self.endsLine(unit) ? .line : .space }
                    continue
                }
                mayStart = mayStart || gap != .none
                characters.append(Character(unit: unit, page: page, index: index, gap: gap, mayStart: mayStart))
                mayStart = mayStart && Punctuation.opening.contains(unit)
                gap = .none
            }
        }
        var mayEnd = true
        for index in characters.indices.reversed() {
            characters[index].mayEnd = mayEnd
            mayEnd = characters[index].gap != .none || mayEnd && Punctuation.closing.contains(characters[index].unit)
        }
    }

    private static func endsLine(_ unit: UInt16) -> Bool { Unicode.Scalar(unit).map { Swift.Character($0).isNewline } ?? false }

    /// Takes every place where `needle` stands as a whole address that no longer needle has taken.
    mutating func take(_ needle: [UInt16]) -> [[LinkTextSearch.Part]] {
        var places: [[LinkTextSearch.Part]] = [], start = 0
        while start + needle.count <= characters.count {
            guard stands(needle, at: start) else { start += 1; continue }
            let span = start..<start + needle.count
            for index in span { characters[index].isTaken = true }
            places.append(parts(of: span))
            start = span.upperBound
        }
        return places
    }

    private func stands(_ needle: [UInt16], at start: Int) -> Bool {
        characters[start].mayStart && !characters[start].isTaken && characters[start + needle.count - 1].mayEnd
            && needle.indices.allSatisfy { characters[start + $0].unit == needle[$0] && ($0 == 0 || characters[start + $0].gap != .space) }
    }

    private func parts(of span: Range<Int>) -> [LinkTextSearch.Part] {
        characters[span].reduce(into: []) { parts, character in
            let start = parts.last.flatMap { $0.page == character.page ? parts.removeLast().characters.lowerBound : nil }
            parts.append(LinkTextSearch.Part(page: character.page, characters: (start ?? character.index)..<character.index + 1))
        }
    }
}

private extension [UInt16] {
    func firstIndex(of needle: [UInt16]) -> Int? {
        indices.prefix(Swift.max(0, count - needle.count + 1)).first { self[$0] == needle[0] && self[$0...].starts(with: needle) }
    }
}
