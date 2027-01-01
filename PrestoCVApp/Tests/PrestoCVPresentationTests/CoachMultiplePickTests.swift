import Testing
import TradeCoach
@testable import PrestoCVPresentation

@Suite("The choices of a multiple pick of the coach")
struct CoachMultiplePickTests {
    private static let options = ["precision", "teamwork", "autonomy"].map(Choice.quality)

    private static func pick(
        _ options: [Choice] = options, most: Int? = nil, given: [Pick] = []
    ) -> CoachMultiplePick {
        CoachMultiplePick(options: options, most: most, given: given, names: nil)
    }

    private static func words(_ text: CoachText) -> String {
        switch text {
        case .key(let key): "<\(key)>"
        case .words(let words): words
        }
    }

    private static func chosen(_ pick: CoachMultiplePick) -> [Int] { pick.items.filter(\.isChosen).map(\.id) }

    @Test("a question not answered shows its options in order, none chosen")
    func options() {
        let pick = Self.pick()
        #expect(pick.items.map(\.id) == [0, 1, 2])
        #expect(pick.items.map(\.text) == Self.options.map { CoachText($0, names: nil) })
        #expect(!pick.hasChosen)
        #expect(pick.own.isEmpty)
    }

    @Test("an answer given is chosen again: its options in their place, its own words after them")
    func given() {
        let pick = Self.pick(given: [.ownWords("Patience"), .option(.quality("teamwork"), label: "Team")])
        #expect(Self.chosen(pick) == [1, 3])
        #expect(pick.own == [CoachPick(id: 3, text: .words("Patience"), isChosen: true)])
        #expect(pick.hasChosen)
    }

    @Test("a tap chooses an item and another takes it back, an item of the person's own too")
    func toggles() throws {
        var pick = Self.pick(given: [.ownWords("Patience")])
        try pick.toggle(1)
        #expect(Self.chosen(pick) == [1, 3])
        try pick.toggle(3)
        try pick.toggle(1)
        #expect(Self.chosen(pick) == [])
        #expect(pick.items.count == 4, "An item taken back stays to be chosen again")
    }

    @Test("an item that is not there changes nothing")
    func unknownItem() throws {
        var pick = Self.pick(most: 0)
        try pick.toggle(9)
        #expect(pick.items == Self.pick().items)
    }

    @Test("over the most nothing is chosen or added, and one taken back makes room")
    func most() throws {
        var pick = Self.pick(most: 2)
        try pick.toggle(0)
        try pick.add("Patience")
        let full = pick.items
        #expect(throws: CoachMultiplePick.Full(most: 2)) { try pick.toggle(1) }
        #expect(throws: CoachMultiplePick.Full(most: 2)) { try pick.add("Care") }
        #expect(pick.items == full)
        try pick.toggle(0)
        try pick.toggle(1)
        #expect(Self.chosen(pick) == [1, 3])
    }

    @Test("the answer holds the items chosen, in order, options as options and with the words shown")
    func answer() throws {
        var pick = Self.pick()
        try pick.add("Patience")
        try pick.add("Care")
        try pick.toggle(3)
        try pick.toggle(2)
        let label = Self.words(CoachText(.quality("autonomy"), names: nil))
        #expect(pick.answer(shown: Self.words) == [.option(.quality("autonomy"), label: label), .ownWords("Care")])
    }

    @Test("what was half chosen is taken up by its words, over options in another order")
    func takesUp() throws {
        var left = Self.pick()
        try left.toggle(0)
        try left.add("Patience")
        try left.add("Care")
        try left.toggle(4)
        var pick = Self.pick(Self.options.reversed(), given: [.option(.quality("teamwork"), label: "Team")])
        pick.takeUp(left.items)
        #expect(Self.chosen(pick) == [2, 3], "Only what was chosen when the person left: precision is now the last")
        #expect(pick.items.prefix(3).map(\.text) == Self.options.reversed().map { CoachText($0, names: nil) })
        #expect(pick.own.map(\.text) == [.words("Patience"), .words("Care")])
    }
}
