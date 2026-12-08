import DiagnosticEvents
import Foundation
import PrestoCVApplication
import PrestoCVWorkflowPorts

/// The support port over the record (#621, ADR 0043): the file is the report of the device's facts and of the events the
/// record keeps now, in the port's own terms, so that no record type reaches a view model. A record that cannot be read
/// gives the facts only.
struct RecordSupportFile: SupportFileReading {
    let record: any EventStoring
    let device: DeviceFacts
    let clock: any TimeSource

    @concurrent func file() async -> SupportFile {
        do throws(EventRecordFailure) {
            let events = try await record.events(at: clock.now())
            return SupportFile(
                text: SupportReport.text(facts: device, events: events), record: events.isEmpty ? .empty : .events(events.count)
            )
        } catch {
            return SupportFile(text: SupportReport.text(facts: device, events: nil), record: .unreadable)
        }
    }

    @concurrent func clear() async throws {
        try await record.clear()
    }
}
