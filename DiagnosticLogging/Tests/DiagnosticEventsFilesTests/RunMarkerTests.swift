import DiagnosticEvents
import DiagnosticEventsFiles
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import Synchronization
import Testing

/// Records the folders it protects, and fails when told to.
private final class FolderSpy: RecordFolderProtecting {
    private let calls = Mutex<[URL]>([])
    private let failing: Bool

    init(failing: Bool = false) { self.failing = failing }

    var protected: [URL] { calls.withLock { $0 } }

    func protect(_ folder: URL) throws {
        calls.withLock { $0.append(folder) }
        if failing { throw EventRecordFailure.write }
    }
}

@Suite("The marker of a run")
struct RunMarkerTests {
    private let folder: URL
    private let file: URL
    private let log = RecordingLogger()
    private let protection = FolderSpy()

    init() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("marker-\(UUID().uuidString)", isDirectory: true)
        file = folder.appendingPathComponent("Support", isDirectory: true).appendingPathComponent("running")
    }

    private func marker(_ protection: (any RecordFolderProtecting)? = nil) -> RunMarker {
        RunMarker(file: file, logger: log, protection: protection ?? self.protection)
    }

    private var exists: Bool { FileManager.default.fileExists(atPath: file.path) }

    @Test("a first launch finds no marker, and leaves one")
    func firstLaunch() {
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(marker().begin(isActive: true) == false)
        #expect(exists)
    }

    @Test("a launch after a run that moved to the background finds no marker")
    func cleanEnd() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = marker()
        _ = first.begin(isActive: true)
        first.rest()
        #expect(!exists)

        #expect(marker().begin(isActive: true) == false)
    }

    @Test("a launch after a run that never moved to the background finds the marker: the run ended unexpectedly")
    func unexpectedEnd() {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = marker().begin(isActive: true)

        #expect(marker().begin(isActive: true) == true)
        #expect(exists)
    }

    @Test("a run that comes back to the foreground marks itself again, so that a crash after it is told")
    func marksAgainOnResume() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let run = marker()
        _ = run.begin(isActive: true)
        run.rest()
        run.resume()

        #expect(exists)
        #expect(marker().begin(isActive: true) == true)
    }

    @Test("an app that went to the background while it launched is not marked: the system may end it")
    func restingBeforeBegin() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let run = marker()
        run.rest()

        #expect(run.begin(isActive: true) == false)
        #expect(!exists)
    }

    @Test("a background that ends the app after a clean rest is no crash")
    func killedWhileResting() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let run = marker()
        _ = run.begin(isActive: true)
        run.rest()

        #expect(marker().begin(isActive: true) == false)
    }

    @Test("the folder is kept out of the backup before the marker is written")
    func protectsTheFolder() {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = marker().begin(isActive: true)

        #expect(protection.protected == [file.deletingLastPathComponent()])
    }

    @Test("a folder that cannot be protected leaves no marker, and the failure is logged by its code")
    func protectionFails() throws {
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(marker(FolderSpy(failing: true)).begin(isActive: true) == false)

        #expect(!exists)
        let failed = try #require(log.entry("record.markerFailed"))
        #expect(failed.level == .error)
        #expect(failed.line == "record.markerFailed error=RunMarkerFailure.write")
    }

    @Test("a marker that cannot be removed is logged under its own code, and the next rest removes it", .enabled(if: NSUserName() != "root"))
    func removalFails() throws {
        let support = file.deletingLastPathComponent()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: support.path)
            try? FileManager.default.removeItem(at: folder)
        }
        let run = marker()
        _ = run.begin(isActive: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: support.path)   // the file stays

        run.rest()

        #expect(log.entry("record.markerFailed")?.line == "record.markerFailed error=RunMarkerFailure.remove")
        #expect(exists)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: support.path)
        run.rest()
        #expect(!exists)
    }

    @Test("restoring writes the marker again while the run is in the foreground, and never in the background")
    func restore() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let run = marker()
        _ = run.begin(isActive: true)
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())   // the record was cleared

        run.restore()
        #expect(exists)

        run.rest()
        run.restore()
        #expect(!exists)
    }

    @Test("a run begun in the background reads the marker of the run before, and marks nothing until it is in the foreground")
    func beginInTheBackground() {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = marker().begin(isActive: true)
        let run = marker()

        #expect(run.begin(isActive: false) == true)
        #expect(!exists, "the run before is read, and the mark it left is gone: this run is not in the foreground")

        run.resume()
        #expect(exists)
    }

    @Test("a run that ended leaves no mark, whatever change comes after it")
    func endIsTerminal() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let run = marker()
        _ = run.begin(isActive: true)

        run.end()
        run.resume()
        run.restore()

        #expect(!exists)
        #expect(marker().begin(isActive: true) == false)
    }

    @Test("the marker holds nothing, and the line names no path")
    func holdsNothing() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = marker().begin(isActive: true)

        #expect(try Data(contentsOf: file).isEmpty)
        for entry in log.entries { #expect(!entry.line.contains(folder.path)) }
    }
}
