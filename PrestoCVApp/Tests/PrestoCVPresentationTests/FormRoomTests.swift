import Testing
import PrestoCVPresentation

/// The room the form shows its rows in shrinks when the keyboard or the Done bar comes up, and a row just added is then
/// brought into view. The form's insets may wobble by a fraction of a point in rounding (372.00000000000006 for 372, as
/// once while the bar's large title grew): that is no change of room, and the form stays where the person took it
/// (#641).
@Suite("The room of the form's rows")
struct FormRoomTests {

    @Test("a change of room counts from one point")
    func leastChangeIsOnePoint() {
        #expect(EditorChrome.leastChangeOfRoom == 1)
    }

    @Test("the keyboard coming up shrinks the room, and so does a single point")
    func keyboardShrinksTheRoom() {
        #expect(EditorChrome.roomShrank(from: 840, to: 502))
        #expect(EditorChrome.roomShrank(from: 796, to: 795))
    }

    @Test("a fraction of a point, a rounding of the insets, is no change of room")
    func wobbleIsNoChange() {
        #expect(!EditorChrome.roomShrank(from: 502.0, to: 501.99999999999994))
        #expect(!EditorChrome.roomShrank(from: 502, to: 501.5))
    }

    @Test("room that grows or stays has not shrunk")
    func growingIsNoShrink() {
        #expect(!EditorChrome.roomShrank(from: 502, to: 840))
        #expect(!EditorChrome.roomShrank(from: 502, to: 502))
    }

    @Test("a room that is not a number never counts as shrinking")
    func notANumberIsNoShrink() {
        #expect(!EditorChrome.roomShrank(from: .nan, to: 502))
        #expect(!EditorChrome.roomShrank(from: 502, to: .nan))
        #expect(!EditorChrome.roomShrank(from: .nan, to: .nan))
        #expect(!EditorChrome.roomShrank(from: .infinity, to: .infinity))
    }

    @Test("an infinite room shrinks only when it ends finite, and an unbounded one grows")
    func infiniteRooms() {
        #expect(EditorChrome.roomShrank(from: .infinity, to: 502))
        #expect(!EditorChrome.roomShrank(from: 502, to: .infinity))
        #expect(EditorChrome.roomShrank(from: 502, to: -.infinity))
    }

    @Test("a negative room shrinks and stays by the same rule as any other")
    func negativeRooms() {
        #expect(EditorChrome.roomShrank(from: -10, to: -20))
        #expect(!EditorChrome.roomShrank(from: -20, to: -10))
        #expect(!EditorChrome.roomShrank(from: -10, to: -10.5))
        #expect(EditorChrome.roomShrank(from: 0, to: -1))
    }
}
