import DiagnosticEvents
import DiagnosticEventsFiles
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import Observation
import PrestoCVPresentation
import Testing
@testable import PrestoCVComposition

/// The app's phase, as the platform layer would tell it: the test says what the state is and fires each change
@MainActor
final class FakePhases: ApplicationPhases {
    var state: ApplicationPhase
    var launchesInBackground: Bool
    private(set) var observers = 0
    private var change: (@Sendable (ApplicationPhase) -> Void)?

    /// - Parameter prewarmed: whether the system says the launch is a prewarm, which is no matter of `state`
    init(_ state: ApplicationPhase, prewarmed: Bool = false) {
        self.state = state
        launchesInBackground = prewarmed
    }

    func current() -> ApplicationPhase { state }

    func observe(_ change: @escaping @Sendable (ApplicationPhase) -> Void) {
        observers += 1
        self.change = change
    }

    /// The system tells a change, and the app is in that state from then on
    func fire(_ phase: ApplicationPhase) {
        if phase != .inactive && phase != .terminating { state = phase }
        change?(phase)
    }
}

/// The counterexamples of #674 through the holder: the run marker starts with it, listens for the whole process, and is told
/// the app's real state when the launch settles. Each test reads the marker file, which is what the next launch reads.
@MainActor
@Suite("The run marker through the holder")
struct RunMarkerHolderTests {
    private let paths = CompositionTests.paths()
    private let log = RecordingLogger()

    private func marker() -> RunMarkerKeeper {
        RunMarkerKeeper(file: paths.runMarker, logger: log)
    }

    private func holder(_ script: CompositionHolderTests.ScriptedLaunch, _ phases: FakePhases) -> CompositionHolder {
        CompositionHolder(marker: marker(), phases: phases, launch: { await script.launch($0) })
    }

    private func token() throws -> String {
        try String(contentsOf: paths.runMarker, encoding: .utf8)
    }

    private func settled(_ holder: CompositionHolder) async {
        for await launching in Observations({ if case .launching = holder.phase { true } else { false } }) where !launching {
            return
        }
    }

    /// Starts the holder and waits until its launch is running, so that the test can tell the phases a launch lives through
    private func running(_ holder: CompositionHolder, _ script: CompositionHolderTests.ScriptedLaunch) async {
        holder.start()
        await script.nextLaunchBegan()
    }

    private func finish(_ holder: CompositionHolder, _ script: CompositionHolderTests.ScriptedLaunch) async {
        script.release()
        await settled(holder)
    }

    private func ready(log: any DiagnosticLogger) async throws -> CompositionState {
        let compile = CompositionTests.counting(CompositionTests.CompileCounter())
        let state = await Composition.make(CompositionTests.inputs(paths, log: log, compileRules: compile))
        guard case .ready = state else { throw CompositionHolderTests.NotReady(state: "\(state)") }
        return state
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(at: paths.temporary)
    }

