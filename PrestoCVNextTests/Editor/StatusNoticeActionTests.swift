import PrestoCVPresentation
import SwiftUI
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

    @Test("A text too long to save is named by its field's label", arguments: [
        (EditorField.title, String(localized: "editor.field.title")),
        (.fullName, String(localized: "editor.field.fullName")),
        (.professionalTitle, String(localized: "editor.field.professionalTitle")),
        (.email, String(localized: "editor.field.email")),
        (.phone, String(localized: "editor.field.phone")),
        (.location, String(localized: "editor.field.location")),
        (.website, String(localized: "editor.field.website")),
        (.summary, String(localized: "editor.field.summary")),
    ])
    func tooLongNamesTheField(_ field: EditorField, _ label: String) throws {
        let notice = try #require(SaveStatus.textTooLong(field).notice(in: .current))
        #expect(String(localized: notice) == String(localized: "editor.notice.textTooLong.named \(label)"))
    }

    @Test("A text too long in a row of a section names no field")
    func tooLongInARow() throws {
        let notice = try #require(SaveStatus.textTooLong(.experienceRole).notice(in: .current))
        #expect(String(localized: notice) == String(localized: "editor.notice.textTooLong"))
    }
}
