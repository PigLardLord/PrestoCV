import DiagnosticEvents
import DiagnosticLogging
import Foundation
import PrestoCVCoreTestSupport
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVComposition

/// The support port over the record (ADR 0043): the file is the report of the device and of the events kept now, a record
/// that cannot be read gives the device's facts only, and a Clear that fails says so. The events themselves come from the
/// real store in `ScreenFactoryTests`.
@Suite("The support file of the record")
struct RecordSupportFileTests {
    /// A record that holds nothing, or cannot be read (nil), and whose Clear fails when told to.
    private struct Record: EventStoring {
        let kept: [RecordedEvent]?
        var clearFails = false

        func record(_ entry: LogEntry, at time: Date) {}

        func events(at time: Date) async throws(EventRecordFailure) -> [RecordedEvent] {
            guard let kept else { throw .unreadable }
            return kept
        }

        func clear() async throws(EventRecordFailure) {
            if clearFails { throw .write }
        }
    }

    private static let iPad = DeviceFacts(
        appVersion: "1.1", build: "205", systemVersion: "26.5", family: .iPad, model: "iPad16,3"
    )

    private static func support(_ record: Record) -> RecordSupportFile {
        RecordSupportFile(record: record, device: iPad, clock: SteppingClock())
    }

    @Test("An empty record gives the device's facts, its family and never its model, and no event")
    func emptyRecord() async {
        let file = await Self.support(Record(kept: [])).file()

        #expect(file.text == "App: 1.1 (205)\nSystem: iPadOS 26.5\nDevice: iPad\nEvents: none\n")
        #expect(file.record == .empty)
    }

    @Test("A record that cannot be read gives the device's facts only, and is told apart")
    func unreadableRecord() async {
        let file = await Self.support(Record(kept: nil)).file()

        #expect(file.text == "App: 1.1 (205)\nSystem: iPadOS 26.5\nDevice: iPad\nEvents: the record could not be read\n")
        #expect(file.record == .unreadable)
    }

    @Test("A Clear the record could not do throws its failure")
    func failedClear() async {
        await #expect(throws: EventRecordFailure.write) {
            try await Self.support(Record(kept: [], clearFails: true)).clear()
        }
    }

    @Test("The process has one record: a later launch is given the one the first launch made, so two never write one file")
    func oneRecordPerProcess() async throws {
        let settlement = TraceSettlement()
        var made = 0

        _ = settlement.supportRecord { made += 1; return Record(kept: []) }
        let later = settlement.supportRecord { made += 1; return Record(kept: nil) }

        #expect(made == 1)
        #expect(try await later.events(at: Date(timeIntervalSince1970: 0)).isEmpty, "the first launch's record")
    }

    #if os(macOS)
    @Test("On a Mac, this device is a Mac, with macOS and a model of its own")
    func thisMac() {
        let device = DeviceFacts.current

        #expect(device.family == .mac)
        #expect(device.system.hasPrefix("macOS "))
        #expect(!device.model.isEmpty && device.model != "unknown" && device.model != "arm64", "\(device.model)")
    }
    #endif
}
