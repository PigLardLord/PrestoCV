import DiagnosticEvents
import DiagnosticEventsFiles
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import Synchronization
import Testing

extension LogCategory {
    static let sample = LogCategory("sample")
}

/// A time this many minutes after 2026-12-07 00:00 UTC.
private func minute(_ minutes: Double) -> Date {
    Date(timeIntervalSince1970: 1_796_601_600 + minutes * 60)
}

/// An error whose description holds what a person wrote, as an error of the import can.
private struct ReadingFailure: Error, CustomStringConvertible, LocalizedError {
    var description: String { "could not read Zwetschgenkuchen at ada@example.com" }
    var errorDescription: String? { description }
}

/// A failure with a code chosen in code.
private enum SampleFailure: LoggableError {
    case broken

    var logCode: StaticString { "broken" }
}

/// Records the folders it protects, and fails when told to.
private final class ProtectionSpy: RecordFolderProtecting {
    private let calls = Mutex<[URL]>([])
    private let failing = Mutex(false)

    var protected: [URL] { calls.withLock { $0 } }

    func fail(_ fails: Bool) {
        failing.withLock { $0 = fails }
    }

    func protect(_ folder: URL) throws {
        calls.withLock { $0.append(folder) }
        if failing.withLock({ $0 }) { throw EventRecordFailure.write }
    }
}

