/// How near two spellings are.
enum Spelling {
    /// Two spellings of one word: one letter apart in a short word, two or three in a long one.
    static func isNear(_ old: String, _ new: String) -> Bool {
        guard min(old.count, new.count) > 2 else { return false }
        let longest = max(old.count, new.count)
        return distance(old, new) <= (longest < 6 ? 1 : longest < 10 ? 2 : 3)
    }

    /// How many letters to add, drop, change or swap to make one word the other.
    static func distance(_ old: String, _ new: String) -> Int { distance(old, new) { _, _ in true } }

    /// The same, where a letter may change only into one that `areAlike` accepts; another costs two, one out and one
    /// in.
    private static func distance(
        _ old: String, _ new: String, areAlike: (Character, Character) -> Bool
    ) -> Int {
        let old = Array(old)
        let new = Array(new)
        var beforeLast: [Int] = []
        var last = Array(0...new.count)
        for (row, letter) in old.enumerated() {
            var current = [row + 1]
            for (column, other) in new.enumerated() {
                let change = letter == other ? 0 : areAlike(letter, other) ? 1 : 2
                var best = min(last[column + 1] + 1, current[column] + 1, last[column] + change)
                if row > 0, column > 0, letter == new[column - 1], old[row - 1] == other {
                    best = min(best, beforeLast[column - 1] + 1)
                }
                current.append(best)
            }
            beforeLast = last
            last = current
        }
        return last[new.count]
    }

    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]

    /// Consonants written for one another because they sound alike.
    private static let consonants: [Set<Character>] = [
        ["b", "v", "w", "f"], ["c", "k", "q", "s", "z", "x"], ["g", "j"], ["d", "t"],
        ["m", "n"],
    ]

    /// Whether a person who writes `old` may have meant `new`: the slip is a letter doubled, left out, put in, swapped
    /// with the next or written for one that sounds alike, and the word begins and ends the same. A name or a trade no
    /// dictionary has is often one letter from another word ("conad", "Rieder"), and a first or last letter is where
    /// an opposite, a gender or a person is told.
    ///
    /// Italian, Spanish and German are written as they sound, so there no one writes a vowel for another ("muletto" is
    /// not a slip for "mulatto").
    static func isSlip(_ old: String, _ new: String, in language: CorrectionLanguage) -> Bool {
        guard min(old.count, new.count) > 2 else { return false }
        let vowelsSoundAlike = [.english, .french, .portuguese].contains(language)
        let areAlike = { (one: Character, other: Character) in
            (vowelsSoundAlike && vowels.contains(one) && vowels.contains(other)) || soundAlike(one, other)
        }
        guard distance(old, new, areAlike: areAlike) <= (max(old.count, new.count) < 8 ? 1 : 2) else { return false }
        guard let first = old.first, let start = new.first,
              let last = old.last, let end = new.last else { return false }
        // Only an "h", which is silent, may come or go at the start.
        let startsAlike = "h" + old == new || old == "h" + new || soundAlike(first, start)
        return startsAlike && soundAlike(last, end)
    }

    private static func soundAlike(_ one: Character, _ other: Character) -> Bool {
        one == other || consonants.contains { $0.contains(one) && $0.contains(other) }
    }
}
