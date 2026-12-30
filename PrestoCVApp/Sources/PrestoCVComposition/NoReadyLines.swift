import PrestoCVDomain
import PrestoCVWorkflowPorts

/// No ready lines for any trade: what the app offers until the phrase bank is composed (ADR 0048), so the editor shows
/// neither their card nor their page (#720).
struct NoReadyLines: ReadyLinesOffering {
    @concurrent func offer(for cv: CVID, job: EntryID?, qualifications: [String: Bool]) async -> ReadyLinesOffer {
        .none
    }
}
