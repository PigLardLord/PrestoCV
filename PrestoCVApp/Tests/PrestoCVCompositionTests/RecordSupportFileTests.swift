import DiagnosticEvents
import DiagnosticEventsFiles
import DiagnosticLogging
import Foundation
import PrestoCVCoreTestSupport
import PrestoCVWorkflowPorts
import Synchronization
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
        /// What Clear does to the device: the real store removes the record's whole folder
        var onClear: @Sendable () -> Void = {}

        func record(_ entry: LogEntry, at time: Date) {}

        func events(at time: Date) async throws(EventRecordFailure) -> [RecordedEvent] {
            guard let kept else { throw .unreadable }
            return kept
        }

        func clear() async throws(EventRecordFailure) {
            onClear()
            if clearFails { throw .write }
        }
    }

    private static let iPad = DeviceFacts(
        appVersion: "1.1", build: "205", systemVersion: "26.5", family: .iPad, model: "iPad16,3"
    )

    /// The share files' port, which keeps each written file in memory and counts the removals.
    private final class Copies: ExportFileSharing {
        private let written = Mutex<[(name: String, bytes: Data)]>([])
        private let removed = Mutex<[SharedFile]>([])

        var files: [(name: String, bytes: Data)] { written.withLock { $0 } }
        var removals: [SharedFile] { removed.withLock { $0 } }

        func write(_ pdf: Data, named fileName: String) async throws -> SharedFile {
            let count = written.withLock { files in
                files.append((fileName, pdf))
                return files.count
            }
            return SharedFile(id: count, url: URL(fileURLWithPath: "/copies/\(count)/\(fileName)", isDirectory: false))
        }

        func remove(_ file: SharedFile) async {
            removed.withLock { $0.append(file) }
        }
    }

    private static func support(_ record: Record, copies: Copies = Copies(), marker: RunMarker? = nil) -> RecordSupportFile {
        let spare = FileManager.default.temporaryDirectory.appendingPathComponent("spare-\(UUID().uuidString)")
        let marker = marker ?? RunMarker(file: spare, logger: SilentLogger())
        return RecordSupportFile(record: record, device: iPad, clock: SteppingClock(), copies: copies, marker: marker)
    }

    @Test("A Clear removes the folder of the record and the mark of the run with it: the run in the foreground is marked again")
    func clearKeepsTheMark() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("clear-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("running")
        let marker = RunMarker(file: file, logger: SilentLogger(), protection: NoProtection())
        _ = marker.begin(isActive: true)
        var record = Record(kept: [])
        record.onClear = { try? FileManager.default.removeItem(at: folder) }

        try await Self.support(record, marker: marker).clear()

        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test("A Clear that fails after it removed the folder still marks the run again")
    func failedClearKeepsTheMark() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("clear-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("running")
        let marker = RunMarker(file: file, logger: SilentLogger(), protection: NoProtection())
        _ = marker.begin(isActive: true)
        var record = Record(kept: [], clearFails: true)
        record.onClear = { try? FileManager.default.removeItem(at: folder) }

        await #expect(throws: EventRecordFailure.write) { try await Self.support(record, marker: marker).clear() }

        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test("A Clear in the background leaves no mark: the app is not in the foreground")
    func clearInTheBackground() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("clear-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("running")
        let marker = RunMarker(file: file, logger: SilentLogger(), protection: NoProtection())
        _ = marker.begin(isActive: true)
        marker.rest()

        try await Self.support(Record(kept: []), marker: marker).clear()

        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    private struct NoProtection: RecordFolderProtecting {
        func protect(_ folder: URL) throws {}
    }

    @Test("A copy holds the text as given, in UTF-8, under the one English name; removing it removes that file")
    func copies() async throws {
        let copies = Copies()
        let support = Self.support(Record(kept: []), copies: copies)
        let text = "App: 1.1 (205)\nSystem: iPadOS 26.5\nDevice: iPad\nEvents: none\n"

        let copy = try await support.copy(of: text)
        await support.remove(copy)

        #expect(copies.files.map { $0.name } == ["PrestoCV-support.txt"])
        #expect(copies.files.map { $0.bytes } == [Data(text.utf8)])
        #expect(copy.url.lastPathComponent == "PrestoCV-support.txt")
        #expect(copies.removals == [copy])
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
