import Testing
import PrestoCVPresentation

/// What the editor's bar shows of the save status under the CV's name (#696): the brief statuses, with the mark of a
/// save under way or done; a status that explains a problem stays in the form, in full.
@Suite("Save status in the bar")
struct SaveProgressTests {

    private static let brief: [SaveStatus] = [.saved, .pending, .saving]
    private static let explained: [SaveStatus] = [
        .notEnoughContent, .textTooLong(.summary), .tooManyEntries(.skills), .tooLarge, .unreadable(.email), .conflict,
        .deletedElsewhere, .failed,
    ]

    @Test("saved, unsaved changes and saving are brief", arguments: brief)
    func briefStatuses(_ status: SaveStatus) {
        #expect(status.isBrief)
    }

    @Test("every status that explains a problem is not brief", arguments: explained)
    func explainedStatuses(_ status: SaveStatus) {
        #expect(!status.isBrief)
    }

    @Test("saving shows the mark of a save under way and saved the mark of a save done; no other status has a mark")
    func marks() {
        #expect(SaveStatus.saving.progress == .saving)
        #expect(SaveStatus.saved.progress == .saved)
        for status in [.pending] + Self.explained {
            #expect(status.progress == nil, "\(status)")
        }
    }
}
