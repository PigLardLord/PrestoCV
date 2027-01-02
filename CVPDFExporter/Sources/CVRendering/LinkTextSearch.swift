/// Finds the characters that spell out each link of a document in the text of its PDF (#390).
///
/// Every link prints its destination in full, so its place is where the text says exactly that, as whole words: what the
/// link opens is then what stands under it. Spaces do not count, since a long destination wraps.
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
    /// - the document has it inside a longer word that is not itself a link found everywhere: where the longer word wraps, its
    ///   first line may read as the shorter one;
    /// - the PDF has it more often than the document.
    public static func find(_ links: DocumentLinks, in pages: [String]) -> [Found] {
        var text = PrintedText(pages), found: [Found] = [], foundEverywhere = Set<[UInt16]>()
        let longestFirst = Set(links.destinations).sorted { ($0.utf16.count, $0) > ($1.utf16.count, $1) }
        for destination in longestFirst {
            let needle = Array(destination.utf16)
            var count = 0, longer = Set<[UInt16]>()
            for (word, times) in links.words where word.count >= needle.count {
                if word == needle { count = times } else if word.contains(needle) { longer.insert(word) }
            }
            let places = text.take(needle)
            guard longer.isSubset(of: foundEverywhere), places.count <= count else { continue }
            if places.count == count { foundEverywhere.insert(needle) }
            found += places.map { Found(destination: destination, parts: $0) }
        }
        return found
    }
}

/// The text of a PDF's pages without its spaces, each character with its place.
private struct PrintedText {
    private struct Character { let unit: UInt16, page: Int, index: Int, startsWord: Bool; var endsWord = false, isTaken = false }
    private var characters: [Character] = []

    init(_ pages: [String]) {
        for (page, text) in pages.enumerated() {
            var startsWord = true
            for (index, unit) in text.utf16.enumerated() {
                if Unicode.Scalar(unit)?.properties.isWhitespace == true {
                    startsWord = true
                    continue
                }
                if startsWord, !characters.isEmpty { characters[characters.count - 1].endsWord = true }
                characters.append(Character(unit: unit, page: page, index: index, startsWord: startsWord))
                startsWord = false
            }
        }
        if !characters.isEmpty { characters[characters.count - 1].endsWord = true }
    }

    /// Takes every place where `needle` stands as whole words that no longer needle has taken.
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
        characters[start].startsWord && !characters[start].isTaken && characters[start + needle.count - 1].endsWord
            && needle.indices.allSatisfy { characters[start + $0].unit == needle[$0] }
    }

    private func parts(of span: Range<Int>) -> [LinkTextSearch.Part] {
        characters[span].reduce(into: []) { parts, character in
            let start = parts.last.flatMap { $0.page == character.page ? parts.removeLast().characters.lowerBound : nil }
            parts.append(LinkTextSearch.Part(page: character.page, characters: (start ?? character.index)..<character.index + 1))
        }
    }
}

private extension [UInt16] {
    func contains(_ needle: [UInt16]) -> Bool {
        indices.prefix(Swift.max(0, count - needle.count + 1)).contains { self[$0] == needle[0] && self[$0...].starts(with: needle) }
    }
}