@Suite("The record's file")
struct EventFileStoreTests {
    private let folder: URL
    private let file: URL
    private let log = RecordingLogger()
    private let protection = ProtectionSpy()

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("record-\(UUID().uuidString)", isDirectory: true)
        file = folder.appendingPathComponent("Support", isDirectory: true).appendingPathComponent("record.json")
    }

    private func store() -> EventFileStore {
        EventFileStore(file: file, logger: log, protection: protection)
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func stored() throws -> String {
        try String(contentsOf: file, encoding: .utf8)
    }

    /// Which file stands at the record's place, and when it was last written: known without reading it, so also while
    /// the device is locked. A record replaced whole is another file.
    private func identity() throws -> [String] {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        return try [FileAttributeKey.systemFileNumber, .size, .modificationDate].map { key in
            String(describing: try #require(attributes[key]))
        }
    }

    /// Forbids what the system forbids a locked device: reading the record's file, or removing what the folder holds.
    private func forbid(readingTheFile: Bool = false, removingTheFolder: Bool = false) throws {
        if readingTheFile { try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path) }
        if removingTheFolder {
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: file.deletingLastPathComponent().path)
        }
    }

    /// Gives back what `forbid` took, as far as it exists.
    private func allow() {
        for (url, mode) in [(folder, 0o755), (file.deletingLastPathComponent(), 0o755), (file, 0o644)] where FileManager.default.fileExists(atPath: url.path) {
            do {
                try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
            } catch {
                Issue.record("\(url.lastPathComponent) stays forbidden: \(error)")
            }
        }
    }

    private func clean() {
        allow()
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            // Nothing was written
        }
    }

    // MARK: Keeping

    @Test("A store makes nothing until an entry comes, then the folder, protected once, and the file")
    func theFolderComesWithTheFirstEntry() async throws {
        defer { clean() }
        let store = store()

        await store.flush()
        #expect(!FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
        #expect(try await store.events(at: minute(0)).isEmpty)

        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(0))
        store.record(LogEntry(level: .error, category: .sample, event: "sample.again", fields: []), at: minute(1))
        await store.flush()

        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(protection.protected == [file.deletingLastPathComponent()])
    }

    @Test("The file is the events as JSON, keys sorted, times in minutes, and another store reads them back")
    func theFileReadsBack() async throws {
        defer { clean() }
        let first = store()
        first.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: [
            .token("kind", "text"), .error(SampleFailure.broken), .duration("elapsed", .microseconds(12_340)), .count("pages", 2),
            .flag("partial", false),
        ]), at: minute(0.5))
        await first.flush()

        #expect(try stored() == #"{"events":[{"category":"sample","count":1,"event":"sample.failed","fields":["#
            + #"{"key":"kind","kind":"token","word":"text"},{"code":"broken","key":"error","kind":"error","word":"SampleFailure"},"#
            + #"{"key":"elapsed","kind":"duration","number":12340},{"key":"pages","kind":"count","number":2},"#
            + #"{"flag":false,"key":"partial","kind":"flag"}],"first":29943360,"last":29943360,"level":"error"}],"schemaVersion":1}"#)
        let again = try await store().events(at: minute(1))
        #expect(again == (try await first.events(at: minute(1))))
        #expect(again.count == 1)
    }

    @Test("A new store adds to the record an earlier one wrote, under its bounds")
    func aLaterStoreAddsToTheRecord() async throws {
        defer { clean() }
        let first = store()
        for index in 0..<99 {
            first.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: [.count("index", index)]), at: minute(0))
        }
        await first.flush()

        let second = store()
        second.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: [.count("index", 0)]), at: minute(2))
        second.record(LogEntry(level: .error, category: .sample, event: "sample.new", fields: []), at: minute(3))
        second.record(LogEntry(level: .error, category: .sample, event: "sample.newer", fields: []), at: minute(4))

        let events = try await second.events(at: minute(5))
        #expect(events.count == 100)
        #expect(events.suffix(3).map(\.event.text) == ["sample.failed", "sample.new", "sample.newer"])
        #expect(events.suffix(3).first?.count == 2)
        #expect(events.first?.fields.first?.value == .count(2))
    }

    // MARK: What it never keeps

    @Test("No identifier and no word of an error's description reach the file or the support file")
    func nothingFreeIsKept() async throws {
        defer { clean() }
        let cv = try #require(UUID(uuidString: "6F1C2A3B-4D5E-4F60-8A9B-0C1D2E3F4A5B"))
        let store = store()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: [
            .count("pages", 2), .duration("elapsed", .milliseconds(3)), .flag("partial", true), .token("kind", "pdf"),
            .identifier("cv", cv), .error(ReadingFailure()),
        ]), at: minute(0))
        await store.flush()

        let report = SupportReport.text(
            facts: DeviceFacts(appVersion: "1.1", build: "205", systemVersion: "26.5", family: .iPhone, model: "iPhone17,1"),
            events: try await store.events(at: minute(1))
        )
        for text in [try stored(), report] {
            for marker in ["Zwetschgenkuchen", "example.com", cv.uuidString, cv.uuidString.lowercased(), "6F1C2A3B"] {
                #expect(!text.contains(marker), "\(marker) is kept")
            }
        }
        #expect(report.contains("sample.failed pages=2 elapsed=3.0ms partial=true kind=pdf error=ReadingFailure\n"))
    }

    // MARK: A file that does not read

    @Test("A file that does not read as a record is reported and listed as unreadable, and the next entry replaces it", arguments: [
        "not json",
        #"{"schemaVersion":2,"events":[]}"#,
        #"{"schemaVersion":1,"events":[{"level":"warning","category":"sample","event":"sample.failed","fields":[],"first":1,"last":1,"count":1}]}"#,
        #"{"schemaVersion":1,"events":[{"level":"error","category":"sample","event":"Lena Hartmann","fields":[],"first":1,"last":1,"count":1}]}"#,
        #"{"schemaVersion":1,"events":[{"level":"error","category":"sample","event":"sample.failed","fields":[{"key":"name","kind":"token","word":"ada@example.com"}],"first":1,"last":1,"count":1}]}"#,
        #"{"schemaVersion":1,"events":[{"level":"error","category":"sample","event":"sample.failed","fields":[{"key":"name","kind":"text","word":"Ada"}],"first":1,"last":1,"count":1}]}"#,
        #"{"schemaVersion":1,"events":[{"level":"error","category":"sample","event":"sample.failed","fields":[{"key":"n","kind":"count","number":1,"word":"Ada"}],"first":1,"last":1,"count":1}]}"#,
        #"{"schemaVersion":1,"events":[{"level":"error","category":"sample","event":"sample.failed","fields":[],"first":1,"last":1,"count":0}]}"#,
        #"{"schemaVersion":1,"events":[{"level":"error","category":"sample","event":"sample.failed","fields":[],"first":5,"last":1,"count":1}]}"#,
    ])
    func unreadableFiles(text: String) async throws {
        defer { clean() }
        try write(text)
        let store = store()

        await #expect(throws: EventRecordFailure.unreadable) { try await store.events(at: minute(0)) }
        #expect(log.events == ["record.readFailed"])
        #expect(try stored() == text, "The file is left as it is")

        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(0))
        #expect(try await store.events(at: minute(1)).map(\.event.text) == ["sample.failed"])
    }

    @Test("A file with more events than the record keeps, or larger than it can be, does not read")
    func overlargeFiles() async throws {
        defer { clean() }
        let event = #"{"level":"error","category":"sample","event":"sample.failed","fields":[],"first":1,"last":1,"count":1}"#
        for text in [
            #"{"schemaVersion":1,"events":["# + Array(repeating: event, count: 101).joined(separator: ",") + "]}",
            #"{"schemaVersion":1,"events":[],"pad":""# + String(repeating: " ", count: 2_200_000) + #""}"#,
        ] {
            try write(text)
            await #expect(throws: EventRecordFailure.unreadable) { try await store().events(at: minute(0)) }
        }
    }

    // MARK: Failures and clearing

    @Test("A write that fails is logged to the store's logger, never into the record, and the events stay to be written")
    func aFailedWriteStaysOut() async throws {
        defer { clean() }
        protection.fail(true)
        let store = store()

        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(0))
        await store.flush()

        #expect(log.events == ["record.writeFailed"])
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(try await store.events(at: minute(1)).map(\.event.text) == ["sample.failed"])

        protection.fail(false)
        await store.flush()
        #expect(FileManager.default.fileExists(atPath: file.path), "The next drain writes what waited")
        #expect(try await self.store().events(at: minute(1)).map(\.event.text) == ["sample.failed"])
    }

    @Test("Clear removes the file and what waited to be written, and the record is empty")
    func clearEmptiesTheRecord() async throws {
        defer { clean() }
        let store = store()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(0))
        await store.flush()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.later", fields: []), at: minute(1))

        try await store.clear()

        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(try await store.events(at: minute(2)).isEmpty)
        #expect(try await self.store().events(at: minute(2)).isEmpty)
    }

    @Test("Clear empties a record that does not read")
    func clearRemovesAnUnreadableFile() async throws {
        defer { clean() }
        try write("not json")
        let store = store()

        try await store.clear()

        #expect(try await store.events(at: minute(0)).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("Clear removes every file of the record's folder, a temporary file a killed write left included, and the next write protects the folder again")
    func clearLeavesNothingBehind() async throws {
        defer { clean() }
        let store = store()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(0))
        await store.flush()
        let stray = file.deletingLastPathComponent().appendingPathComponent(".record.json.tmp-1234")
        try Data(#"{"events":"kept after a Clear"}"#.utf8).write(to: stray)

        try await store.clear()

        #expect(!FileManager.default.fileExists(atPath: stray.path))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path)) ?? []
        #expect(left.isEmpty, "\(left) stay")

        store.record(LogEntry(level: .error, category: .sample, event: "sample.again", fields: []), at: minute(1))
        await store.flush()
        #expect(protection.protected == [file.deletingLastPathComponent(), file.deletingLastPathComponent()])
    }

    @Test("A Clear that cannot remove the record throws, and keeps what was recorded and not written", .enabled(if: geteuid() != 0))
    func aFailedClearKeepsTheEntries() async throws {
        defer { clean() }
        let first = store()
        first.record(LogEntry(level: .error, category: .sample, event: "sample.first", fields: []), at: minute(0))
        await first.flush()
        let second = store()
        try forbid(readingTheFile: true)                        // the locked device: the entries wait, unmerged
        second.record(LogEntry(level: .error, category: .sample, event: "sample.waiting", fields: []), at: minute(1))
        await second.flush()
        try forbid(removingTheFolder: true)

        await #expect(throws: EventRecordFailure.write) { try await second.clear() }

        allow()
        #expect(try await second.events(at: minute(2)).map(\.event.text) == ["sample.first", "sample.waiting"])
        #expect(log.events.filter { $0 == "record.writeFailed" }.count == 1)
    }

    // MARK: Forgetting what expired

    private static let fifteenDays = 15.0 * 24 * 60

    @Test("Reading a record of expired events only removes them from the file, and a new store finds nothing even at the old time")
    func expiredEventsAreErasedWhenRead() async throws {
        defer { clean() }
        let first = store()
        first.record(LogEntry(level: .error, category: .sample, event: "sample.old", fields: []), at: minute(0))
        await first.flush()

        #expect(try await first.events(at: minute(Self.fifteenDays)).isEmpty)

        #expect(!FileManager.default.fileExists(atPath: file.path), "No expired byte stays in the file")
        #expect(try await store().events(at: minute(1)).isEmpty, "A new store reads no expired event, whatever the time it asks")
    }

    @Test("Reading rewrites the file with the events still current, and a new store reads those")
    func expiredEventsAreDroppedFromTheFile() async throws {
        defer { clean() }
        let first = store()
        first.record(LogEntry(level: .error, category: .sample, event: "sample.old", fields: []), at: minute(0))
        first.record(LogEntry(level: .error, category: .sample, event: "sample.new", fields: []), at: minute(10))
        await first.flush()

        #expect(try await first.events(at: minute(14 * 24 * 60 + 5)).map(\.event.text) == ["sample.new"])

        #expect(try await store().events(at: minute(1)).map(\.event.text) == ["sample.new"], "The old event is gone from the file")
        #expect(!(try stored()).contains("sample.old"))
    }

    @Test("A prune that cannot be written throws, so that the screen does not call the record empty, and a later read writes it")
    func aFailedPruneThrows() async throws {
        defer { clean() }
        let first = store()
        first.record(LogEntry(level: .error, category: .sample, event: "sample.old", fields: []), at: minute(0))
        first.record(LogEntry(level: .error, category: .sample, event: "sample.new", fields: []), at: minute(10))
        await first.flush()
        protection.fail(true)
        let reopened = store()
        let later = minute(14 * 24 * 60 + 5)

        await #expect(throws: EventRecordFailure.write) { try await reopened.events(at: later) }
        #expect(try stored().contains("sample.old"), "The file is as it was")

        protection.fail(false)
        #expect(try await reopened.events(at: later).map(\.event.text) == ["sample.new"])
        #expect(!(try stored()).contains("sample.old"))
    }

    // MARK: Bounds on what is written

    @Test("An event that came with an earlier time than the one kept is written, and a new store reads it back")
    func anEarlierRepeatReadsBack() async throws {
        defer { clean() }
        let store = store()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(5))
        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(3))
        await store.flush()

        let events = try await self.store().events(at: minute(6))

        #expect(events.map(\.count) == [2])
        #expect(events.first?.first == minute(3))
        #expect(events.first?.last == minute(5))
    }

    @Test("An entry with more fields than the record reads back is written with the first ones, and a new store reads it back")
    func anEntryWithManyFieldsReadsBack() async throws {
        defer { clean() }
        let store = store()
        store.record(LogEntry(
            level: .error, category: .sample, event: "sample.failed", fields: (0..<40).map { LogField.count("field", $0) }
        ), at: minute(0))
        await store.flush()

        let events = try await self.store().events(at: minute(1))

        #expect(events.count == 1)
        #expect(events.first?.fields.count == 32)
        #expect(events.first?.fields.last?.value == .count(31))
    }

    // MARK: Many callers, and a device that locks

    @Test("Entries recorded from many tasks at once are all counted")
    func entriesFromManyTasks() async throws {
        defer { clean() }
        let store = store()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    for _ in 0..<10 {
                        store.record(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: []), at: minute(0))
                    }
                }
            }
        }
        await store.flush()

        let events = try await self.store().events(at: minute(1))
        #expect(events.map(\.count) == [80])
        #expect(log.events.isEmpty)
    }

    @Test("A Clear removes what came before it and none of what comes after it")
    func clearAgainstEntriesInFlight() async throws {
        defer { clean() }
        let store = store()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.before", fields: []), at: minute(0))

        try await store.clear()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.after", fields: []), at: minute(1))

        #expect(try await store.events(at: minute(2)).map(\.event.text) == ["sample.after"])
    }

    @Test(
        "A record the locked device keeps closed is left as it is, the entries wait, and the failure is logged once, not at every try",
        .enabled(if: geteuid() != 0)
    )
    func aLockedDeviceKeepsTheRecordForNow() async throws {
        defer { clean() }
        let earlier = store()
        earlier.record(LogEntry(level: .error, category: .sample, event: "sample.earlier", fields: []), at: minute(0))
        await earlier.flush()
        let before = try identity()
        try forbid(readingTheFile: true)
        let store = store()

        store.record(LogEntry(level: .error, category: .sample, event: "sample.one", fields: []), at: minute(1))
        await store.flush()
        store.record(LogEntry(level: .error, category: .sample, event: "sample.two", fields: []), at: minute(2))
        await store.flush()
        await #expect(throws: EventRecordFailure.unreadable) { try await store.events(at: minute(3)) }
        #expect(log.events == ["record.readFailed"])

        // Compared while the device is locked: once it is not, the store may write the waiting entries at any moment
        let now = try identity()
        #expect(now == before, "The file is left as it is")
        allow()
        #expect(try await store.events(at: minute(3)).map(\.event.text) == ["sample.earlier", "sample.one", "sample.two"])
        #expect(log.events == ["record.readFailed"])
    }

    @Test("A write that keeps failing is logged once, and again when it fails after it worked")
    func aFailingWriteIsLoggedOnce() async throws {
        defer { clean() }
        protection.fail(true)
        let store = store()

        store.record(LogEntry(level: .error, category: .sample, event: "sample.one", fields: []), at: minute(0))
        await store.flush()
        await store.flush()
        #expect(log.events == ["record.writeFailed"])

        protection.fail(false)
        await store.flush()
        try await store.clear()
        protection.fail(true)
        store.record(LogEntry(level: .error, category: .sample, event: "sample.two", fields: []), at: minute(1))
        await store.flush()
        #expect(log.events == ["record.writeFailed", "record.writeFailed"])
    }
}
