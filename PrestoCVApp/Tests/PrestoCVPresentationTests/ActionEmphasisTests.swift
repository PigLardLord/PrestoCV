import Testing
@testable import PrestoCVPresentation

/// The ways on a notice or a screen offers show which one is safe (#643, HIG: Buttons): a way that drops what the person
/// made is destructive and never the way to take; the way that keeps it is the preferred one, at most one per notice.
@Suite("Emphasis of the ways on")
struct ActionEmphasisTests {

    /// What each way of the editor's notice does to the text typed here.
    @Test("Reload and Discard drop the changes made here; Save as a copy and Retry keep them and are the way to take",
          arguments: [
        (StatusAction.reload, ActionEmphasis.destructive),
        (.discard, .destructive),
        (.saveAsCopy, .preferred),
        (.retry, .preferred),
    ])
    func statusActionEmphasis(_ action: StatusAction, _ expected: ActionEmphasis) {
        #expect(action.emphasis == expected)
    }

    @Test("Every notice of the editor offers at most one way to take, and one beside any way that drops the changes")
    func everyNoticeShowsTheSafeWay() {
        for status in everySaveStatus() {
            let emphases = status.statusActions.map(\.emphasis)
            #expect(emphases.filter { $0 == .preferred }.count <= 1, "\(status): \(emphases)")
            if emphases.contains(.destructive) {
                #expect(emphases.contains(.preferred), "\(status) offers a safe way beside the destructive one: \(emphases)")
            }
        }
    }

    @Test("A notice that offers a choice names the way to take", arguments: [SaveStatus.conflict, .deletedElsewhere])
    func choiceHasAWayToTake(_ status: SaveStatus) {
        let preferred = status.statusActions.filter { $0.emphasis == .preferred }
        #expect(preferred == [.saveAsCopy])
    }

    @Test("An editor that could not read its CV offers Try again as the way to take, then Close, which drops nothing")
    func failedOpening() {
        let actions = OpeningStatus.failed.actions
        #expect(actions == [.retry, .close])
        #expect(actions.map(\.emphasis) == [.preferred, .standard])
    }

    @Test("An editor whose CV is gone offers Close alone, and an editor that opens or is open offers nothing",
          arguments: [
        (OpeningStatus.missing, [OpeningAction.close]),
        (.opening, []),
        (.open, []),
    ])
    func otherOpenings(_ status: OpeningStatus, _ expected: [OpeningAction]) {
        #expect(status.actions == expected)
        #expect(status.actions.allSatisfy { $0.emphasis == .standard })
    }
}
