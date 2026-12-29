import CVDrafting
import Testing

@Suite("The changes between two texts")
struct TextChangeTests {
    /// A change as "written>proposed", with the words it marks in brackets.
    private func changes(_ written: String, _ corrected: String) -> [String] {
        TextChange.changes(from: written, to: corrected).map { change in
            let marked = change.marks.map { corrected[$0] }.joined(separator: "|")
            return "\(change.kind) \(change.written)>\(change.proposed) [\(marked)]"
        }
    }

    @Test("A word spelt in another way is changed, and is marked in the corrected text")
    func changed() {
        #expect(changes("o due coleghi bravi", "Ho due colleghi bravi")
            == ["changed o>Ho [Ho]", "changed coleghi>colleghi [colleghi]"])
    }

    @Test("A comma or a full stop marks the word before it")
    func punctuation() {
        #expect(changes("bici moto e auto", "bici, moto e auto.")
            == ["changed bici>bici, [bici,]", "changed auto>auto. [auto.]"])
    }

    @Test("A word added is marked, and a word taken away marks its two neighbours")
    func addedAndRemoved() {
        #expect(changes("je fais pas ça", "je ne fais pas ça") == ["added >ne [ne]"])
        #expect(changes("uso anche il forno", "uso il forno") == ["removed anche> [uso|il]"])
        #expect(changes("a casa mia", "casa mia") == ["removed a> [casa]"])
        #expect(changes("casa mia a", "casa mia") == ["removed a> [mia]"])
    }

    @Test("Words written in one piece or in two, or in other words, are one change")
    func piecesOfWords() {
        #expect(changes("with out any help", "without any help") == ["changed with out>without [without]"])
        #expect(changes("jai pas fini", "je n'ai pas fini") == ["added >je [je]", "changed jai>n'ai [n'ai]"])
        #expect(changes("cucino da solo", "cucino in un bar") == ["changed da solo>in un bar [in|un|bar]"])
        #expect(changes("la gatto nero", "il gatto nero") == ["changed la>il [il]"])
    }

    @Test("Two equal texts have no change, blanks aside")
    func none() {
        #expect(changes("Uso il forno.", " Uso  il forno.\n").isEmpty)
    }
}
