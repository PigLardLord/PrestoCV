import PrestoCVDomain
import PrestoCVWorkflowPorts

/// No ready line for any CV, for the tests that are not about them.
struct NoReadyLinesOffered: ReadyLinesOffering {
    @concurrent
    func offer(
        for cv: CVID, in language: DocumentLanguage?, job: EntryID?, qualifications: [String: Bool?]
    ) async -> ReadyLinesOffer { .none }

    @concurrent
    func keep(_ answer: ChangedAnswer, for cv: CVID) async throws(CoachRecordFailure) {}
}