    @Test("The marker starts in the step of start(), before the launch's first await, and the app's phase is observed once")
    func startsBeforeTheFirstAwait() throws {
        defer { cleanUp() }
        let phases = FakePhases(.inactive)
        let holder = holder(CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)]), phases)

        holder.start()

        #expect(try token() == "launching")
        #expect(phases.observers == 1)
    }

    @Test("Counterexample 1: a quick background then active leaves the run in use, and active then background the run away")
    func quickChanges() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.active)
        let holder = holder(script, phases)
        await running(holder, script)
        await finish(holder, script)

        phases.fire(.background)
        phases.fire(.active)
        #expect(try token() == "foreground")
        phases.fire(.inactive)
        phases.fire(.background)
        #expect(try token() == "background")
    }

    @Test("Counterexample 2: an active told while the launch awaits is kept")
    func activeDuringTheLaunch() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.inactive)
        let holder = holder(script, phases)
        await running(holder, script)

        phases.fire(.active)
        #expect(try token() == "foreground")
        await finish(holder, script)

        #expect(try token() == "foreground")
    }

    @Test("Counterexamples 3 and 5: a launch in the background is never marked in use before, or while, the app is ready")
    func backgroundLaunch() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.background, prewarmed: true)
        let holder = holder(script, phases)

        await running(holder, script)
        #expect(try token() == "background")
        await finish(holder, script)
        #expect(try token() == "background")

        phases.fire(.active)
        #expect(try token() == "foreground")
    }

    @Test("A normal launch is launching whatever the state is at App.init, so a kill before the first activation is told")
    func normalLaunchBeforeActivation() throws {
        defer { cleanUp() }
        for state in [ApplicationPhase.inactive, .background] {
            let holder = holder(CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)]), FakePhases(state))
            holder.start()
            #expect(try token() == "launching")
            try? FileManager.default.removeItem(at: paths.runMarker)
        }
    }

    @Test("Counterexample 4: nothing told after the quit writes the marker again")
    func afterTheQuit() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.active)
        let holder = holder(script, phases)
        await running(holder, script)
        await finish(holder, script)

        phases.fire(.terminating)
        phases.fire(.active)
        phases.fire(.background)

        #expect(try token() == "ended")
    }

    @Test("Counterexample 6: background then active before the sequencer could exist: the app is in use at ready")
    func backgroundThenActiveDuringTheLaunch() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.inactive)
        let holder = holder(script, phases)
        await running(holder, script)

        phases.fire(.background)
        phases.fire(.active)
        await finish(holder, script)

        #expect(try token() == "foreground")
    }

    @Test("Counterexample 6: a change told before anything listened is read from the app's state when the launch settles")
    func missedChange() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.inactive)
        let holder = holder(script, phases)
        await running(holder, script)

        phases.state = .active
        await finish(holder, script)

        #expect(try token() == "foreground")
    }

    @Test("Counterexample 7: a quit during the launch ends the run, and the launch that settles does not undo it")
    func quitDuringTheLaunch() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.active)
        let holder = holder(script, phases)
        await running(holder, script)

        phases.fire(.terminating)
        #expect(try token() == "ended")
        await finish(holder, script)

        #expect(try token() == "ended")
    }

    @Test("Counterexample 8: a quit with no window ever shown ends the run, once observed by the process and not a view")
    func quitWithNoWindow() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable), .failed(.storeUnavailable)])
        let phases = FakePhases(.active)
        let holder = holder(script, phases)
        await running(holder, script)
        await finish(holder, script)
        holder.start()
        holder.retry()
        await script.nextLaunchBegan()
        await finish(holder, script)

        phases.fire(.terminating)

        #expect(phases.observers == 1)
        #expect(try token() == "ended")
    }

    @Test("Inactive changes nothing")
    func inactive() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable)])
        let phases = FakePhases(.active)
        let holder = holder(script, phases)
        await running(holder, script)
        await finish(holder, script)

        phases.fire(.inactive)

        #expect(try token() == "foreground")
    }

    @Test("A run that ended while in use is told once, by the first ready composition, with the phase and nothing else")
    func previousRunIsTold() async throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: paths.runMarker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("foreground".utf8).write(to: paths.runMarker)
        let appLog = RecordingLogger()
        let script = CompositionHolderTests.ScriptedLaunch([.failed(.storeUnavailable), try await ready(log: appLog)])
        let holder = holder(script, FakePhases(.active))
        await running(holder, script)
        await finish(holder, script)
        #expect(appLog.entries("launch.previousEnded").isEmpty)

        holder.retry()
        await script.nextLaunchBegan()
        await finish(holder, script)
        guard case .ready = holder.phase else { Issue.record("expected ready"); return }

        let told = appLog.entries("launch.previousEnded")
        #expect(told.count == 1)
        #expect(told.first?.level == .notice)
        #expect(told.first?.line == "launch.previousEnded phase=foreground")
    }

    @Test("A run that ended in the background is info, which the support file does not keep")
    func systemClosedIsInfo() async throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: paths.runMarker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("background".utf8).write(to: paths.runMarker)
        let appLog = RecordingLogger()
        let script = CompositionHolderTests.ScriptedLaunch([try await ready(log: appLog)])
        let holder = holder(script, FakePhases(.active))
        await running(holder, script)
        await finish(holder, script)

        #expect(appLog.entries("launch.previousEnded").map(\.level) == [.info])
    }

    @Test("A run that ended normally is told as nothing")
    func normalQuitIsSilent() async throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: paths.runMarker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("ended".utf8).write(to: paths.runMarker)
        let appLog = RecordingLogger()
        let script = CompositionHolderTests.ScriptedLaunch([try await ready(log: appLog)])
        let holder = holder(script, FakePhases(.active))
        await running(holder, script)
        await finish(holder, script)

        #expect(appLog.entries("launch.previousEnded").isEmpty)
    }

    @Test("The marker's folder is not the record's: Clear on the support screen leaves the marker of a run in use")
    func clearKeepsTheMarker() async throws {
        defer { cleanUp() }
        let script = CompositionHolderTests.ScriptedLaunch([try await ready(log: log)])
        let phases = FakePhases(.active)
        let holder = holder(script, phases)
        await running(holder, script)
        await finish(holder, script)
        guard case .ready(let composition) = holder.phase else { Issue.record("expected ready"); return }

        await composition.settings.makeSupport(subject: { _, _ in "Support" }).clear()

        #expect(try token() == "foreground")
    }

    /// Lets the main actor run the tasks the observer queued
    private func settleTasks() async {
        for _ in 0..<200 { await Task.yield() }
    }

    private func closeMarker(containing token: String) throws {
        try FileManager.default.createDirectory(at: paths.runMarker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(token.utf8).write(to: paths.runMarker)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: paths.runMarker.path)
    }

    private func openMarker() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: paths.runMarker.path)
    }

    // A file with no permission is read by root all the same, so these cannot refuse it there
    @Test("A marker closed until after ready: the earlier run is told once, by the first change of phase after the unlock",
          .enabled(if: geteuid() != 0))
    func unlockAfterReady() async throws {
        defer { cleanUp() }
        try closeMarker(containing: "foreground")
        let appLog = RecordingLogger()
        let phases = FakePhases(.active)
        let script = CompositionHolderTests.ScriptedLaunch([try await ready(log: appLog)])
        let holder = holder(script, phases)
        await running(holder, script)
        await finish(holder, script)
        guard case .ready = holder.phase else { Issue.record("expected ready"); return }
        #expect(appLog.entries("launch.previousEnded").isEmpty, "nothing is told while the marker is closed")

        try openMarker()
        phases.fire(.background)
        await settleTasks()
        phases.fire(.active)
        await settleTasks()

        let told = appLog.entries("launch.previousEnded")
        #expect(told.map(\.line) == ["launch.previousEnded phase=foreground"])
        #expect(told.first?.level == .notice)
    }

    @Test("A marker closed until before ready: the earlier run is told once, when the composition is ready",
          .enabled(if: geteuid() != 0))
    func unlockBeforeReady() async throws {
        defer { cleanUp() }
        try closeMarker(containing: "foreground")
        let appLog = RecordingLogger()
        let phases = FakePhases(.active)
        let script = CompositionHolderTests.ScriptedLaunch([try await ready(log: appLog)])
        let holder = holder(script, phases)
        await running(holder, script)

        try openMarker()
        await finish(holder, script)
        phases.fire(.background)
        await settleTasks()

        #expect(appLog.entries("launch.previousEnded").map(\.line) == ["launch.previousEnded phase=foreground"])
    }

    #if DEBUG
    private func fixtureFolders(in folder: URL) -> [String] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        } catch {
            return []
        }
        return names.filter { $0.hasPrefix("PrestoCVNextFixture-") }
    }

    @Test("A launch with a fixture folder keeps its marker in that folder, never in the device's, so one test's kill is not another's")
    func fixtureLaunchKeepsItsOwnMarker() throws {
        let name = "marker-" + UUID().uuidString
        let folder = AppPaths.onDevice().temporary.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        // The fixture folders of an empty storage have names nobody knows: remove the ones that this test made
        let temporary = AppPaths.onDevice().temporary
        let before = Set(fixtureFolders(in: temporary))
        defer {
            for each in fixtureFolders(in: temporary) where !before.contains(each) {
                try? FileManager.default.removeItem(at: temporary.appendingPathComponent(each, isDirectory: true))
            }
        }

        _ = Composition.makeRunMarker(arguments: ["PrestoCV", "-PrestoCVNextStorage", name]).begin(isBackground: false)
        let fresh = Composition.makeRunMarker(arguments: ["PrestoCV", "-PrestoCVNextEmptyStorage"])
        _ = fresh.begin(isBackground: false)

        let kept = folder.appendingPathComponent("Run", isDirectory: true).appendingPathComponent("phase", isDirectory: false)
        #expect(try String(contentsOf: kept, encoding: .utf8) == "launching")
        #expect(Composition.makeRunMarker(arguments: ["PrestoCV", "-PrestoCVNextEmptyStorage"]).begin(isBackground: false) == .none)
    }

    @Test("Arguments that contradict each other keep the marker in their own folder, not the named one nor the app's")
    func contradictingArgumentsKeepTheirOwnMarker() {
        let temporary = AppPaths.onDevice().temporary
        let name = "marker-\(UUID().uuidString)"
        let before = Set(fixtureFolders(in: temporary))
        // Only folders that hold a marker and nothing else: another test may be making its own at the same time
        defer {
            for each in fixtureFolders(in: temporary) where !before.contains(each) {
                let folder = temporary.appendingPathComponent(each, isDirectory: true)
                if (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) == ["Run"] {
                    try? FileManager.default.removeItem(at: folder)
                }
            }
        }
        let arguments = ["PrestoCV", "-PrestoCVNextEmptyStorage", "-PrestoCVNextStorage", name]

        let marker = Composition.makeRunMarker(arguments: arguments)
        #expect(marker.begin(isBackground: false) == .none)

        // Each contradicting launch gets a new folder: a second one finds no run before it
        #expect(Composition.makeRunMarker(arguments: arguments).begin(isBackground: false) == .none)
        let named = temporary.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        #expect(!FileManager.default.fileExists(atPath: named.path))
    }
    #endif
}
