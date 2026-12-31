/// The reads a test's stand-in for a text or a number was asked for.
final class ReadCounter {
    private(set) var reads = 0

    func count() { reads += 1 }
}

/// A text that counts each character read and each step from one character to the next: a pass over it costs the same
/// count at every run, whoever makes it, the algorithms of the standard library too.
struct CountedText: BidirectionalCollection {
    let text: String
    let counter: ReadCounter

    var startIndex: String.Index { text.startIndex }
    var endIndex: String.Index { text.endIndex }

    func index(after index: String.Index) -> String.Index {
        counter.count()
        return text.index(after: index)
    }

    func index(before index: String.Index) -> String.Index {
        counter.count()
        return text.index(before: index)
    }

    subscript(index: String.Index) -> Character {
        counter.count()
        return text[index]
    }
}

/// A bound of a span that counts each comparison it takes part in.
struct CountedBound: Comparable {
    let value: Int
    let counter: ReadCounter

    static func == (lhs: CountedBound, rhs: CountedBound) -> Bool {
        lhs.counter.count()
        return lhs.value == rhs.value
    }

    static func < (lhs: CountedBound, rhs: CountedBound) -> Bool {
        lhs.counter.count()
        return lhs.value < rhs.value
    }
}
