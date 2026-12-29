/// How near two spellings are.
enum Spelling {
    /// Two spellings of one word: one letter apart in a short word, two or three in a long one.
    static func isNear(_ old: String, _ new: String) -> Bool {
        guard min(old.count, new.count) > 2 else { return false }
        let longest = max(old.count, new.count)
        return distance(old, new) <= (longest < 6 ? 1 : longest < 10 ? 2 : 3)
    }

    /// How many letters to add, drop, change or swap to make one word the other.
    static func distance(_ old: String, _ new: String) -> Int {
        let old = Array(old)
        let new = Array(new)
        var beforeLast: [Int] = []
        var last = Array(0...new.count)
        for (row, letter) in old.enumerated() {
            var current = [row + 1]
            for (column, other) in new.enumerated() {
                var best = min(last[column + 1] + 1, current[column] + 1, last[column] + (letter == other ? 0 : 1))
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
}
