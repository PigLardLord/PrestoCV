internal import TradeCVs
internal import TradeCoach

/// One item of a multiple pick as the chat shows it: an option, or words the person added.
public struct CoachPick: Hashable, Sendable, Identifiable {
    public let id: Int
    public let text: CoachText
    public let isChosen: Bool
}

/// The choices of a multiple pick: the question's options first, then the person's own words, and the most of them the
/// question takes. It holds what is chosen until it is sent, and refuses an item over the most.
struct CoachMultiplePick {
    /// As many items are chosen as the question takes.
    struct Full: Error, Equatable {
        let most: Int
    }

    /// Of a question that is no multiple pick.
    static let empty = CoachMultiplePick(options: [], most: nil, given: [], names: nil)

    private(set) var items: [CoachPick]
    private let options: [Choice]
    private let most: Int?
    /// The person's own words in the answer given.
    private let given: [String]

    /// The options, those of the answer `given` chosen, then the person's own words in it.
    init(options: [Choice], most: Int?, given: [Pick], names: TradeNames?) {
        self.options = options
        self.most = most
        var chosen: Set<Choice> = []
        var own: [String] = []
        for item in given {
            switch item {
            case .option(let choice, _): chosen.insert(choice)
            case .ownWords(let words): own.append(words)
            }
        }
        self.given = own
        items = options.enumerated().map {
            CoachPick(id: $0.offset, text: CoachText($0.element, names: names), isChosen: chosen.contains($0.element))
        } + own.enumerated().map {
            CoachPick(id: options.count + $0.offset, text: .words($0.element), isChosen: true)
        }
    }

    var hasChosen: Bool { items.contains(where: \.isChosen) }

    /// The items the person added.
    var own: [CoachPick] { Array(items.dropFirst(options.count)) }

    /// The words the person added and chose since the answer given.
    var added: [String] {
        own.filter(\.isChosen).compactMap { if case .words(let words) = $0.text { words } else { nil } }
            .filter { !given.contains($0) }
    }

    /// Chooses an item, or takes it back, and says whether there is such an item. One over the most is not chosen.
    @discardableResult
    mutating func toggle(_ id: Int) throws(Full) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return false }
        let item = items[index]
        if !item.isChosen { try checkRoom() }
        items[index] = CoachPick(id: item.id, text: item.text, isChosen: !item.isChosen)
        return true
    }

    /// Adds words of the person's own, chosen.
    mutating func add(_ words: String) throws(Full) {
        try checkRoom()
        takeUp(added: [words])
    }

    /// Adds again the words added before the chat was closed, chosen also over the most: sending them says so then, and
    /// none is lost.
    mutating func takeUp(added: [String]) {
        for words in added { items.append(CoachPick(id: items.count, text: .words(words), isChosen: true)) }
    }

    /// Chooses again what was chosen in `left`, the items of the same question before the person left it, and takes its
    /// own words. The options are found by their words: another trade can offer the same ones in another order.
    mutating func takeUp(_ left: [CoachPick]) {
        let chosen = Set(left.filter(\.isChosen).map(\.text))
        items = items.prefix(options.count).map {
            CoachPick(id: $0.id, text: $0.text, isChosen: chosen.contains($0.text))
        } + left.dropFirst(options.count)
    }

    /// The items chosen as the answer holds them, each with its words as the chat shows them.
    func answer(shown: (CoachText) -> String) -> [Pick] {
        items.filter(\.isChosen).map { item in
            options.indices.contains(item.id)
                ? .option(options[item.id], label: shown(item.text)) : .ownWords(shown(item.text))
        }
    }

    private func checkRoom() throws(Full) {
        guard let most, items.count(where: \.isChosen) >= most else { return }
        throw Full(most: most)
    }
}
