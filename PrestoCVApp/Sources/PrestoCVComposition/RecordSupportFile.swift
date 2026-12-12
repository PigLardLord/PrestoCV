import DiagnosticEvents
import Foundation
import PrestoCVApplication
import PrestoCVWorkflowPorts

/// The support port over the record (#621, ADR 0043): the file is the report of the device's facts and of the events the
/// record keeps now, in the port's own terms, so that no record type reaches a view model. A record that cannot be read
/// gives the facts only. The copies a mail attaches or the share sheet sends are written by the share files' adapter
/// over `AppPaths.supportShare`, each in a folder of its own, as the export's PDFs are, under one name in English, as the
/// file is.
struct RecordSupportFile: SupportFileReading {
    /// The name of every copy, which the mail and the share sheet show
    static let copyName = "PrestoCV-support.txt"
    /// The name of the copy of a CV the person chose to attach: neutral, never the person's name
    static let cvCopyName = "cv.pdf"

    let record: any EventStoring
    let device: DeviceFacts
    let clock: any TimeSource
    let copies: any ExportFileSharing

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

    @concurrent func copy(of text: String) async throws -> SharedFile {
        try await copies.write(Data(text.utf8), named: Self.copyName)
    }

    @concurrent func copy(ofCV data: Data) async throws -> SharedFile {
        try await copies.write(data, named: Self.cvCopyName)
    }

    @concurrent func remove(_ copy: SharedFile) async {
        await copies.remove(copy)
    }
}
