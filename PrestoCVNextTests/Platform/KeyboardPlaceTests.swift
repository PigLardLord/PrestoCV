import Testing

/// When the keyboard counts as down. The orders are UIKit's own, read in the simulator's log of 29 December 2026.
@Suite("Where the keyboard is, from its notices")
struct KeyboardPlaceTests {
    @Test("Before any notice the keyboard is down")
    func startsDown() {
        #expect(KeyboardPlace().isDown)
    }

    @Test("A keyboard that comes and goes is down at its did-hide, not before")
    func comesAndGoes() {
        #expect(places(after: [.willShow, .didShow, .willHide, .didHide]) == [false, false, false, true])
    }

    /// The order that let a turn pass half a second too early: the next test's bar folded at the last "did hide".
    @Test("The did-hide of a way down cut short, come after the next did-show, does not count")
    func lateDidHide() {
        #expect(
            places(after: [.willShow, .didShow, .didHide, .willHide, .didHide]) == [false, false, false, false, true])
    }

    @Test("A way down that turns back up is not over at the did-hide it leaves behind")
    func turnsBack() {
        #expect(
            places(after: [.willShow, .willHide, .willShow, .didHide, .didShow, .willHide, .didHide])
                == [false, false, false, false, false, false, true])
    }

    @Test("A did-show that comes late, on the way down, does not end it")
    func lateDidShow() {
        #expect(places(after: [.willShow, .willHide, .didShow, .didHide]) == [false, false, false, true])
    }

    @Test("A will-hide with no will-show before it is a way down too")
    func hidesUnannounced() {
        #expect(places(after: [.willHide, .didHide]) == [false, true])
    }

    /// Whether the keyboard is down after each of the notices.
    private func places(after notices: [KeyboardPlace.Notice]) -> [Bool] {
        var place = KeyboardPlace()
        return notices.map { notice in
            place.hear(notice)
            return place.isDown
        }
    }
}
