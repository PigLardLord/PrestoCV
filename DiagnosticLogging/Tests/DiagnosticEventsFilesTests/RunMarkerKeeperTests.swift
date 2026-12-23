import DiagnosticEvents
import DiagnosticEventsFiles
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import Synchronization
import Testing

/// Records the folders it protects, and fails when told to.
private final class Protection: RecordFolderProtecting {
    private let calls = Mutex(0)
    private let failing = Mutex(false)

    var count: Int { calls.withLock { $0 } }

    func fail(_ fails: Bool) { failing.withLock { $0 = fails } }

    func protect(_ folder: URL) throws {
        calls.withLock { $0 += 1 }
        if failing.withLock({ $0 }) { throw EventRecordFailure.write }
    }
}

@Suite("The run marker")
struct RunMarkerKeeperTests {
    private let file: URL
    private let log = RecordingLogger()
    private let protection = Protection()

    init() {
        file = FileManager.default.temporaryDirectory.appendingPathComponent("marker-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("Run", isDirectory: true).appendingPathComponent("phase", isDirectory: false)
    }

    private func keeper() -> RunMarkerKeeper {
        RunMarkerKeeper(file: file, logger: log, protection: protection)
    }

    private func stored() throws -> String {
        try String(contentsOf: file, encoding: .utf8)
    }

    private func put(_ text: String) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    @Test("The first launch finds no earlier run, and marks itself launching")
    func firstLaunch() throws {
        #expect(keeper().begin(isBackground: false) == .none)
        #expect(try stored() == "launching")
    }

    @Test("The app's own marker, with the system's protection, tells the next launch how the run ended")
    func systemProtection() throws {
        let first = RunMarkerKeeper(file: file, logger: log)
        #expect(first.begin(isBackground: false) == .none)
        first.told(.foreground)

        #expect(RunMarkerKeeper(file: file, logger: log).begin(isBackground: true) == .unexpected(.foreground))
        #expect(try stored() == "background")
        #expect(log.entries.isEmpty)
    }

    @Test("A launch in the background marks itself background at once")
    func backgroundLaunch() throws {
        #expect(keeper().begin(isBackground: true) == .none)
        #expect(try stored() == "background")
    }

    /// What the next launch reads after a run that began and was told these phases, as the app lives them
    @Test(
        "The next launch reads how the run ended",
        arguments: [
            ([RunPhase](), PreviousRun.unexpected(.launching)),
            ([.foreground], .unexpected(.foreground)),
            ([.foreground, .background], .systemClosed),
            ([.foreground, .background, .foreground], .unexpected(.foreground)),
            ([.foreground, .ended], .none),
            ([.foreground, .ended, .foreground], .none),
        ]
    )
    func nextLaunch(_ told: [RunPhase], _ expected: PreviousRun) {
        let first = keeper()
        _ = first.begin(isBackground: false)
        for phase in told { first.told(phase) }

        #expect(keeper().begin(isBackground: false) == expected)
    }

    @Test("A prewarmed launch the system then kills reads as the system's close")
    func prewarmKilled() {
        let first = keeper()
        _ = first.begin(isBackground: true)
        first.settled(real: .background)

        #expect(keeper().begin(isBackground: false) == .systemClosed)
    }

    @Test("The state read at ready is written, and a state still inactive writes nothing")
    func settled() throws {
        let marker = keeper()
        _ = marker.begin(isBackground: false)
        marker.settled(real: .foreground)
        #expect(try stored() == "foreground")
        marker.settled(real: nil)
        #expect(try stored() == "foreground")
    }

    @Test("A second begin in one process changes nothing and reads no earlier run")
    func beginOnce() throws {
        try put("foreground")
        let marker = keeper()
        #expect(marker.begin(isBackground: false) == .unexpected(.foreground))
        marker.told(.foreground)
        #expect(marker.begin(isBackground: false) == .none)
        #expect(try stored() == "foreground")
    }

    @Test("A file that is not one of the four tokens reads as no earlier run", arguments: ["", "Foreground", "foreground\n", "crashed", "foreground foreground", "\u{0}"])
    func unknown(_ text: String) throws {
        try put(text)
        #expect(keeper().begin(isBackground: false) == .none)
        #expect(try stored() == "launching")
    }

    @Test("A file far larger than a token reads as no earlier run")
    func tooLarge() throws {
        try put(String(repeating: "foreground", count: 1000))
        #expect(keeper().begin(isBackground: false) == .none)
    }

    @Test("A file that is a folder reads as no earlier run")
    func unreadable() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        #expect(keeper().begin(isBackground: false) == .none)
    }

    @Test("A write that fails is logged as a code and tried again at the next change, even to the same phase")
    func failedWrite() throws {
        protection.fail(true)
        let marker = keeper()
        _ = marker.begin(isBackground: false)
        marker.told(.foreground)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(log.events.allSatisfy { $0 == "record.markerFailed" } && log.events.count >= 2)
        #expect(log.entries.allSatisfy { $0.level == .error && $0.category == LogCategory("record") })

        protection.fail(false)
        marker.told(.foreground)
        #expect(try stored() == "foreground")
    }

    @Test("The folder is protected before the first write only")
    func protectedOnce() {
        let marker = keeper()
        _ = marker.begin(isBackground: false)
        marker.told(.foreground)
        marker.told(.background)
        #expect(protection.count == 1)
    }

    @Test("The marker's folder gets the weaker protection class, and the record keeps complete")
    func protectionClasses() {
        #expect(RunMarkerKeeper.systemProtection.level == .untilFirstUserAuthentication)
        #expect(SystemRecordProtection().level == .complete)
    }

    @Test("The marker is a token and nothing else")
    func onlyTokens() throws {
        let marker = keeper()
        _ = marker.begin(isBackground: false)
        for phase in [RunPhase.foreground, .background, .foreground, .ended] {
            marker.told(phase)
            #expect(["launching", "foreground", "background", "ended"].contains(try stored()))
        }
    }

    @Test("Phases told from many threads at once are written under one lock: the folder is protected once, the token is whole")
    func concurrent() throws {
        let marker = keeper()
        _ = marker.begin(isBackground: false)
        DispatchQueue.concurrentPerform(iterations: 200) { _ in marker.told(.foreground) }
        #expect(protection.count == 1)
        #expect(try stored() == "foreground")
    }

    // A file with no permission is read by root all the same, so the test cannot refuse it there
    @Test("A marker the locked device keeps closed is not overwritten, and the earlier run is told once it can be read", .enabled(if: geteuid() != 0))
    func closedBeforeFirstUnlock() throws {
        try put("foreground")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        let marker = keeper()

        #expect(marker.begin(isBackground: false) == .none)
        marker.told(.background)
        marker.settled(real: .background)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(try stored() == "foreground")
        #expect(marker.takeLateRun() == nil)
        #expect(marker.isUnread)
        #expect(log.entries("record.markerFailed").count == 1, "a refused read is logged once per process")
        #expect(log.entries("record.markerFailed").first?.value("error") == .error(type: "RunMarkerFailure", code: "read"))

        marker.told(.foreground)
        marker.told(.background)

        #expect(marker.takeLateRun() == .unexpected(.foreground))
        #expect(marker.takeLateRun() == nil)
        #expect(try stored() == "background")
    }
}
