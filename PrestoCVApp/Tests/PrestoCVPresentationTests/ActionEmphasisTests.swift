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

    @Test("The way to take is always the last button of its notice, so that it stays in one place")
    func theWayToTakeComesLast() {
        for status in everySaveStatus() {
            let actions = status.statusActions
            guard let index = actions.firstIndex(where: { $0.emphasis == .preferred }) else { continue }
            #expect(index == actions.count - 1, "\(status): \(actions)")
        }
        for status in [OpeningStatus.failed, .missing, .opening, .open] {
            let actions = status.actions
            guard let index = actions.firstIndex(where: { $0.emphasis == .preferred }) else { continue }
            #expect(index == actions.count - 1, "\(status): \(actions)")
        }
    }

    @Test("A notice of the editor offers its ways in a fixed order, the way to take last", arguments: [
        (SaveStatus.conflict, [StatusAction.reload, .saveAsCopy]),
        (.deletedElsewhere, [.discard, .saveAsCopy]),
        (.failed, [.retry]),
    ])
    func statusOrder(_ status: SaveStatus, _ expected: [StatusAction]) {
        #expect(status.statusActions == expected)
    }

    @Test("An editor that could not read its CV offers Close, which drops nothing, then Try again as the way to take")
    func failedOpening() {
        let actions = OpeningStatus.failed.actions
        #expect(actions == [.close, .retry])
        #expect(actions.map(\.emphasis) == [.standard, .preferred])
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
