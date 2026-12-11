import PrestoCVPresentation
import Testing
@testable import PrestoCV

/// The buttons of the editor's notice (#643, HIG: Buttons): each way on takes the look of its emphasis, so that the way
/// that drops the text typed here is red and the way that keeps it is filled.
@Suite("The buttons of the editor's notice: the look of each way on")
@MainActor
struct StatusNoticeActionTests {

    @Test("Each way on gets the look of its emphasis", arguments: [
        (StatusAction.reload, ButtonEmphasis.destructive),
        (.discard, .destructive),
        (.saveAsCopy, .preferred),
        (.retry, .preferred),
    ])
    func look(_ action: StatusAction, _ expected: ButtonEmphasis) {
        #expect(action.noticeAction {}.emphasis == expected)
    }

    @Test("Each notice's way to take is the filled button, and no way that drops the text is", arguments: [
        SaveStatus.conflict, .deletedElsewhere, .failed,
    ])
    func filledIsTheWayToTake(_ status: SaveStatus) {
        let looks = status.statusActions.map { $0.noticeAction {}.emphasis }
        #expect(looks.filter { $0 == .preferred }.count == 1, "\(status): \(looks)")
        #expect(looks.last == .preferred, "\(status): \(looks)")
    }
}
