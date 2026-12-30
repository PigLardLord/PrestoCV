import PrestoCVApplication
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts

/// Nothing kept beside any CV, for the tests that are not about the coach's records.
struct NoRecords: CoachRecordCopying {
    @concurrent func copyRecord(of original: CVID, to copy: CVID) async throws(CoachRecordFailure) {}
    @concurrent func removeRecord(ofMissing id: CVID) async {}
}

extension EditCVWorkflow {
    init(repository: any CVRepository, ids: any IDGenerator) {
        self.init(repository: repository, ids: ids, records: NoRecords())
    }
}
